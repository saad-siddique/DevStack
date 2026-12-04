#!/usr/bin/env bash
# php-fpm pools. (1) fpm_ensure_valet_pool writes the [valet] pool Valet would, for a PHP version that has none (Homebrew
# moved `php` to 8.6 and left etc/php/8.6 with only www.conf and our drop-in: php-fpm refused to start as root).
# (2) The merged pool (Valet's file + php/zz-devstack-fpm.conf) passes `php-fpm -t` on every installed PHP. (3) A scratch
# php-fpm 8.4, run as this user on its own socket and config, holds no worker while idle, forks one for a request and
# lets it go after pm.process_idle_timeout. Nothing touches the live pools, sockets or services.
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO/tests/lib/assert.sh"
REAL_PREFIX="$(brew --prefix)"
T="$(mktemp -d /tmp/devstack-fpm.XXXXXX)"   # short: macOS caps unix socket paths at 104 characters
FPM_PID=""
trap '[ -z "$FPM_PID" ] || kill "$FPM_PID" 2> /dev/null; rm -rf "$T"' EXIT

# Valet's own stubs when Valet is installed, else the 4.12.0 text.
STUBS="$HOME/.composer/vendor/laravel/valet/cli/stubs"
if [ ! -f "$STUBS/etc-phpfpm-valet.conf" ]; then
	STUBS="$T/stubs"; mkdir -p "$STUBS"
	printf '[valet]\nuser = VALET_USER\ngroup = staff\nlisten = VALET_HOME_PATH/valet.sock\nlisten.owner = VALET_USER\nlisten.group = staff\nlisten.mode = 0777\npm = dynamic\npm.max_children = 5\npm.start_servers = 2\npm.min_spare_servers = 1\npm.max_spare_servers = 3\n' > "$STUBS/etc-phpfpm-valet.conf"
	printf 'error_log="VALET_HOME_PATH/Log/php-fpm.log"\nlog_errors=on\n' > "$STUBS/etc-phpfpm-error_log.ini"
fi
export BREW_PREFIX="$T/brew" VALET_HOME="$T/valet" VALET_STUBS="$STUBS"
mkdir -p "$VALET_HOME"
render_dropin() { sed "s#__VALET_HOME__#$VALET_HOME#" "$REPO/php/zz-devstack-fpm.conf"; }
for v in 8.4 8.6; do mkdir -p "$BREW_PREFIX/etc/php/$v/php-fpm.d" "$BREW_PREFIX/etc/php/$v/conf.d"; render_dropin > "$BREW_PREFIX/etc/php/$v/php-fpm.d/zz-devstack.conf"; done
printf '[www]\nlisten = 127.0.0.1:9000\n' > "$BREW_PREFIX/etc/php/8.6/php-fpm.d/www.conf"
printf '; kept\n' > "$BREW_PREFIX/etc/php/8.4/php-fpm.d/valet-fpm.conf"

source "$REPO/bin/lib.sh"
set +e

# --- (1) the pool writer
d="$BREW_PREFIX/etc/php/8.6"
assert_eq "8.6" "$(DRY=1 fpm_ensure_valet_pool 8.6 2> /dev/null)" "DRY=1 reports the version it would set up"
assert_eq "nothing" "$([ -f "$d/php-fpm.d/valet-fpm.conf" ] && echo written || echo nothing)" "DRY=1 writes nothing"
assert_eq "8.6" "$(fpm_ensure_valet_pool 8.6)" "a version without valet-fpm.conf gets one (and is printed)"
assert_match "^user = ${USER:-$(id -un)}$" "$(grep '^user' "$d/php-fpm.d/valet-fpm.conf")" "the pool runs as this user"
assert_eq "listen = $VALET_HOME/valet86.sock" "$(grep '^listen =' "$d/php-fpm.d/valet-fpm.conf")" "the pool listens on Valet's socket for 8.6"
assert_eq "no www.conf" "$([ -f "$d/php-fpm.d/www.conf" ] && echo www.conf left || echo no www.conf)" "Homebrew's [www] pool is renamed away, as Valet does"
assert_eq "yes" "$([ -f "$d/php-fpm.d/www.conf-backup" ] && echo yes)" "www.conf-backup kept"
assert_match "$VALET_HOME/Log/php-fpm.log" "$(cat "$d/conf.d/error_log.ini" 2> /dev/null)" "conf.d/error_log.ini sends PHP errors to Valet's log"
assert_eq "" "$(fpm_ensure_valet_pool 8.6)" "a second run changes nothing"
assert_eq "" "$(fpm_ensure_valet_pool 8.4)" "an existing valet-fpm.conf is left alone"
assert_eq "; kept" "$(cat "$BREW_PREFIX/etc/php/8.4/php-fpm.d/valet-fpm.conf")" "its content is untouched"
assert_eq "" "$(fpm_ensure_valet_pool 9.9)" "a version with no etc dir is skipped"
mkdir -p "$BREW_PREFIX/etc/php/8.3/php-fpm.d"
assert_eq "" "$(VALET_STUBS="$T/none" fpm_ensure_valet_pool 8.3 2> /dev/null)" "no Valet stub: nothing written, no failure"

# --- (2) the merged pool parses on every installed PHP
n=0; seen=""
for fpm in "$REAL_PREFIX"/opt/php*/sbin/php-fpm; do
	[ -x "$fpm" ] || continue
	ver="$("$(dirname "$(dirname "$fpm")")/bin/php" -n -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2> /dev/null)" || continue
	case " $seen " in (*" $ver "*) continue ;; esac; seen="$seen $ver"
	c="$T/t-$ver"; mkdir -p "$c/php-fpm.d"
	sed -e "s#VALET_USER#${USER:-$(id -un)}#g" -e "s#VALET_HOME_PATH#$VALET_HOME#g" -e "s#valet\\.sock#valet${ver/./}.sock#g" "$STUBS/etc-phpfpm-valet.conf" > "$c/php-fpm.d/valet-fpm.conf"
	render_dropin > "$c/php-fpm.d/zz-devstack.conf"
	printf '[global]\npid = %s/fpm.pid\nerror_log = %s/fpm.log\ninclude = %s/php-fpm.d/*.conf\n' "$c" "$c" "$c" > "$c/php-fpm.conf"
	out="$("$fpm" -n -t -y "$c/php-fpm.conf" 2>&1)"
	assert_match "test is successful" "$out" "php-fpm $ver accepts Valet's pool merged with zz-devstack.conf"
	n=$((n + 1))
done
assert_match "^[1-9]" "$n" "at least one installed php-fpm checked the merged pool"

# --- (3) ondemand on a real php-fpm: no idle workers, one per request, gone after the idle timeout
FPM="$REAL_PREFIX/opt/php@8.4/sbin/php-fpm"; PHPCLI="$REAL_PREFIX/opt/php@8.4/bin/php"
if [ -x "$FPM" ] && [ -x "$PHPCLI" ]; then
	idle="$(sed -nE 's/^pm\.process_idle_timeout = ([0-9]+)s$/\1/p' "$REPO/php/zz-devstack-fpm.conf")"
	c="$T/t-8.4"; mkdir -p "$T/www"; printf '<?php echo "ok ", getmypid();' > "$T/www/ok.php"
	"$FPM" -n -F -y "$c/php-fpm.conf" > "$T/fpm.out" 2>&1 &
	FPM_PID=$!
	for _ in $(seq 1 50); do [ -S "$VALET_HOME/valet84.sock" ] && break; sleep 0.1; done
	assert_eq "yes" "$([ -S "$VALET_HOME/valet84.sock" ] && echo yes)" "scratch php-fpm 8.4 listens on its own socket"
	assert_eq "0" "$(pgrep -P "$FPM_PID" | wc -l | tr -d ' ')" "idle pool holds no worker"
	body="$("$PHPCLI" -n "$REPO/tests/lib/fcgi-request.php" "$VALET_HOME/valet84.sock" "$T/www/ok.php")"
	assert_match "^ok [0-9]+$" "$body" "a request is served"
	assert_eq "1" "$(pgrep -P "$FPM_PID" | wc -l | tr -d ' ')" "one worker forked for it"
	sleep $((idle + 2))
	assert_eq "0" "$(pgrep -P "$FPM_PID" | wc -l | tr -d ' ')" "the worker is gone ${idle}s after going idle"
	assert_match "^ok [0-9]+$" "$("$PHPCLI" -n "$REPO/tests/lib/fcgi-request.php" "$VALET_HOME/valet84.sock" "$T/www/ok.php")" "the next request forks a fresh worker"
	kill "$FPM_PID" 2> /dev/null; wait "$FPM_PID" 2> /dev/null; FPM_PID=""
else
	echo "  (php@8.4 not installed: ondemand run skipped)"
fi

test_summary
