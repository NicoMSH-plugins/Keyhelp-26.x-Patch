#!/usr/bin/env bash
set -euo pipefail

BACKUP_DIR="/home/keyhelp/keyhelp.backup/panel_updates"
DEST_DIR="/home/keyhelp/www/keyhelp"
PUBLIC_DIR="$DEST_DIR/public"
TMP_DIR="$(mktemp -d /tmp/kh_patch_restore.XXXXXX)"

cleanup() {
rm -rf "$TMP_DIR"
}
trap cleanup EXIT

if [ "$(id -u)" -ne 0 ]; then
echo "Bitte als root ausfuehren." >&2
exit 1
fi

selected_tar=""
archive_entry=""
tar_file=""

if [ -d "$BACKUP_DIR" ]; then
while IFS= read -r -d '' tar_file; do
    [ -f "$tar_file" ] || continue
    set +e
    archive_entry="$(tar -ztf "$tar_file" 2>/dev/null | grep -m1 -E '(^|/)dashboard-layout/$')"
    set -e
    if [ -n "$archive_entry" ]; then
        selected_tar="$tar_file"
        break
    fi
done < <(find "$BACKUP_DIR" -maxdepth 1 -type f -name '*.tar.gz' -printf '%T@ %p\0' | sort -znr | cut -z -d' ' -f2-)
fi

if [ -z "$selected_tar" ] || [ -z "$archive_entry" ]; then
echo "Kein Backup mit dashboard-layout gefunden." >&2
exit 1
fi

rel_entry="${archive_entry#./}"
rel_entry="${rel_entry%/}"
parent_rel="$(dirname "$rel_entry")"

if [ "$parent_rel" = "." ]; then
dest_root="/home/keyhelp/www"
prefix_match=""
else
dest_root="/home/keyhelp/www/$parent_rel"
prefix_match="$parent_rel/"
fi

mkdir -p "$dest_root" "$TMP_DIR/extract"
tar -xzf "$selected_tar" -C "$TMP_DIR/extract" "$archive_entry"

extracted_dir="$TMP_DIR/extract/$rel_entry"
target_dir="$dest_root/dashboard-layout"

rm -rf "$target_dir"
mkdir -p "$target_dir"
cp -a "$extracted_dir/." "$target_dir/"

extra_entries=()
while IFS= read -r entry; do
[ -n "$entry" ] && extra_entries+=("$entry")
done < <(
tar -ztf "$selected_tar" 2>/dev/null | grep -E '(\.txt|ramdisk_history\.json)$' | while IFS= read -r item; do
    clean_item="${item#./}"
    if [ -z "$prefix_match" ]; then
        case "$clean_item" in
            */*) ;;
            *) printf '%s\n' "$item" ;;
        esac
    else
        case "$clean_item" in
            "${prefix_match}"*)
                rest="${clean_item#"$prefix_match"}"
                case "$rest" in
                    */*) printf '%s\n' "$item" ;;
                    *) printf '%s\n' "$item" ;;
                esac
                ;;
        esac
    fi
done
)

if [ "${#extra_entries[@]}" -gt 0 ]; then
tar -xzf "$selected_tar" -C "$TMP_DIR/extract" "${extra_entries[@]}" 2>/dev/null || true
for item in "${extra_entries[@]}"; do
    clean_item="${item#./}"
    src_file="$TMP_DIR/extract/$clean_item"
    if [ -f "$src_file" ]; then
        if [ -z "$prefix_match" ]; then
            rel_from_root="$clean_item"
        else
            rel_from_root="${clean_item#"$prefix_match"}"
        fi
        dest_file="$dest_root/$rel_from_root"
        mkdir -p "$(dirname "$dest_file")"
        cp -a "$src_file" "$dest_file"
    fi
done
fi

owner_spec="$(stat -c '%u:%g' "$dest_root")"
chown -R "$owner_spec" "$target_dir"
find "$target_dir" -type d -exec chmod 0755 {} +
find "$target_dir" -type f -exec chmod 0644 {} +

for out_file in "$dest_root"/*.txt "$dest_root/ramdisk_history.json" "$target_dir"/*.txt "$target_dir"/*.json; do
if [ -f "$out_file" ]; then
    chown "$owner_spec" "$out_file"
    chmod 0644 "$out_file"
fi
done

if [ -d "$PUBLIC_DIR" ]; then
for status_name in f2b_status.txt cpu_status.txt ramdisk_status.txt ramdisk_history.json; do
    src_status="$DEST_DIR/$status_name"
    dst_link="$PUBLIC_DIR/$status_name"
    if [ -e "$src_status" ]; then
        src_owner="$(stat -c '%u:%g' "$src_status")"
        ln -sf "$src_status" "$dst_link"
        chown -h "$src_owner" "$dst_link"
    fi
done
fi

KH_POOL="/etc/php/8.3/fpm/pool.d/keyhelp.conf"
if [ -f "$KH_POOL" ] && grep -q "php_admin_value\[open_basedir\]" "$KH_POOL"; then
    if ! grep -qE "php_admin_value\[open_basedir\][[:space:]]*=[[:space:]]*[^;]*(^|:)/usr/bin/(:|;|$)" "$KH_POOL"; then
        sed -i 's|^\([[:space:]]*php_admin_value\[open_basedir\][[:space:]]*=[[:space:]]*\)|\1/usr/bin/:|' "$KH_POOL"
        systemctl reload php8.3-fpm
        echo "open_basedir in $KH_POOL um /usr/bin/ erweitert und php8.3-fpm neu geladen."
    fi
fi

echo "1:1 wiederhergestellt: $target_dir (aus $selected_tar)"
