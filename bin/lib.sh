#!/usr/bin/env bash
# Shared helpers for DevStack bin/ scripts. Source, do not execute.
set -euo pipefail

# Never let a leftover MAMP PATH entry (old shells, IDE terminals) leak into brew/valet/php resolution.
PATH="$(printf '%s' "$PATH" | tr ':' '\n' | /usr/bin/grep -v '^/Applications/MAMP' | paste -sd: -)"; export PATH
# A bare PATH (ssh command, IDE task, agent shell, LaunchAgent) holds no Homebrew, and everything below asks brew.
# Only touched when brew cannot be found; Apple Silicon prefix first, Intel second (as bin/devstack does).
command -v brew > /dev/null 2>&1 || PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/local/sbin:$PATH"; export PATH
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SITES_DIR="${SITES_DIR:-$HOME/Sites}"
# sites.tsv is the committed example; sites.local.tsv (git-ignored) holds the real inventory when it exists.
if [ -z "${SITES_TSV:-}" ]; then SITES_TSV="$REPO_DIR/sites.tsv"; [ -f "$REPO_DIR/sites.local.tsv" ] && SITES_TSV="$REPO_DIR/sites.local.tsv"; fi
DATA_DIR="${DATA_DIR:-$HOME/.local/share/devstack}"   # phpMyAdmin, upgrades.json
LOG_DIR="${LOG_DIR:-$HOME/Library/Logs/DevStack}"   # command logs; migrate-site also parks its pre-migration dumps here
VALET_HOME="${VALET_HOME:-$HOME/.config/valet}"
BREW_PREFIX="${BREW_PREFIX:-$(brew --prefix)}"
VALET_BIN="${VALET_BIN:-$BREW_PREFIX/bin/valet}"   # the sudoers alias written by `valet trust` matches this path only
DEFAULT_PHP="${DEFAULT_PHP:-php@8.4}"
TLD="${TLD:-test}"

# MAMP PRO's MySQL 8.0 (source of the data). Read-only use.
MAMP_MYSQL_BIN="/Applications/MAMP/Library/bin/mysql80/bin"
MAMP_MYSQL_ARGS=(-uroot -proot -h127.0.0.1 -P8889)

DRY="${DRY:-0}"

log() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }
run() { if [ "1" = "$DRY" ]; then log "DRY: $*"; else "$@"; fi; }

# valet <args> : see bootstrap.sh; goes through sudo -n when trusted so it works without a TTY.
valet() {
	if sudo -n -l "$VALET_BIN" > /dev/null 2>&1; then
		sudo -n USER="$USER" --preserve-env "$VALET_BIN" "$@"
	else
		"$VALET_BIN" "$@"
	fi
}

# wait_for_site <url> : poll until nginx+php-fpm answer with something other than 000/502/503/504 (max ~15s).
wait_for_site() {
	local i code
	for i in $(seq 1 15); do
		code="$(/usr/bin/curl -4 -s -o /dev/null -m 5 -w '%{http_code}' "$1/" || true)"
		case "$code" in 000|502|503|504) sleep 1 ;; *) return 0 ;; esac
	done
	log "warning: $1 still answering $code after 15s"
}

# services_json : every brew service from both launchd domains (Valet runs nginx/dnsmasq/php-fpm as root, the rest
# run as the user), one entry per name. A formula is listed in both domains, loaded in one and "none" in the other,
# so keep the state that says the most: started, then error (loaded but dying), then any other loaded state, then none.
services_json() {
	{ sudo -n "$BREW_PREFIX/bin/brew" services list --json 2> /dev/null || echo '[]'; "$BREW_PREFIX/bin/brew" services list --json 2> /dev/null || echo '[]'; } \
		| jq -s -c 'add | group_by(.name) | map(max_by((.status // "none") as $s
			| if "started" == $s then 3 elif ($s | startswith("error")) then 2 elif "none" == $s then 0 else 1 end))'
}

# fpm_disable_www_pools : Homebrew's PHP formula installs php-fpm.d/www.conf (a [www] pool on 127.0.0.1:9000) whenever
# that file is missing, so every `brew upgrade` or `reinstall` of a PHP puts back the pool Valet renamed to
# www.conf-backup. The first php-fpm to start then holds port 9000 and every other version dies at startup ("FPM
# initialization failed"), taking its Valet socket with it: 502 for every site on that version. Where Valet owns the
# pools (valet-fpm.conf present) rename it again, as Valet does, and print each version changed. php-fpm reads its
# pools at start, so a running one keeps the old pool until restarted.
fpm_disable_www_pools() {
	local d
	for d in "$BREW_PREFIX"/etc/php/*/php-fpm.d; do
		[ -f "$d/www.conf" ] && [ -f "$d/valet-fpm.conf" ] || continue
		if mv -f "$d/www.conf" "$d/www.conf-backup" 2> /dev/null; then basename "$(dirname "$d")"; else log "warning: could not rename $d/www.conf"; fi
	done
}

# php_versions_in_use : X.Y of every PHP a site runs on, one per line: the default (valet.sock) and each isolated one.
php_versions_in_use() {
	{ readlink "$VALET_HOME/valet.sock" 2> /dev/null || true; /usr/bin/grep -ohE 'valet[0-9]+\.sock' "$VALET_HOME"/Nginx/* 2> /dev/null || true; } \
		| { /usr/bin/grep -oE 'valet[0-9]+\.sock' || true; } | sed -E 's/valet([0-9])([0-9]+)\.sock/\1.\2/' | sort -u
}

# site_row <host> : load one inventory row into SITE_* variables.
site_row() {
	local row
	row="$(awk -F'\t' -v h="$1" '$0 !~ /^#/ && $1 == h { print; exit }' "$SITES_TSV")"
	[ -n "$row" ] || die "unknown site '$1' (not in $SITES_TSV)"
	IFS=$'\t' read -r SITE_HOST SITE_FOLDER SITE_PHP SITE_DB SITE_PROTECTED SITE_NOTES <<<"$row"
	SITE_PATH="$SITES_DIR/$SITE_FOLDER"
	SITE_URL="https://$SITE_HOST.$TLD"
}

# all_hosts : print every host in inventory order.
all_hosts() { awk -F'\t' '$0 !~ /^#/ && NF >= 5 { print $1 }' "$SITES_TSV"; }

# is_protected <host> : true when sites.tsv marks the site protected (never removed, never batch-migrated).
is_protected() { awk -F'\t' -v h="$1" '$0 !~ /^#/ && $1 == h && $5 == "yes" { f=1 } END { exit !f }' "$SITES_TSV"; }

# site_php <path> : the PHP formula a linked site runs on (.valetrc written by site_finalize, else the default).
site_php() { local p; p="$(sed -n 's/^php=//p' "$1/.valetrc" 2> /dev/null | head -1)"; printf '%s' "${p:-$DEFAULT_PHP}"; }

# php_newest_version : X.Y of Homebrew's `php` formula (opt/php -> ../Cellar/php/8.6.0); empty when it is not installed.
php_newest_version() { { readlink "$BREW_PREFIX/opt/php" 2> /dev/null || true; } | sed -nE 's#.*/Cellar/php/([0-9]+\.[0-9]+).*#\1#p'; }

# php_formula php@8.6 -> php : the Homebrew formula (and brew services name) behind php@X.Y. The newest PHP is the
# `php` formula; Homebrew still links opt/php@X.Y for that alias, but into Cellar/php/, so a bare -d test is not enough.
# A version that is not installed is `php` only while `php` carries it. Once Homebrew moves `php` on (8.5 -> 8.6 on
# 4 Dec 2026) the older version is the versioned formula php@8.5, which is the one to install and to start.
php_formula() {
	case "$(readlink "$BREW_PREFIX/opt/$1" 2> /dev/null || true)" in
		*/Cellar/php/*) echo php; return ;;
	esac
	if [ -d "$BREW_PREFIX/opt/$1" ]; then echo "$1"; return; fi
	if [ "php@$(php_newest_version)" = "$1" ]; then echo php; else echo "$1"; fi
}

# fpm_ensure_valet_pool <X.Y> : give PHP X.Y the [valet] pool Valet writes (php-fpm.d/valet-fpm.conf: user, socket
# valetXY.sock) when it has none, and print X.Y when it wrote one. Valet writes that file only on `valet use` and
# `valet isolate`, so a version Homebrew put there by moving `php` on (8.6) has only www.conf and our zz-devstack.conf,
# whose [valet] section alone names no user: php-fpm, which Valet runs as root, then refuses to start ("[pool valet]
# 'user' directive has not been specified when running as a root"), and launchd retries it every ten seconds.
# Rendered from Valet's own stub with Valet's substitutions (PhpFpm::createConfigurationFiles), plus conf.d/error_log.ini
# when missing; www.conf is renamed away as Valet does. DRY=1 only says what it would write.
fpm_ensure_valet_pool() {
	local v="$1" d="$BREW_PREFIX/etc/php/$1" stubs="${VALET_STUBS:-$HOME/.composer/vendor/laravel/valet/cli/stubs}" user="${USER:-$(id -un)}"
	[ -d "$d/php-fpm.d" ] || return 0
	[ -f "$d/php-fpm.d/valet-fpm.conf" ] && return 0
	[ -f "$stubs/etc-phpfpm-valet.conf" ] || { log "warning: Valet's pool stub $stubs/etc-phpfpm-valet.conf is missing; run: valet isolate php@$v --site=<a site>"; return 0; }
	if [ "1" = "$DRY" ]; then log "DRY: write $d/php-fpm.d/valet-fpm.conf (socket valet${v/./}.sock)"; echo "$v"; return 0; fi
	sed -e "s#VALET_USER#$user#g" -e "s#VALET_HOME_PATH#$VALET_HOME#g" -e "s#valet\\.sock#valet${v/./}.sock#g" \
		"$stubs/etc-phpfpm-valet.conf" > "$d/php-fpm.d/valet-fpm.conf"
	if [ -d "$d/conf.d" ] && [ ! -f "$d/conf.d/error_log.ini" ] && [ -f "$stubs/etc-phpfpm-error_log.ini" ]; then
		sed -e "s#VALET_USER#$user#g" -e "s#VALET_HOME_PATH#$VALET_HOME#g" "$stubs/etc-phpfpm-error_log.ini" > "$d/conf.d/error_log.ini"
	fi
	mkdir -p "$VALET_HOME/Log"
	[ ! -f "$d/php-fpm.d/www.conf" ] || mv -f "$d/php-fpm.d/www.conf" "$d/php-fpm.d/www.conf-backup"
	echo "$v"
}

# php_bin php@7.4 -> /opt/homebrew/opt/php@7.4/bin/php
php_bin() {
	# Homebrew's current `php` formula carries the newest version and is only *aliased* php@X.Y (see php_formula).
	if [ -x "$BREW_PREFIX/opt/$1/bin/php" ]; then printf '%s/opt/%s/bin/php\n' "$BREW_PREFIX" "$1"; return; fi
	if [ -x "$BREW_PREFIX/opt/php/bin/php" ] && [ "php@$("$BREW_PREFIX/opt/php/bin/php" -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')" = "$1" ]; then printf '%s/opt/php/bin/php\n' "$BREW_PREFIX"; return; fi
	printf '%s/opt/%s/bin/php\n' "$BREW_PREFIX" "$1"
}

# php_broken_ext <php binary> : extensions that fail to load at startup, one per line. Usually a module API mismatch
# after Homebrew rebuilt PHP or the extension on its own; bin/php-repair fixes that.
php_broken_ext() {
	"$1" -v 2>&1 | sed -nE \
		-e 's/.*PHP Startup: ([A-Za-z0-9_]+): Unable to initialize module.*/\1/p' \
		-e 's/.*Cannot load module "([A-Za-z0-9_]+)".*/\1/p' \
		-e 's/^([A-Za-z]+) requires Zend Engine API version.*/\1/p' \
		-e "s/.*Unable to load dynamic library '([^']*\\/)?([A-Za-z0-9_]+)(\\.so)?'.*/\\2/p" \
		| tr '[:upper:]' '[:lower:]' | sort -u || true
}

# wp_site <php formula> <site path> <wp args...> : WP-CLI under the site's PHP, core only (mu-plugins still load).
# WP-CLI resets error_reporting itself, so on PHP 8.5/8.6 its own deprecations reach stdout; strip those lines
# (never data) and keep WP-CLI's exit status.
wp_site() {
	local php="$1" path="$2" out rc=0
	shift 2
	out="$("$(php_bin "$php")" -d display_errors=stderr "$BREW_PREFIX/bin/wp" --path="$path" --skip-plugins --skip-themes "$@")" || rc=$?
	[ -z "$out" ] || printf '%s\n' "$out" | /usr/bin/grep -vE '^(Deprecated|Warning|Notice|Strict Standards): |^$' || true
	return "$rc"
}

# site_root <dir> : the nearest directory at or above <dir> holding a .valetrc; prints nothing when there is none.
site_root() {
	local d="$1"
	while [ -n "$d" ] && [ "/" != "$d" ]; do
		if [ -f "$d/.valetrc" ]; then printf '%s' "$d"; return 0; fi
		d="$(dirname "$d")"
	done
}

# wp_exec <php formula> <wp args...> : become WP-CLI under that PHP, plugins and theme loaded. Warnings go to stderr
# (zz-uo-dev.ini has display_errors=On, which in the CLI means stdout), so stdout stays data for pipes and --format=json.
wp_exec() {
	local php="$1"
	shift
	exec "$(php_bin "$php")" -d display_errors=stderr "$BREW_PREFIX/bin/wp" "$@"
}

# MYSQL_SOCK points the client at another server (the test suite's throwaway mysqld); unset = the real one.
mysql_new()     { "$BREW_PREFIX/opt/mysql@8.4/bin/mysql" -uroot ${MYSQL_SOCK:+-S "$MYSQL_SOCK"} "$@"; }
mysql_datadir() { mysql_new -N -e 'SELECT @@datadir'; }   # trailing slash included
# mysql_processlist : the processlist table that sees every connection. performance_schema.processlist is empty while
# performance_schema is off (mysql/zz-devstack.cnf turns it off to save memory), which would make cleanup's "in use"
# lock and mysql-compact's "other clients" check see nobody; information_schema.PROCESSLIST (deprecated) always works.
mysql_processlist() {
	if [ "1" = "$(mysql_new -N -e 'SELECT @@performance_schema' 2> /dev/null || true)" ]; then echo performance_schema.processlist
	else echo information_schema.PROCESSLIST; fi
}
mysqldump_new() { "$BREW_PREFIX/opt/mysql@8.4/bin/mysqldump" -uroot ${MYSQL_SOCK:+-S "$MYSQL_SOCK"} "$@"; }
mysql_old()     { "$MAMP_MYSQL_BIN/mysql" "${MAMP_MYSQL_ARGS[@]}" "$@" 2> >(grep -v 'Using a password' >&2); }
mysqldump_old() { "$MAMP_MYSQL_BIN/mysqldump" "${MAMP_MYSQL_ARGS[@]}" "$@" 2> >(grep -v 'Using a password' >&2); }

# sql_quote <string> : escape for a single-quoted MySQL literal.
sql_quote() { printf '%s' "$1" | sed "s/\\\\/\\\\\\\\/g; s/'/\\\\'/g"; }

# db_ensure_user <db> <user> <pass> : create the MySQL user (localhost + 127.0.0.1) and grant it the schema.
# An existing user gets this password too (a retried import writes a new one to wp-config). Never root.
db_ensure_user() {
	local d u p
	[ "root" != "$2" ] || die "db_ensure_user: refusing to manage the MySQL root user"
	d="$(printf '%s' "$1" | sed 's/`/``/g')"; u="$(sql_quote "$2")"; p="$(sql_quote "$3")"
	mysql_new -e "CREATE USER IF NOT EXISTS '$u'@'localhost' IDENTIFIED BY '$p'; CREATE USER IF NOT EXISTS '$u'@'127.0.0.1' IDENTIFIED BY '$p'; ALTER USER '$u'@'localhost' IDENTIFIED BY '$p', '$u'@'127.0.0.1' IDENTIFIED BY '$p'; GRANT ALL ON \`$d\`.* TO '$u'@'localhost', '$u'@'127.0.0.1'; FLUSH PRIVILEGES;"
}

# db_clear_transients <db> <table prefix> : delete every transient (each site's options table on multisite, plus
# sitemeta) and print how many went. Transients are caches, and some plugins store absolute paths in them that point
# at the old install after an import (Uncanny Automator's integration map, then a fatal). SQL, because WP-CLI has to
# load WordPress first.
db_clear_transients() {
	local db d pre t n=0 c
	db="$(sql_quote "$1")"; d="$(printf '%s' "$1" | sed 's/`/``/g')"; pre="$(sql_quote "$2")"
	for t in $(mysql_new -N -e "SELECT TABLE_NAME FROM information_schema.TABLES WHERE TABLE_SCHEMA='$db' AND (TABLE_NAME = '${pre}options' OR TABLE_NAME REGEXP '^${pre}[0-9]+_options\$')"); do
		c="$(mysql_new -N -e "DELETE FROM \`$d\`.\`$t\` WHERE option_name LIKE '\\_transient\\_%' OR option_name LIKE '\\_site\\_transient\\_%'; SELECT ROW_COUNT();")"
		n=$(( n + c ))
	done
	if [ -n "$(mysql_new -N -e "SELECT 1 FROM information_schema.TABLES WHERE TABLE_SCHEMA='$db' AND TABLE_NAME='${pre}sitemeta'")" ]; then
		c="$(mysql_new -N -e "DELETE FROM \`$d\`.\`${2}sitemeta\` WHERE meta_key LIKE '\\_site\\_transient\\_%'; SELECT ROW_COUNT();")"
		n=$(( n + c ))
	fi
	printf '%s' "$n"
}

# db_name_for <site> : wp_<site> with dashes as underscores (MySQL-safe, readable in phpMyAdmin).
db_name_for() { printf 'wp_%s' "$(printf '%s' "$1" | tr '-' '_')"; }

# random_secret [len] : URL-safe random string.
random_secret() {
	# No early-closing pipe here: under pipefail, `tr | head -c` aborts the caller with SIGPIPE.
	# LC_ALL=C belongs on tr: in a UTF-8 locale it rejects random bytes ("Illegal byte sequence").
	local s; s="$(head -c 512 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9')"
	printf '%s' "${s:0:${1:-20}}"
}
# install_mu_plugins <site path> : copy every repo mu-plugin (local SSL trust, one-time login) into the site, once.
install_mu_plugins() {
	local f dst
	mkdir -p "$1/wp-content/mu-plugins"
	for f in "$REPO_DIR"/mu-plugins/*.php; do
		dst="$1/wp-content/mu-plugins/$(basename "$f")"
		cmp -s "$f" "$dst" || cp "$f" "$dst"
	done
}

SMOKE_JSON='{"ok":false}'   # set by site_finalize

# site_finalize <host> <path> <php formula> : link, isolate, secure, mu-plugin, smoke. Sets SMOKE_JSON.
site_finalize() {
	local host="$1" path="$2" php="$3" url="https://$1.$TLD"
	if [ ! -L "$VALET_HOME/Sites/$host" ]; then ( cd "$path" && valet link "$host" >&2 ); log "link: linked"; else log "link: already"; fi
	if [ "$php" != "$DEFAULT_PHP" ]; then
		[ "$(cat "$path/.valetrc" 2> /dev/null)" = "php=$php" ] || printf 'php=%s\n' "$php" > "$path/.valetrc"
		if valet isolated 2> /dev/null | /usr/bin/grep -qE "^\| *$host(\.$TLD)? "; then log "php: already $php"; else valet isolate "$php" --site="$host" >&2; log "php: isolated $php"; fi
	else
		log "php: default"
	fi
	if [ ! -f "$VALET_HOME/Certificates/$host.$TLD.crt" ]; then valet secure "$host" >&2; log "https: secured"; else log "https: already"; fi
	[ -f "$path/wp-config.php" ] && install_mu_plugins "$path"
	wait_for_site "$url"
	local code4 code6 fatal siteurl="" loop="" fpm
	code4="$(/usr/bin/curl -4 -s -o /dev/null -m 15 -w '%{http_code}' "$url/" || true)"
	code6="$(/usr/bin/curl -6 -s -o /dev/null -m 15 -w '%{http_code}' "$url/" || true)"
	fatal="$(/usr/bin/curl -s -m 15 "$url/" | /usr/bin/grep -cE 'Fatal error|Parse error|Uncaught (Error|Exception)' || true)"
	fpm="$(/usr/bin/curl -sI -m 15 "$url/" | awk 'tolower($1)=="x-powered-by:"{print $2}' | tr -d '\r' || true)"
	if [ -f "$path/wp-config.php" ]; then
		# DEVSTACK_NO_PIN: check the site's own .test identity even while a tunnel pins it to a public hostname.
		siteurl="$(DEVSTACK_NO_PIN=1 wp_site "$php" "$path" option get siteurl 2> /dev/null | tail -1 | sed 's#/$##')"
		loop="$(DEVSTACK_NO_PIN=1 wp_site "$php" "$path" eval 'echo is_wp_error( wp_remote_get( home_url( "/wp-json/" ) ) ) ? "ERR" : "OK";' 2> /dev/null | tail -1)"
	fi
	local ok=true
	[ "200" = "$code4" ] && [ "200" = "$code6" ] && [ "0" = "$fatal" ] || ok=false
	if [ -f "$path/wp-config.php" ]; then [ "$siteurl" = "$url" ] && [ "OK" = "$loop" ] || ok=false; fi
	log "smoke: ipv4=$code4 ipv6=$code6 fatal=$fatal siteurl=${siteurl:--} fpm=${fpm:--} loopback=${loop:--} ok=$ok"
	SMOKE_JSON="$(jq -n --arg url "$url" --arg fpm "$fpm" --argjson ipv4 "$code4" --argjson ipv6 "$code6" --argjson fatal "$fatal" --arg siteurl "$siteurl" --arg loop "$loop" --argjson ok "$ok" \
		'{url:$url,fpm:$fpm,ipv4:$ipv4,ipv6:$ipv6,php_fatal:$fatal,siteurl:$siteurl,loopback:$loop,ok:$ok}')"
	[ "true" = "$ok" ]
}
