#!/usr/bin/env bash
# php_formula maps php@X.Y to the Homebrew formula (and brew services name) behind it. Homebrew's newest PHP is the
# `php` formula; current Homebrew still links opt/php@X.Y for that alias, but into Cellar/php/. Treating that link as its
# own formula made `devstack restart` report the newest PHP as "unknown" (brew services lists it as `php`).
# After Homebrew moves `php` on, a version that is not installed is the versioned formula php@X.Y.
# Runs against a scratch BREW_PREFIX; brew itself is never called.
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO/tests/lib/assert.sh"
T="$(mktemp -d "${TMPDIR:-/tmp}/devstack-php-formula-test.XXXXXX")"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/Cellar/php/8.5.12_1" "$T/Cellar/php@8.4/8.4.27_1" "$T/opt/php@8.6"
ln -s ../Cellar/php/8.5.12_1 "$T/opt/php"
ln -s ../Cellar/php@8.4/8.4.27_1 "$T/opt/php@8.4"

export BREW_PREFIX="$T"   # exported, not a prefix: a prefix on `source` is gone once lib.sh returns
source "$REPO/bin/lib.sh"
set +e   # lib.sh turns on errexit; a failing assertion must not end the test early

assert_eq "php@8.4" "$(php_formula php@8.4)" "a versioned formula keeps its own name"
assert_eq "php" "$(php_formula php@8.5)" "the newest PHP without an alias link (older Homebrew) is \`php\`"
ln -s ../Cellar/php/8.5.12_1 "$T/opt/php@8.5"
assert_eq "php" "$(php_formula php@8.5)" "the newest PHP with an alias link into Cellar/php/ is still \`php\`"
assert_eq "php@8.6" "$(php_formula php@8.6)" "a tap formula installed as a plain opt/ folder keeps its own name"
assert_eq "php@8.3" "$(php_formula php@8.3)" "a version that is not installed and not the one \`php\` carries is its versioned formula"
assert_eq "8.5" "$(php_newest_version)" "php_newest_version reads the version from opt/php"

# Homebrew moves \`php\` on to 8.6 (4 Dec 2026): opt/php and the alias opt/php@8.6 point into Cellar/php/8.6.0 and
# the 8.5 alias link is gone. PHP 8.5 is now the versioned formula php@8.5, which is what php-repair must install.
rm -f "$T/opt/php" "$T/opt/php@8.5"; rm -rf "$T/opt/php@8.6"; mkdir -p "$T/Cellar/php/8.6.0"
ln -s ../Cellar/php/8.6.0 "$T/opt/php"; ln -s ../Cellar/php/8.6.0 "$T/opt/php@8.6"
assert_eq "8.6" "$(php_newest_version)" "php_newest_version follows the move"
assert_eq "php@8.5" "$(php_formula php@8.5)" "after the move PHP 8.5 is the versioned formula, not \`php\` (which is 8.6)"
assert_eq "php" "$(php_formula php@8.6)" "after the move PHP 8.6 is \`php\`"
mkdir -p "$T/Cellar/php@8.5/8.5.13"; ln -s ../Cellar/php@8.5/8.5.13 "$T/opt/php@8.5"
assert_eq "php@8.5" "$(php_formula php@8.5)" "an installed php@8.5 keg keeps its own name"
rm -f "$T/opt/php"
assert_eq "php@8.3" "$(php_formula php@8.3)" "without any \`php\` formula a missing version is its versioned formula"

test_summary
