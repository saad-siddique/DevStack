#!/usr/bin/env bash
# php-repair after Homebrew moved `php` from 8.5 to 8.6 (4 Dec 2026): sites isolated on 8.5 lost their PHP (502) and
# etc/php/8.6 had no Valet pool, so php-fpm 8.6 would not start as root. php-repair 8.5 must install the versioned
# formula php@8.5, start it for its sites, and give 8.6 its pool. Runs bin/php-repair for real against a scratch
# BREW_PREFIX whose `brew` (and a `sudo` on PATH) only record what they were asked; nothing is installed or started.
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO/tests/lib/assert.sh"
T="$(mktemp -d "${TMPDIR:-/tmp}/devstack-php-repair-test.XXXXXX")"
trap 'rm -rf "$T"' EXIT
B="$T/brew"; export BREW_PREFIX="$B" VALET_HOME="$T/valet" DATA_DIR="$T/data" LOG_DIR="$T/logs"
mkdir -p "$B/bin" "$T/shim" "$VALET_HOME/Nginx" "$DATA_DIR" "$LOG_DIR"
if [ ! -f "$HOME/.composer/vendor/laravel/valet/cli/stubs/etc-phpfpm-valet.conf" ]; then   # no Valet here: its 4.12.0 stub
	export VALET_STUBS="$T/stubs"; mkdir -p "$VALET_STUBS"
	printf '[valet]\nuser = VALET_USER\ngroup = staff\nlisten = VALET_HOME_PATH/valet.sock\n' > "$VALET_STUBS/etc-phpfpm-valet.conf"
fi

# A fake PHP binary: `php -v` prints a clean banner (no broken extensions), `php -r` prints the version it stands for.
fake_php() { mkdir -p "$1/bin"; printf '#!/bin/bash\ncase "$1" in -v) echo "PHP %s (cli)";; -r) echo %s;; esac\n' "$2" "$2" > "$1/bin/php"; chmod +x "$1/bin/php"; }
# Homebrew after the move: `php` (and its alias php@8.6) is 8.6; 8.5's etc dir is left behind with Valet's pool.
fake_php "$B/Cellar/php/8.6.0" 8.6; mkdir -p "$B/opt"; ln -s ../Cellar/php/8.6.0 "$B/opt/php"; ln -s ../Cellar/php/8.6.0 "$B/opt/php@8.6"
for v in 8.5 8.6; do mkdir -p "$B/etc/php/$v/conf.d" "$B/etc/php/$v/php-fpm.d"; printf '[valet]\npm = ondemand\n' > "$B/etc/php/$v/php-fpm.d/zz-devstack.conf"; done
printf '[valet]\nuser = me\nlisten = %s/valet85.sock\n' "$VALET_HOME" > "$B/etc/php/8.5/php-fpm.d/valet-fpm.conf"
printf '[www]\nlisten = 127.0.0.1:9000\n' > "$B/etc/php/8.6/php-fpm.d/www.conf"
printf 'server { fastcgi_pass "unix:%s/valet85.sock"; }\n' "$VALET_HOME" > "$VALET_HOME/Nginx/site-85.test"
ln -s "$VALET_HOME/valet84.sock" "$VALET_HOME/valet.sock"

# The fake brew: logs every call; `install php@8.5` lays down the keg and, as Homebrew does, a fresh www.conf;
# `services start|restart X` marks X started; `services list --json` reports what was started.
cat > "$B/bin/brew" <<EOF
#!/bin/bash
echo "\$*" >> "$T/brew.log"
case "\$1 \$2 \$3" in
	"install --formula php@8.5") mkdir -p "$B/Cellar/php@8.5/8.5.13/bin"; printf '#!/bin/bash\ncase "\$1" in -v) echo "PHP 8.5.13 (cli)";; -r) echo 8.5;; esac\n' > "$B/Cellar/php@8.5/8.5.13/bin/php"; chmod +x "$B/Cellar/php@8.5/8.5.13/bin/php"
		ln -s ../Cellar/php@8.5/8.5.13 "$B/opt/php@8.5"; printf '[www]\n' > "$B/etc/php/8.5/php-fpm.d/www.conf" ;;
	"services start "*|"services restart "*) echo "\$3" >> "$T/started" ;;
	"services list --json") if [ -f "$T/started" ]; then sort -u "$T/started" | jq -R '{name:., status:"started", user:"root"}' | jq -s -c .; else echo '[]'; fi ;;
	"--prefix  ") echo "$B" ;;
esac
exit 0
EOF
chmod +x "$B/bin/brew"
printf '#!/bin/bash\n[ "$1" = -n ] && shift\n[ "$1" = -l ] && exit 1\nexec "$@"\n' > "$T/shim/sudo"; chmod +x "$T/shim/sudo"
export PATH="$T/shim:$B/bin:$PATH"

# Dry run first: says what it would do, changes nothing.
out="$(bash "$REPO/bin/php-repair" 8.5 --dry-run 2>&1)"; rc=$?
assert_eq "0" "$rc" "dry run exits 0"
assert_match "php@8.5 is not installed \(Homebrew's php formula is PHP 8.6 now\)" "$out" "dry run names the move"
assert_match "DRY: brew install --formula php@8.5" "$out" "dry run would install the versioned formula"
assert_match "DRY: write .*/etc/php/8.6/php-fpm.d/valet-fpm.conf" "$out" "dry run would write 8.6's Valet pool"
assert_match "DRY: devstack service php@8.5 start" "$out" "dry run would start php-fpm 8.5 for its site"
assert_eq "" "$(grep -E '^(install|reinstall|services (start|restart))' "$T/brew.log" 2> /dev/null)" "dry run asked brew for nothing that changes state"
assert_eq "absent" "$([ -f "$B/etc/php/8.6/php-fpm.d/valet-fpm.conf" ] && echo present || echo absent)" "dry run wrote no pool"

# The real run.
out="$(bash "$REPO/bin/php-repair" 8.5 2>&1)"; rc=$?
assert_eq "0" "$rc" "php-repair 8.5 exits 0"
assert_match "^install --formula php@8.5$" "$(grep '^install' "$T/brew.log")" "installs the versioned formula php@8.5, not \`php\`"
assert_match "installed php@8.5 \(8.5\)" "$out" "reports the installed version"
assert_eq "absent" "$([ -f "$B/etc/php/8.5/php-fpm.d/www.conf" ] && echo present || echo absent)" "the www.conf the install put back is renamed away"
assert_match "listen = $VALET_HOME/valet86.sock" "$(cat "$B/etc/php/8.6/php-fpm.d/valet-fpm.conf" 2> /dev/null)" "8.6 gets Valet's pool on valet86.sock"
assert_eq "absent" "$([ -f "$B/etc/php/8.6/php-fpm.d/www.conf" ] && echo present || echo absent)" "8.6's www.conf is renamed away"
assert_match "services start php@8.5" "$(cat "$T/brew.log")" "php-fpm 8.5 is started (its site needs it)"
assert_eq "" "$(grep -E 'services (start|restart) php$' "$T/brew.log")" "8.6 (no sites, not loaded) is not started"

# Again: nothing left to do.
: > "$T/brew.log"
out="$(bash "$REPO/bin/php-repair" 8.5 2>&1)"; rc=$?
assert_eq "0" "$rc" "a second run exits 0"
assert_eq "" "$(grep -E '^(install|reinstall|services (start|restart))' "$T/brew.log")" "a second run installs and restarts nothing"
assert_match "php@8.5: every extension loads" "$out" "a second run only checks the extensions"

# A version nothing uses and Homebrew never had is refused, not installed.
assert_status 1 "php-repair of an unknown version fails" bash "$REPO/bin/php-repair" 9.9
test_summary
