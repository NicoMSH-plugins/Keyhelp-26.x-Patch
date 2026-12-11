# KeyHelp 26.x Patch (`patch.sh`)

Restores custom `dashboard-layout` files as well as status and history files from KeyHelp panel update backups, and exposes existing status/history files under the KeyHelp 26.3+ `public/` document root with matching ownership.

## Why This Happens

Starting with KeyHelp 26.3, the panel web document root is located at `/home/keyhelp/www/keyhelp/public/`:

* Custom dashboard widgets in `dashboard-layout` and status/history files in `/home/keyhelp/www/keyhelp/` are outside `/home/keyhelp/www/keyhelp/public/` and are not automatically merged during panel updates.
* Dashboard JavaScript widgets often request relative paths (such as `f2b_status.txt` or `cpu_status.txt`) from the panel root, while Apache enforces `SymLinksIfOwnerMatch` on the panel directory. Symlinks in `public/` therefore need to exist and match the target file's owner (`keyhelp:keyhelp`) so Apache does not return `403` or `404`.

## Installation

Download `patch.sh` using `wget` to `/root/patch.sh` and mark it as executable:

```bash
wget -O /root/patch.sh "[https://raw.githubusercontent.com/NicoMSH-plugins/Keyhelp-26.x-Patch/main/patch.sh](https://raw.githubusercontent.com/NicoMSH-plugins/Keyhelp-26.x-Patch/main/patch.sh)"
chmod +x /root/patch.sh
