# DevStack

Native local WordPress development for macOS on Apple Silicon. No Docker, no VM, no licence.

Laravel Valet (nginx, dnsmasq, `https://<site>.test`) · Homebrew PHP 7.4 and 8.0–8.6, one version per site ·
MySQL 8.4 · Mailpit · Redis · Memcached · WP-CLI · phpMyAdmin · one global `devstack` command · a menu-bar app.

![DevStack menu-bar panel](docs/img/panel.png)

## Features

- **Sites in one command or one click.** New WordPress site with its own database, user, HTTPS and `admin`/`admin1`
  in under a minute; import a LocalWP export, any folder plus dump, or a DevStack backup; duplicate a site under a new
  name; switch a site's PHP version; favourites pinned to the top; every site's folder and database size, sortable.
- **One-click login.** A one-time link drops you into wp-admin signed in, no password to remember.
- **Backups that restore verbatim.** Instant APFS clones or compressed archives, database-only save points with
  labels, roll back a database in seconds, archive a site to free disk and restore it later exactly as it was,
  prune old backups.
- **Share a site publicly.** A stable hostname on your Cloudflare tunnel per site, created and routed for you. While
  the tunnel is connected, WordPress answers under the public URL in every context (cron and WP-CLI included), so
  webhooks, remote testers and vendor integrations work; when it stops, the site is back on `.test`. Unshare one site
  at a time.
- **Per-site object cache.** Redis or Memcached with a per-site key prefix, on or off from the menu.
- **Every PHP from 7.4 to 8.6**, php-fpm only for versions in use, Xdebug per version in trigger mode.
- **Guards.** php-fpm pool limits and slow log, MySQL tuned for local work (no binary log), a watchdog that revives
  nginx, runaway-process detection, crash and resource reports classified, per-site fatal counts, PHP extensions that
  fail to load repaired in one click, `devstack doctor` with a fix for every finding and `--fix` to apply the safe ones.
- **Updates on your terms.** The app checks the repo and Homebrew for you and lists what is waiting on an Upgrades
  page (installed → new version, how risky, what restarts); nothing is applied without a click unless you opt into
  nightly patch upgrades.
- **Notifications** for service changes, finished tasks, crashes, watchdog restarts and available updates. Mute in
  one click.
- **Two identical views.** The menu-bar app (⌃⌥D) and `https://dashboard.test` read the same `devstack status`,
  so they always agree. Light mode is Glass, dark mode is Console, following the system.
- **Logs** for nginx, PHP, MySQL, Redis, Mailpit and each site's `debug.log`, rotated daily, never older than 48 h.
- **Uninstall** with one command; sites, databases and backups stay.

## What you get

| | |
|---|---|
| Sites | `~/Sites/<name>` served at `https://<name>.test` with a certificate your browsers trust |
| PHP | 7.4, 8.0, 8.1, 8.2, 8.3, 8.4 (default), 8.5, 8.6, each with redis, imagick, memcached and Xdebug (off, trigger mode); per-site version |
| Database | MySQL 8.4 on `127.0.0.1:3306`, root without a password (local only); one `wp_<name>` database and one user per site; phpMyAdmin at `https://phpmyadmin.test`, signed in |
| Mail | Every site's outgoing mail lands in Mailpit at `http://localhost:8025` (SMTP 1025); nothing leaves the machine |
| Caching | Redis on 6379 and Memcached on 11211 running, PHP extensions loaded; opt in per site with a drop-in plugin |
| Tools | `devstack` command with zsh completion, dashboard at `https://dashboard.test`, DevStack.app in the menu bar |
| Logs | nginx, PHP, MySQL, Redis, Mailpit and each site's `debug.log`, rotated daily, nothing older than 48 hours |

## Requirements

- An Apple Silicon Mac on macOS 14 or newer, with the **native** Homebrew in `/opt/homebrew`. Bootstrap refuses to
  start from a terminal running under Rosetta or with the Intel Homebrew in `/usr/local` on an Apple Silicon Mac,
  because Homebrew treats both as Tier 3 and compiles every formula from source for hours; the message tells you how
  to switch. Intel Macs work with `/usr/local` but get the same from-source treatment on recent macOS.
- [Homebrew](https://brew.sh).
- Xcode Command Line Tools (`xcode-select --install`) or Xcode. Either one builds the app. If you install Xcode,
  open it once and accept its licence (or run `sudo xcodebuild -license accept`); until then `bin/app` notices that
  Xcode is not ready, says so, and builds with the Command Line Tools instead.
- An administrator account. `bootstrap.sh` asks for your password twice: once so Valet can install its `.test` DNS
  resolver, once for `valet trust`, which lets `brew services` and `valet` run without a password afterwards.
- Ports 80, 443, 3306, 1025, 8025, 6379 and 11211 free. Quit MAMP, stop LocalWP's router (or switch it to
  "localhost" mode in LocalWP's preferences), and stop any other Homebrew nginx or MySQL before you start.

## Install

```bash
git clone git@github.com:saad-siddique/DevStack.git ~/Work/DevStack
cd ~/Work/DevStack
./bootstrap.sh --app
```

`bootstrap.sh` is idempotent. Run it again after every `git pull`, or after an interruption: it picks up where it
stopped and only changes what differs. Everything it prints also goes to `~/Library/Logs/DevStack/bootstrap-*.log`.

**How long it takes.** On an Apple Silicon Mac running a current macOS, where every formula has a prebuilt bottle,
a fresh install takes 10–20 minutes, mostly downloads. Each formula reports `bottle` or `source` before it starts
and its elapsed time when it finishes, so you always know what it is doing. **A formula without a bottle for your
Mac is compiled from source**: a few minutes for a PHP extension, up to an hour for a PHP version, and there is no
progress bar while it compiles, only CPU in Activity Monitor. That happens on Intel Macs and on macOS releases older
than the tap supports. If that is you, install fewer PHP versions first and add the rest later:

```bash
./bootstrap.sh --app --php 7.4,8.4      # or DEVSTACK_PHP_VERSIONS=7.4,8.4 ./bootstrap.sh --app
```

**If it looks stuck**, open another terminal: `tail -f ~/Library/Logs/DevStack/brew-<formula>.log` shows the
current install, and `top -o cpu` will show `clang` or `cc1` if it is compiling. Pressing Ctrl-C and running
`./bootstrap.sh --app` again is always safe.

In order, it:

1. Taps `shivammathur/php` and `shivammathur/extensions`, then installs the `Brewfile` one formula at a time with
   progress: PHP 7.4–8.6, mysql@8.4, mailpit, redis, memcached, composer, wp-cli, cloudflared, zstd, and
   redis/imagick/memcached/xdebug for every PHP version.
2. Links `php@8.4` as the command-line `php`, copies `php/zz-uo-dev.ini` into every `/opt/homebrew/etc/php/<v>/conf.d/`
   (512 MB memory, 1 GB uploads, `display_errors` on, `sendmail_path` → Mailpit, Xdebug trigger mode on port 9003)
   and the php-fpm pool guard `php/zz-devstack-fpm.conf` into every `php-fpm.d/` (plus Valet's own pool file where a
   version has none yet), and switches Xdebug off by default.
3. Installs Laravel Valet through Composer, runs `valet install` (nginx, dnsmasq, `/etc/resolver/test`) and
   `valet trust`. Patches Valet's nginx stubs to listen on `[::1]` too and to accept `php@8.6`.
4. Starts mysql@8.4, mailpit, redis and memcached as `brew services`, so they come back after a reboot, and installs
   the MySQL tuning `mysql/zz-devstack.cnf` (no binary log).
5. Links and secures `dashboard.test`; downloads phpMyAdmin into `~/.local/share/devstack/phpmyadmin` and serves it
   as `phpmyadmin.test`.
6. Installs four user LaunchAgents: `com.devstack.logs-prune` rotates logs daily at 04:00, `com.devstack.upgrade`
   checks Homebrew for stack upgrades at 03:30, `com.devstack.watchdog` revives nginx/dnsmasq every five minutes,
   `com.devstack.cleanup` runs `devstack cleanup --sweep` at 03:00 (inert until you run `devstack cleanup --enable-sweep`).
7. Copies the `mu-plugins/` into every site (one-click login, public sharing, local SSL).
8. Links `bin/devstack` to `/opt/homebrew/bin/devstack` and its completion into `share/zsh/site-functions`, and the
   `wp` wrapper (`shims/wp`) into `~/.local/share/devstack/bin`, first on PATH (`~/.zshrc`, and `~/.zshenv` for
   non-interactive shells), so `wp` follows each site's PHP. The same directory gets symlinks for `mysql`, `mysqldump`,
   `php`, `composer`, `redis-cli`, `devstack` and friends (the list is `shims/links`), so bare commands work in
   shells whose PATH holds no Homebrew (ssh commands, IDE tasks, agent shells).
9. With `--app`: builds `DevStack.app`, installs it into `/Applications` and starts it.

When it finishes, **DevStack.app is in `/Applications` and already running**: look for the stacked-layers DevStack
icon in the menu bar, top right, next to the clock. Everything below can be done from that icon. Open a new terminal only if
you also want the `devstack` command on your PATH.

## Using the app

**Where it is.** `/Applications/DevStack.app`. It has no Dock icon and no main window; it lives in the menu bar as
the stacked-layers icon (the same glyph as the app icon and the dashboard's tab icon) and opens a panel when clicked. Turn on *Start at login* in the panel's ⋯ menu and it will always
be there. If the icon is missing, `devstack app open` starts it; `devstack app install` rebuilds it after an update.
The icon gains an exclamation badge when a core service is down or launchd reports an error.

**The panel**, top to bottom:

- Header: how many services are online, how many sites, the default PHP version; a refresh button and the ⋯ menu
  (dashboard, Backups…, Run doctor, Restart stack, repo and Sites folders, Start at login, Notifications, the menu-bar
  load graph, Check for updates, Quit).
- Notices, when there are any: **The stack is down** when something sites need is not running (nginx, dnsmasq,
  MySQL, the default PHP or a PHP a site is isolated on), naming it, with a **Restart stack** button;
  **Update available** for this repo; a **runaway** line when a stack process has sat above 120% CPU for 90 seconds or holds
  more than 3 GB, with a Restart button; and a **reports** line when macOS wrote a crash or resource report for a
  stack process in the last 24 hours (Open shows it in Console).
- macOS notifications (allow them once when asked; mute with *Notifications* in the ⋯ menu): every service start,
  stop or restart, Xdebug and PHP switches, every finished or failed task (backup, import, restore, clone, remove,
  update, upgrade), a core service going down, a watchdog restart, a new crash or resource report, an overnight
  upgrade, an update becoming available.
- **⌃⌥D** opens the panel from anywhere. *Previous tasks* in the task window shows the last 20 logs.
- *Show load graph in the menu bar* (⋯ menu) draws a small CPU sparkline next to the icon, sampled every 15 s.
- Quick-open: **Dashboard** (`https://dashboard.test`), **phpMyAdmin** (every database, signed in as root) and
  **Mailpit** with the count of caught mails.
- **Stack load**: CPU and memory of the stack's own processes (php-fpm, nginx, mysqld, redis, memcached, mailpit,
  dnsmasq) over the last three minutes. Sampled only while the panel is open.
- **Sites**: every linked site with its PHP version, HTTPS, object cache and folder + database size under the name
  (the public URL instead while it is shared). Lock = HTTPS, shield = protected. Per row: open the site (compass), a
  green globe while it is public, wp-admin (gear), log in (key), and a ⋯ menu with favourites, log in, open wp-admin,
  folder, editor or debug.log, copy URL, PHP version, object cache, share / stop sharing, save point, back up,
  restore, duplicate and archive.
- **Services**: nginx, dnsmasq, MySQL, Mailpit, Redis, Memcached with an on/off switch and a restart button, plus who
  owns each port.
- **PHP**: every installed version with its php-fpm switch (the default version always runs) and an **Xdebug**
  checkbox (trigger mode, port 9003; ticking it restarts that php-fpm). When an extension fails to load, the row says
  which and shows **Repair**.
- **Upgrades** (the label carries the count, *Upgrades 4*): Homebrew releases waiting for the stack and what the last
  upgrade did; see *Keeping the stack current*.
- Footer: **New site…** and **Import…**.

**Doing things:**

| Task | In the app |
|---|---|
| Create a site | New site… → name, PHP version, wp-admin username/password/email (`admin` / `admin1` prefilled) → Create site. WordPress is downloaded and installed; the task log ends with the URL, the credentials and a **Log in to wp-admin** button. |
| Import a site | Import… → name, Choose… the LocalWP export `.zip`, a WordPress folder, or a DevStack backup folder; optionally a separate `.sql`; PHP version → Import site. |
| Open a site | Compass icon on its row, or its URL `https://<name>.test`. |
| Log in to wp-admin | Key icon on its row. A one-time link signs you in as the first administrator; nothing to type. |
| Back up a site | ⋯ → Back up now. Files are cloned and the database dumped into `~/Backups/DevStack/<site>/<stamp>/`. |
| Archive a site | ⋯ → Archive (back up, then remove)…. A verbatim backup is taken and kept, then the site is removed. *Compress the files* is ticked by default so the disk space is really freed; untick it for an instant clone (see Backups below). Protected sites cannot be archived. |
| Share a site publicly | ⋯ → Share publicly (Cloudflare tunnel). A tunnel opens: the hostname from your `~/.cloudflared/config.yml` when a rule points at the site, otherwise a random `trycloudflare.com` URL. The URL is copied and opened, and the row shows it with a green globe; ⋯ → Stop sharing unshares that site. While the tunnel is connected the site answers under that hostname everywhere, cron and WP-CLI included (see *Sharing a site publicly*), so webhooks and remote testers work. |
| Save and roll back a database | ⋯ → Save point (database), seconds. In Backups… a save point has **Roll back database**: drop, recreate, import, files untouched. |
| Object cache | ⋯ → Object cache → Redis / Memcached / Off. Installs the plugin and drop-in with a per-site key prefix, so sites sharing one Redis never collide; the row shows "redis cache". |
| Pin the sites you use daily | ⋯ → Add to favourites. Favourites show a ★ and always sort first, whatever the sort; the dashboard has the same star in the Site column. |
| See what a site costs | Each row shows folder + database size; the Size sort puts the biggest first; the line under the list has the totals and a *Measure* button (folders are walked nightly, databases are live). |
| Restore a site | ⋯ → Restore from backup…, or ⋯ menu → Backups…. Restore recreates it exactly: same address, PHP version, database name and logins. If the site still exists you are asked to replace it (a safety backup is taken first). |
| Duplicate a site | ⋯ → Duplicate…. Backs up, then imports the backup under the new name with its own database and rewritten URLs. |
| Manage backups | ⋯ menu → Backups…: every backup with date, size and PHP version; Restore, Show in Finder, Delete; *Keep newest 5 per site* prunes the rest. |
| Spot a broken site | A red badge and "N fatals in debug.log" on the row when WordPress logged PHP fatals today or yesterday; ⋯ → Open debug.log. |
| Upgrade the stack | Upgrades tab → **Upgrade now** (patch releases) or **Upgrade all**. The table shows each package's installed → new version, how risky the change is and what restarts. |
| Repair a PHP version | PHP tab → **Repair**, shown when an extension fails to load (Homebrew rebuilt PHP or the extension on its own). Reinstalls that PHP and its extensions. |
| Start/stop a service | Services tab → switch. Restart with the arrow. |
| Switch Xdebug on or off | PHP tab → Xdebug checkbox on that version. |
| Stop an idle PHP version | PHP tab → switch (the default version cannot be switched off, only back on). Restart with the arrow. |
| Change a site's PHP version | ⋯ → PHP version → pick one. Writes `.valetrc`, isolates the site, starts that php-fpm. |
| Open a site in your editor or terminal | ⋯ → Open in VS Code / Cursor / PhpStorm / Terminal (whatever is installed). |
| Check the whole stack | ⋯ → Run doctor. Every check with its fix, in the task window. |
| Unstick one site | Site ⋯ → Restart site. Kills the PHP workers that are serving that site right now (a hung request or a runaway loop) and the pool forks fresh ones on the next request; other sites keep their workers. Does not apply a changed PHP setting: that is the PHP tab's restart, which affects every site on that version. |
| Restart the whole stack | ⋯ menu → Restart stack, or the button on the "stack is down" notice. Restarts every service in order (what sites need is started even when stopped or failing; a service you switched off stays off), then checks that a site answers. |
| See what went wrong | Every long task streams its log into the task window; *Copy log* copies it. Stack logs are on the dashboard's Logs tab. |

![New site](docs/img/new-site.png) ![Task log](docs/img/task.png)

**Look.** Light mode is "Glass": translucent cards on a cool gradient, a teal hero carrying the stack glyph and the
live CPU figure, letter tiles per site, rounded numerals. Dark mode is "Console": graphite cards, glowing green LEDs,
a light-teal accent. Both follow the system appearance; the dashboard uses the same palettes. The three directions
that were considered are kept at `https://dashboard.test/design/`.

**How it works.** The app never talks to brew, Valet or MySQL itself. Every button runs the same `devstack …`
command you could type, and reads its `--json` output, so the two never disagree. It reads status once a minute
while the panel is open and once every five minutes while closed. Long tasks run in one ordinary window that
survives the panel closing.

**Building.** `devstack app install` builds the app with Swift Package Manager (Xcode or the Command Line Tools),
signs it ad hoc (locally built apps carry no quarantine flag) and copies it to `/Applications`. With a Developer ID:
`devstack app install --sign "Developer ID Application: …"` or `DEVSTACK_SIGN_IDENTITY`. `devstack app snapshot`
renders every window to `docs/img/*.png` with made-up site names.

## Where things live

| | |
|---|---|
| The app | `/Applications/DevStack.app`, built from `app/` |
| Site files | `~/Sites/<name>` (`SITES_DIR=…` in your shell to use another folder) |
| Settings and state | `~/.local/share/devstack/`: `settings.json` (nightly-upgrade choice, favourites, share hostname pattern), `upgrades.json` (last Homebrew check and run), `sizes.json` (folder sizes), `share.json` (devstack's tunnel), `share-live.json` (what connected tunnels serve, 15 s cache) |
| Valet state | `~/.config/valet`: `Sites/` links, `Nginx/` per-site confs, `Certificates/`, `Log/` |
| Databases | `/opt/homebrew/var/mysql`; per site one `wp_<name>` schema and a `wp_<name>` user, `DB_HOST 127.0.0.1` |
| PHP settings | `/opt/homebrew/etc/php/<v>/php.ini` is never edited; overrides live in `conf.d/zz-uo-dev.ini` |
| Per-site PHP version | `.valetrc` in the site folder (`php=php@7.4`), applied with `valet isolate` |
| Backups | `~/Backups/DevStack/<site>/<stamp>/` (`BACKUP_ROOT=…` to move them) |
| Logs | `~/.config/valet/Log/` (nginx, PHP), `/opt/homebrew/var/log/` (php-fpm, redis, mailpit, rotation), `/opt/homebrew/var/mysql/*.err`, `<site>/wp-content/debug.log`; each `devstack` command appends to `~/Library/Logs/DevStack/<command>-<site>.log` |
| phpMyAdmin | `~/.local/share/devstack/phpmyadmin` |
| This repo | wherever you cloned it; `devstack path` prints it |

## The terminal alternative: `devstack`

Everything the app does is a `devstack` verb, and a few things only exist there (migration from MAMP, log tails,
`--json` output for scripts). It is on your PATH from any directory, with zsh completion. Verbs map to the scripts in
`bin/`; any script name also works (`devstack site-new …`).

```bash
devstack new myplugin --php 8.2                  # fresh WordPress at https://myplugin.test; wp-admin admin / admin1 unless
                                                 # --admin-user/--admin-password/--admin-email say otherwise
                                                 # --php accepts 7.4, 8.0, 8.1, 8.2, 8.3, 8.4 (default), 8.5, 8.6
devstack login myplugin                          # opens wp-admin already signed in (one-time link, 60 s, first admin)
devstack login myplugin --to '/wp-admin/post.php?post=65&action=edit'   # ...landing on that page instead of the dashboard
devstack wp myplugin plugin list                 # WP-CLI for a site from any directory, under its PHP (inside it: plain wp)
devstack import client ~/Downloads/client.zip    # LocalWP export, any zip/folder with a WordPress root + .sql, or a backup folder
devstack backup myplugin                         # ~/Backups/DevStack/myplugin/<stamp>/ — see Backups
devstack backups                                 # list them, newest first
devstack backups --prune --keep 5                # delete older backups (the newest of every site always stays)
devstack archive myplugin [--no-compress]        # verbatim backup (files compressed, disk freed), then remove the site
devstack sizes [--refresh]                       # disk per site folder (the nightly run refreshes; --refresh walks now)
devstack cleanup [--json]                        # databases no site owns, by test run: throwaway/unknown, locked/idle
devstack favorite myplugin [on|off]              # pin a site to the top of the Sites list, in the app and on the dashboard
devstack share myplugin | --stop [myplugin]      # public URL through Cloudflare: your named tunnel if ~/.cloudflared maps one, else a quick one
devstack cache myplugin redis|memcached|off      # persistent object cache for one site (per-site key prefix, shared servers)
devstack backup myplugin --db-only --label "x"   # database save point; devstack restore myplugin --db-only rolls back to the newest
devstack doctor --fix                            # start what is stopped, re-run bootstrap for gaps, check again
devstack restart                                 # the whole stack, in order: brings back what sites need, then checks a site answers
devstack restart myplugin [--cache]              # one site only: kills the PHP workers serving it (fresh ones on the next request); --cache also flushes its object cache
devstack uninstall --yes [--purge]               # remove DevStack (sites, databases, backups stay)
devstack restore myplugin [--replace]            # bring it back exactly as it was (same URL, PHP, database, logins)
devstack clone myplugin myplugin-copy            # a copy under a new name: own database, URLs rewritten
devstack remove myplugin --yes --backup          # same as archive, spelled out
devstack sites                                   # linked sites with PHP version and protection flag
devstack php myplugin 7.4                        # switch one site's PHP version (7.4 … 8.6, or default); starts that php-fpm
devstack doctor                                  # check everything (DNS, nginx, php-fpm, MySQL, ports, certs, agents) with fixes
devstack open myplugin | dashboard | phpmyadmin | mailpit
devstack xdebug on --php 8.4                     # trigger mode, port 9003; XDEBUG_TRIGGER=1 or a browser helper starts a session
devstack service mailpit restart                 # nginx dnsmasq mysql@8.4 mailpit redis memcached php@<any installed>
devstack php-repair 8.5                          # make PHP 8.5 serve its sites: install php@8.5 if Homebrew's php moved on,
                                                 # write a missing Valet pool, reinstall extensions that fail to load (--dry-run)
devstack status | jq .                           # what the dashboard and the app read
devstack logs list                               # every stack log with size: nginx php php-fpm mysql redis mailpit, wp <site>
devstack logs php -n 100                         # tail one; `devstack logs crashes` lists macOS crash reports for stack processes
devstack logs-prune                              # rotate now (the LaunchAgent does this daily at 04:00)
devstack update                                  # git pull + bootstrap
devstack upgrade --check | --auto | --all        # Homebrew upgrades of the stack (see Keeping the stack current)
devstack app install | open | snapshot | status  # the menu-bar app
devstack help                                    # all of the above
```

## Bringing your existing sites

**From LocalWP.** In LocalWP, right-click the site and choose *Export* (keep everything selected). In DevStack:
**Import…**, pick the `.zip`, choose the PHP version, Import site. Or:

```bash
devstack import client ~/Downloads/client.zip --php 8.2
```

Import unpacks the zip, finds the WordPress root and the largest `.sql`, copies the files to `~/Sites/client`,
creates `wp_client` and its user, imports the dump, points wp-config at the new database, drops hard-coded
`WP_HOME`/`WP_SITEURL` constants, rewrites every old URL (`client.local`, http and https, serialized data included)
to `https://client.test`, clears transients (caches, and some plugins keep absolute paths of the old install in
them), links and secures the site and smoke-tests it. Users and passwords in the database are untouched, so your
LocalWP credentials still work, and so does `devstack login client`.

After an import:

- **Re-activate premium licenses.** Uncanny Automator, Gravity Forms, LearnDash, BuddyBoss Pro and the like keep the
  license key and the domain it was activated for in the database, so the `.test` site shows the old activation.
  Activate it again in each plugin's settings, and add the new site in the vendor's account if the vendor counts
  sites.
- **Keep LocalWP's router off Valet's ports.** In its default mode LocalWP's nginx listens on `*:80/443`; Valet's
  more specific `127.0.0.1` listener takes the loopback traffic, so `*.local` sites get a Valet 404. Switch Local to
  *Preferences > Advanced > Router Mode: localhost*, or quit Local. `devstack doctor` flags it.
- If `unzip` reports `checkdir error: … exists but is not directory`, the export holds a symlink and real files at
  the same path (tooling folders such as `.claude/skills` do this). Import logs it as a warning and carries on.

**From any host, or a folder plus a dump.** Import… → Choose… the folder, then Choose… the dump; or
`devstack import name /path/to/wordpress --sql dump.sql` (`.sql.gz` works).

**From another DevStack machine.** Back up the site there (⋯ → Back up now), copy the stamped folder over, Import…
it here. The manifest carries the PHP version.

**From MAMP or MAMP PRO on the same machine.** Copy `sites.tsv` to `sites.local.tsv` (git-ignored), list your hosts
(host, folder, PHP, MAMP database, protected flag) and run `devstack migrate <host>` per site or `devstack
migrate-all`. Each site's database is copied out of MAMP's MySQL on port 8889 into MySQL 8.4 and its URLs rewritten;
MAMP's copy is never touched, so the rollback is "start MAMP". `devstack mamp-backout` removes MAMP's hosts entries,
helper daemon and shell hooks once you are done. Details in `docs/migrating-from-mamp.md`.

**Not WordPress.** `devstack new tool --empty` links an empty folder with a placeholder `index.php`. For anything
already on disk: `cd ~/Sites/<folder> && valet link && valet secure`. Valet serves Laravel, plain PHP and static
sites with its built-in drivers.

## PHP versions, WP-CLI and Xdebug

- Sites without a `.valetrc` run the default, PHP 8.4. `--php` on `new`/`import` isolates a site; for an existing one:
  `printf 'php=php@7.4\n' > ~/Sites/site/.valetrc && valet isolate php@7.4 --site=site`.
- A site has no php-fpm process of its own: every site on a PHP version shares that version's pool (one socket per version).
  `devstack restart <site>` therefore resets the *workers serving that site*: a PHP worker sits in the folder of the script
  it runs and goes back to php-fpm's own folder when the request ends, so a worker whose working directory is inside the
  site is stuck on it. Those get SIGTERM (SIGKILL after 3 s), the pool forks fresh ones on the next request, and the other sites keep
  their workers. An idle site has nothing to reset and the command says so. A changed `php.ini` setting or extension
  needs the version's whole php-fpm restarted instead (`devstack service php@X.Y restart`).
- php-fpm runs only for the default version and for versions some site isolates. Stop an idle one with
  `devstack service php@8.2 stop` or the switch on the app's PHP tab.
- `wp` follows the site you are in: from the site root or any folder below it (a plugin you are working on), it
  runs WP-CLI under the PHP in the nearest `.valetrc`; outside a site it runs the default. Bootstrap links that
  wrapper (`shims/wp`) into `~/.local/share/devstack/bin` and puts it first on PATH in `~/.zshrc` (interactive
  shells) and, guarded against stacking, in `~/.zshenv` (ssh commands, IDE tasks, agent shells: a bare PATH there
  holds no Homebrew, so the wrapper finds Homebrew itself, as every `bin/` script does; `mysql`, `php`, `composer`
  and the rest of `shims/links` are symlinked into the same directory for the same reason, and `devstack doctor`
  checks them; only zsh reads `~/.zshenv`, so `bash -c`, cron and launchd still need absolute paths). It works in terminals, IDEs
  and scripts alike, and warnings go to stderr so piped output and `--format=json` stay clean. From
  anywhere else, `devstack wp <site> plugin list`. (`valet php` alone only reads a `.valetrc` in the exact folder you
  are in, not in parent folders. `valet composer` has the same limit for Composer.)
- Xdebug is installed for every version and off by default because it costs speed. The Xdebug checkbox on the app's
  PHP tab, or `devstack xdebug on --php 8.4`, turns it on in trigger mode (port 9003, restarts that php-fpm); start a session with the `XDEBUG_TRIGGER=1` cookie,
  a browser helper extension, or `XDEBUG_TRIGGER=1 wp …`. No path mappings are needed, everything is local.

## Protected sites

Mark a site `protected=yes` in `sites.local.tsv` and the tooling will not remove it (`devstack remove` and the app refuse),
will not batch-migrate it, and will only migrate it with an explicit backup flag. Backups are still allowed; they are
read-only on the site.

## One-click login

The key icon on a site row, "Log in to wp-admin" after creating a site, or `devstack login <site>`: each mints a 48-hex one-time token, stores
its SHA-256 as a 60-second transient through WP-CLI, and opens `<home>/?uo_login=<token>`, where `<home>` is
`https://<site>.test`, or the public URL while a tunnel serves the site. The `uo-local-autologin.php` mu-plugin,
installed into every site by `bootstrap`, `new`, `import`, `migrate` and on first `login`, checks that the host the
request arrived with ends in `.test` (devstack's tunnels send `<site>.test`), deletes the transient, compares hashes
with `hash_equals`, sets the auth cookie and redirects to wp-admin. A reused or expired link gets a 403. `--user <login>` picks another account; the default is
the first administrator (the first super admin on multisite).

`--to <path>` lands on a page instead of the dashboard (a post's editor, a settings tab, a plugin screen), for people and for scripts that
take screenshots: `devstack login myplugin --to '/wp-admin/post.php?post=65&action=edit'`. The path is stored with the token
(the link itself does not change) and is relative to the site's home URL. It must be a plain same-site path: one leading slash, no
host, no `//`, no backslash, no control characters, at most 2000 bytes. `devstack` refuses anything else before it mints a token, and the
mu-plugin checks again and sends the path through `home_url()`, so the link can never become an open redirect. Without `--to` nothing changes.

## Sharing a site publicly

`devstack share <site>`, or Share publicly in the app's site ⋯ menu and the globe in the dashboard's Actions column, gives a local site a
public URL through Cloudflare, detached, until you stop it:

- **A hostname on your zone (the reliable path).** If `~/.cloudflared/config.yml` has an ingress rule whose
  `service` is `https://<site>.test`, the named tunnel runs and that hostname is the URL. A site without a rule gets
  one automatically: the hostname follows the pattern of the rules already there (`dev-wp.example.com` becomes
  `dev-<site>.example.com`; override with `share_hostname_pattern` in `~/.local/share/devstack/settings.json`,
  `{site}` as placeholder), the rule is written with the right host header and `noTLSVerify`, and `cloudflared tunnel
  route dns` creates the DNS record. Stable URLs, so webhooks configured once at Zapier or Stripe keep working.
  `--hostname H` picks the name by hand. Note that the named tunnel serves every hostname in the file at once: while
  it runs, all mapped sites are public, and each shows a green *live* pill in its row.
- **Quick tunnel (fallback only).** Without any named tunnel you get a random `*.trycloudflare.com` URL. In practice
  Cloudflare's edge answered 530/1033 for minutes on those, so set a named tunnel up once (`cloudflared tunnel login`,
  `cloudflared tunnel create <name>`) and forget about it.

`--stop <site>` unshares one site: its rule is switched off in `config.yml` (commented with `#off`, so a hand-picked
hostname survives) and the tunnel restarts for the sites that remain; `--stop` alone ends devstack's tunnel (the rules
stay, and a tunnel another project started keeps running). `--status` and
`devstack status` show what is public. In both the app and the dashboard the shared site's own row carries the public
URL (copy, open) and the green globe unshares that site; nothing sits up top.

WordPress under a foreign hostname would normally redirect to its `.test` address. The `uo-local-share.php`
mu-plugin, present in every site, does what the old per-developer "Cloudflare Tunnel Support" block in
`wp-config.php` did, for every site and any hostname: while a site is shared it rewrites `$_SERVER['HTTP_HOST']`,
`SERVER_NAME`, `SERVER_PORT` and `HTTPS`, filters `home`/`siteurl` at priority 99 (above a `WP_HOME` constant) and
disables canonical redirects. Pages, the login form, wp-admin redirects and REST all answer under the public URL.
Those wp-config blocks can be deleted.

While a connected cloudflared tunnel serves a site, that site carries ONE hostname in every context: the tunnel,
WP-Cron, WP-CLI and anything else built from `home_url()` see the public URL, so a plugin that registers its site
with a remote service (callback URLs, a site name) registers the public one. The mu-plugin asks cloudflared itself:
each connector's metrics server (`127.0.0.1:20241`–`20245`) reports whether it is connected and which ingress it is
serving, so it does not matter who started the tunnel (`devstack share`, or `cloudflared tunnel run <name>` from
another project's script). A rule that only sits in `config.yml` pins nothing while its tunnel is down: the site is
back on `https://<site>.test` within 15 seconds of the tunnel stopping, at once when `devstack share --stop` stops it.

While pinned, pages on the `.test` address still load but link to the public host, and wp-admin and the login form
redirect there, so use the public URL; one-click login opens it. With the tunnel down nothing changes.

## Backups, archive, restore, clone

⋯ → Back up now on a site row, or `devstack backup <site>`, writes `~/Backups/DevStack/<site>/<YYYYMMDD-HHMMSS>/` holding `files/` (an APFS clone of the
site folder: instant, and space-free until either side changes), `db.sql.gz` (`mysqldump --force`, so a stale view
cannot abort it) and `manifest.json` (name, PHP version, database, table count). A 260 MB site backs up in under
three seconds.

- **Archive** (`devstack archive <site>`, or ⋯ → Archive in the app) backs up, then removes the site. It refuses to
  remove anything when the backup fails. Archive compresses by default (`files.tar.zst`, minutes for a multi-gigabyte
  folder) because its point is to free the disk: an APFS clone would keep sharing blocks with the deleted site and
  free only the database. `--no-compress` (untick the box) keeps the instant clone. Restore and Import unpack either.
- **Save points** (`devstack backup <site> --db-only --label "before X"`, or ⋯ → Save point) are database-only
  backups, a few hundred KB, seconds. `devstack restore <site> --db-only [--from DIR]` or **Roll back database** in
  Backups… drops and rebuilds the database from one; files stay.
- **Footprint**: `devstack status` carries each site's database size (live, from `information_schema`) and folder
  size (from `devstack sizes --refresh`, which the 03:30 run performs; a `du` over 80 GB takes minutes, so it is
  never done on a status read). The app's Sites tab and the dashboard's Site column (under the name) show the same numbers, sort by
  them, and can trigger a fresh measurement.
- **Restore** (`devstack restore <site>`, newest backup by default, `--from DIR` for another) puts the site back
  verbatim: files cloned back, wp-config untouched, so the same database name, user and password, `.valetrc` PHP
  version, same URL, no rewrite. `--replace` first takes a safety backup of the current site and removes it.
  Protected sites are restored only while absent.
- **Clone** (`devstack clone <site> <new>`) backs the source up and imports the backup under the new name: own
  `wp_<new>` database and user, every URL rewritten, same logins.
- **Prune** (`devstack backups --prune --keep 5 [--older-than 30]`) deletes older backups per site; the newest one
  always survives. `devstack backups --delete <dir>` removes one. Nothing prunes automatically.

## Cleanup: databases no site owns

A machine that runs parallel test suites (PHPUnit lanes, several agents at once) piles up throwaway databases, and
nobody owns dropping them. `devstack cleanup` lists every database that no site owns, grouped into runs (the lanes of
one test run share a tag):

- **Owned** (never listed): the `DB_NAME` of every linked site's `wp-config.php` (the docroot's, else the parent
  folder's, as WordPress finds it; commented-out lines are ignored), every `db` in `sites.local.tsv`, and the system
  schemas. Names never decide ownership: imported sites have random database names. A wp-config that names `DB_NAME`
  without a literal (`getenv()`, a constant, an include) cannot be read: `--json` then carries a `warnings` entry and
  the tab shows it, and until it is fixed only a database that has the lane suffix **and** a test options table counts
  as throwaway; everything else is unknown (and so is dumped before it is dropped).
- **Throwaway**: the name ends in `_single_<n>` or `_multisite_<n>` (the lane suffix), or an options table has a test
  prefix (`test_…options`, `wptests_…options`). **Unknown**: neither. Unknown is listed, never pre-selected, never
  swept.
- **Locked**: a live connection uses the database, or it was written to in the last 30 minutes. Last write is the later
  of the newest table-file time and MySQL's `UPDATE_TIME` (read with the statistics cache off: its default of a day
  makes `UPDATE_TIME` stale).
- `--json` prints the same listing the dashboard reads.
- **Drop**: `devstack cleanup --drop <database|run>… --yes` (`--dry-run` shows what it would do, no `--yes` needed). A
  run tag drops all its lanes. It re-scans at drop time, so a database written to after the listing you looked at is
  refused as locked; a run with any locked lane is refused whole. Owned, locked and pinned are refused, and so is a
  database whose `DROP` fails (`drop_failed`: a client holds a lock on one of its tables; the wait is capped at 30 s),
  with exit 1 and the reasons in `--json`. A run whose tag equals an owned database's name (lanes `x_single_0` next to
  the site database `x`) drops the lanes and leaves `x` alone. Anything that is not throwaway (an unknown database) is dumped first to
  `~/Backups/DevStack/_dropped/<stamp>/<db>.sql.zst`; a throwaway is dropped without a dump. A target that matches
  nothing is reported under `already_gone`, so rerunning an interrupted drop is safe.
- **Pin**: `--pin <run>…` / `--unpin <run>…` keeps a run out of pre-selection, the sweep and drops (unpin first). Pins
  live in `~/.local/share/devstack/cleanup.json`.
- **Sweep**: `devstack cleanup --enable-sweep` once per machine (the setting survives `devstack update`; it is off in the
  code because the repo is public and another tool's database can look like a lane). The sweep drops only the
  parallel-lane databases: the name ends in `_single_<n>` or `_multisite_<n>` **and** an options table has a test
  prefix, no site owns it, nothing is connected to it, its last write is older than 48 hours (`--older-than <hours>`),
  and it is not pinned. Each drop is appended to `~/Library/Logs/DevStack/cleanup-sweep.log` (time, name, bytes); the
  04:00 log rotation leaves that file alone, because it is the only record of what the sweep deleted.
  `devstack cleanup --sweep --dry-run` shows what it would drop now, switch or not; `--json` lists the same under
  `sweep.next`. Fewer lane databases alive at once also keeps MySQL's catalog (`mysql.ibd`) from growing back.

### Compact MySQL: getting `mysql.ibd` back

MySQL's catalog file `mysql.ibd` grows with every table ever created and never gives the space back, and no in-place
shrink exists (`OPTIMIZE` on it is refused, `ALTER TABLESPACE mysql` is a reserved name). Dropping databases frees
their own files only. On a machine that once held hundreds of test databases it can sit at several GB, mostly free
space (`devstack cleanup` shows its size and free part). `devstack mysql-compact --yes` rebuilds it:

1. refuses if any other client is connected or the disk cannot hold the dump plus a new data folder (twice the data
   plus 2 GB, estimated from live content), makes MySQL **super-read-only** so a late writer (a wp-admin tab, WP-Cron, a
   suite starting) fails loudly instead of being restored over, then writes a compressed dump of everything, users and
   grants included, to `~/Backups/DevStack/_mysql-compact/<stamp>/`;
2. stops MySQL, **renames** the data folder to `<datadir>.before-compact-<stamp>`, initialises a fresh one (root
   without a password, as before), starts MySQL on it and restores the dump;
3. checks that the schema, table and user counts equal the counts before, and rolls back by itself if they do not.

The old folder stays until `devstack mysql-compact --finish`: that is the moment the space returns. State lives in
`~/.local/share/devstack/mysql-compact.json`, so a run killed halfway resumes at the next step when run again, except
that a run interrupted **before** MySQL was stopped starts over with a fresh dump (MySQL kept taking writes, so the old
dump is stale). The read-only fence is lifted whenever a run ends before the stop; if a run is killed outright
(`kill -9`) MySQL stays read-only until the next `devstack mysql-compact --yes` or `--rollback`. The move, the new data
folder and the restore refuse to run while a MySQL is up that should not be, and the restore refuses a server that is not
running on the new data folder.
`--rollback` puts the old folder back and starts MySQL on it. `--status [--json]` shows the step. MySQL is down for
minutes, so every site and running test suite fails meanwhile: stop them first, and drop the throwaway databases
before (`devstack cleanup --drop …`), so they are neither dumped nor restored. Verified on a throwaway server:
users keep their passwords, and a catalog grown by churn went back to the size of a fresh one.

## Logs and retention

- nginx and PHP errors land in `~/.config/valet/Log/`; the php-fpm master log, Redis and Mailpit in
  `/opt/homebrew/var/log/`; MySQL in `/opt/homebrew/var/mysql/*.err`; each WordPress site in its `wp-content/debug.log`.
- The dashboard (`https://dashboard.test`) has Overview, PHP, Services, Upgrades, Logs, Cleanup and Tools tabs. It reloads once a minute
  while visible, never while hidden, and has a Refresh button. Its Logs tab tails any log with severity colouring and a
  filter, and the masthead turns red when launchd reports a service in error or macOS wrote a crash report for a stack
  process in the last 24 hours: the failures WordPress itself cannot report.
- Retention: the `com.devstack.logs-prune` LaunchAgent runs `bin/logs-prune` daily at 04:00. Each log is copied to
  `.1` and truncated in place, so writers keep appending; `.1` files older than 48 hours are deleted and any live log
  over 100 MB is rotated at once.
- The Cleanup tab lists the databases no site owns, one row per test run (lanes grouped), with a Looks tag (throwaway or
  unknown), created and last-write times, locked or idle, and size. Throwaway, idle, unpinned runs are pre-ticked;
  locked and pinned rows cannot be ticked; **Drop selected** asks for a second click and then drops 25 databases per
  request with a running count (a request has 60 s before nginx gives up), so a few hundred databases are fine. Below it: the nightly-sweep switch
  and its hours, and the MySQL catalog card (size, free part, **Compact MySQL…** with progress, then **Finish** or
  **Roll back**). Every button runs `devstack cleanup` or `devstack mysql-compact`.
- Dashboard writes (services, Xdebug, upgrades and the nightly setting, favourites, sharing, one-click login, folder
  sizes, PHP repair, clearing a log, dropping or pinning databases, the sweep, compaction) are POST requests that require the `X-Devstack: 1` header and only call the
  `bin/` commands with allow-listed arguments, so another website open in your browser cannot trigger them.

## Guards

What keeps a bad plugin, a stuck request or a forgotten service from ruining the afternoon:

- **launchd restarts** php-fpm, MySQL, Redis, Memcached and Mailpit if they crash (Homebrew sets `KeepAlive`).
  nginx and dnsmasq have no such flag, so a LaunchAgent, `com.devstack.watchdog`, runs `devstack watchdog` every
  five minutes: when launchd still has one of them loaded but no process is running, it restarts it, logs it
  (`devstack logs watchdog`) and the app notifies. A service you stopped on purpose is unloaded and left alone.
- **php-fpm pool guard** (`php/zz-devstack-fpm.conf`, installed for every version): up to 20 workers instead of
  Valet's 5 (wp-admin fires several requests at once and the pool hit its ceiling on day one), a request killed after
  300 s, and anything slower than 15 s written with a stack trace to `~/.config/valet/Log/php-fpm-slow.log`
  (`devstack logs slow`). Workers exist only while a version has work (`pm = ondemand`): one is forked per request
  burst and exits after 10 s idle, and a busy pool recycles each worker after 200 requests. A PHP worker keeps the
  memory of the largest request it served until it exits; under Valet's `dynamic` every running version kept 2–6
  workers for days (on 4 Dec 2026 PHP 8.3, with no site left on it, held 820 MB in six 4-day-old workers). The fork
  costs about a millisecond and OPcache lives in the master, so nothing recompiles.
- **MySQL** (`mysql/zz-devstack.cnf`): binary logging off (it had grown to 7 GB in a day and earned mysqld a
  macOS "disk writes" report), `innodb_flush_log_at_trx_commit = 2`, a 256 MB buffer pool and `performance_schema`
  off (mysqld went from 1.2 GB to 367 MB on a Mac that also runs a local LLM; the buffer pool was 512 MB for import
  speed, so an import whose working set passes 256 MB now reads more from disk: raise it in the file for a bulk
  import), a 2 GB redo log (hot pages coalesce instead of being flushed every 100 MB of redo: 17% fewer bytes written
  under a test-suite-shaped load, 2 GB of disk), 256 MB packets for big imports. Bootstrap installs it and deletes
  the stale binary logs once MySQL runs without them. The redo log is about three quarters of what a test suite
  writes and no setting lowers it, so a long suite still earns a report. With `performance_schema` off,
  `performance_schema.processlist` is empty: `cleanup` and `mysql-compact` read connections through
  `mysql_processlist` (`bin/lib.sh`), which falls back to `information_schema.PROCESSLIST`.
- **Runaway watch** in the app: process CPU and memory are sampled every 3 s while the panel is open and once a
  minute while closed; a service above 120% CPU for 90 s or over 3 GB gets a line with a Restart button and a
  notification.
- **macOS reports**: `devstack logs crashes` lists crash reports (`.ips`) and resource reports (`.diag`: disk
  writes, CPU, wakeups) for stack processes. Crashes are red, resource reports orange, in the app, on the dashboard
  and in `devstack doctor`. macOS files a disk-writes report once a process writes about 2 GB in a day, which MySQL
  does routinely behind a PHPUnit suite (each test rolls back, and `TRUNCATE` recreates the table file). Reports
  under 256 KB/s stay in `devstack logs crashes`, marked routine, and raise no notice. A report above
  that is either a long suite (a mini filed 137 GB in 13 h, 2.9 MB/s, mostly undo and dictionary writes) or one
  table rewritten in a loop. While `performance_schema` is on, `devstack doctor` tells them apart from the bytes
  written since MySQL started: undo, dictionary and tables, and a warning naming the table when one table alone takes
  over 256 KB/s. `mysql/zz-devstack.cnf` turns it off to save memory; turn it back on there to investigate.
- **Homebrew's `www` pool**: every `brew upgrade` or `reinstall` of a PHP puts back `php-fpm.d/www.conf`, a pool on
  `127.0.0.1:9000`. The first php-fpm to start takes the port and every other version dies at startup, so all their
  sites answer 502. `fpm_disable_www_pools` in `bin/lib.sh` renames it to `www.conf-backup`, as Valet does, wherever
  Valet owns the pools: `stack-upgrade`, `php-repair`, `bootstrap`, `devstack service php@…` and `devstack restart`
  run it before they start PHP, and the watchdog runs it every five minutes for upgrades made by hand.
- **`devstack doctor`**: DNS resolver and dnsmasq, nginx and its config, ports 80/443 and which program holds them (by
  path, so LocalWP's router nginx is caught), php-fpm per version against the sites that need it, a PHP version sites
  use that Homebrew no longer has (its `php` formula moved on), a missing Valet pool, pool drop-ins older than the
  repo's, Homebrew's `www` pool, PHP extensions that fail to load, MySQL (and the table file it has written the most), Mailpit, Redis, Memcached, launchd errors, certificate expiry (Valet signs sites for a year),
  sudoers trust, the devstack link, the four LaunchAgents, free disk, old root-owned PHP builds Homebrew cannot clean,
  backup size, the stray wp-config trap, recent reports. Every finding comes with the command that fixes it. Exit 1
  when something is red.
- **Logs** rotate daily and never outlive 48 hours (see below).

## Keeping the stack current

Two different things update, and both are prompts by default.

**The stack itself (Homebrew formulae: PHP, MySQL, nginx, Redis, Mailpit, extensions).** A LaunchAgent,
`com.devstack.upgrade`, runs `devstack upgrade --nightly` at 03:30 (or on the next wake), followed by
`devstack sizes --refresh`. It runs `brew update`,
lists the outdated stack formulae and sorts them by version distance: **patch** releases (`x.y.Z`, the security and
bug-fix line) and **minor/major** releases. By default it changes nothing and only reports. The report lives in
**Upgrades**: a section of the app's panel (its label shows the count, *Upgrades 4*) and a page in the dashboard's
sidebar (with the same count). Both show one table:

- **Available**: each outdated package, installed → new version, riskiest first. *Major* and *Minor* releases wait
  for you; *Patch* is bug and security fixes; *Rebuild* is the same version rebuilt by Homebrew against updated
  libraries. Each row says which service restarts afterwards.
- **Last run**: what the last upgrade changed (from → to), what failed, and which services were restarted.
- **Upgrade all** (when minor or major releases wait), **Upgrade now** / **Patches only**, and **Check now**.

![Stack upgrades in the panel](docs/img/panel-upgrades.png)

If you would rather not wait, tick **Apply patch releases automatically at 03:30** on the Upgrades section or page. From then on the 03:30 run applies patch releases unattended, restarts the services that changed, and
reports what it did the next morning. Minor and major releases are never applied unattended; they can change
behaviour, and a `php` formula jump moves the older PHP out from under its sites (8.5 → 8.6 did on 4 Dec 2026;
`stack-upgrade` then runs `php-repair`, which installs the versioned `php@8.5`). From the terminal:

```bash
devstack upgrade --check            # brew update + report (what the nightly run does by default)
devstack upgrade --auto             # apply patch releases now, restart what changed
devstack upgrade --all              # apply everything outdated, restart what changed
devstack upgrade --set-auto patch   # let the nightly run apply patch releases (off | patch | all)
devstack logs upgrade               # what the nightly run did
devstack php-repair 8.6             # PHP 8.6 not serving: missing formula, missing Valet pool, broken extensions
```

**This repo (scripts, dashboard, app).** See below.

## Updating and uninstalling

The app checks the repo's origin once every six hours (and 20 seconds after launch). When commits are waiting it
shows an **Update available** line with the count and the newest commit; **Update** pulls, re-runs `bootstrap.sh`
and streams the log into the task window. If `app/` changed, a **Rebuild and restart DevStack** button finishes the
job. Nothing is ever applied without that click: an unattended pull could restart php-fpm under a debugging session
or break every teammate at once on a bad push.

![Update available](docs/img/panel-update.png)

From the terminal:

```bash
devstack update --check         # fetch and report (safe on a timer)
devstack update                 # git pull --ff-only, then bootstrap.sh; rebuilds the app when app/ changed
devstack app install            # rebuild and relaunch the app by hand
```

To remove DevStack (sites in `~/Sites`, databases under `/opt/homebrew/var/mysql` and backups stay until you delete
them):

```bash
devstack uninstall --yes            # the app, the four LaunchAgents, any share tunnel, Valet, the data services, the devstack command
devstack uninstall --yes --purge    # also ~/.local/share/devstack (phpMyAdmin, settings, caches)
```

Homebrew formulae stay installed; the last line it prints is the `brew uninstall` command that removes them.

## Repo layout and ground rules

```
Brewfile              php 7.4–8.6 (+ redis/imagick/memcached/xdebug per version), mysql@8.4, mailpit, redis, memcached,
                      wp-cli, composer, cloudflared, zstd
bootstrap.sh          idempotent; the only thing anyone must run (`--app` also builds and installs the menu-bar app)
php/                  zz-uo-dev.ini (conf.d/) and zz-devstack-fpm.conf (php-fpm.d/), copied into every PHP version
mysql/                zz-devstack.cnf: MySQL tuned for local work
drivers/              LocalValetDriver for subdirectory multisites
mu-plugins/           uo-local-ssl.php (trust the local CA), uo-local-autologin.php (one-time login), uo-local-share.php
                      (public hostname while a tunnel serves the site); .test sites only
dashboard/            dashboard.test (PHP + a little JS)
bin/                  THE CONTRACT — devstack (dispatcher)  site-new  site-import  site-backup  site-restore  site-clone
                      site-remove  site-login  site-php  site-share  site-cache  site-sizes  site-favorite  php-xdebug
                      php-repair  service  stack-status  stack-upgrade  doctor  watchdog  update  uninstall  logs
                      logs-prune  cleanup  mysql-compact  migrate-site  migrate-all  mamp-backout  app
completions/          zsh completion for devstack
app/                  DevStack.app: SwiftUI MenuBarExtra + Swift Charts, Swift Package; only ever runs `devstack …`
                      Icon.svg is the single icon source (app icon, menu-bar template images, dashboard favicon)
sites.tsv             example inventory; your real one goes in sites.local.tsv (git-ignored)
docs/                 migrating-from-mamp.md, screenshots (docs/img); docs/private/ is git-ignored for your own runbooks
```

- No Docker for WordPress. Homebrew formulae and native binaries only.
- `bootstrap.sh` never depends on `app/`. The app never talks to brew, valet or MySQL directly; it calls `devstack`.
- Scripts are idempotent: re-running one on an existing site is a no-op.
- Nothing edits `php.ini` in place; PHP settings go in `php/zz-uo-dev.ini`.
- Valet's machine-local state (`~/.config/valet`) and SQL dumps are never committed.

## Things learned the hard way

- **A re-pointed symlink kept serving the old checkout.** A plugin linked to a git worktree and switched with
  `ln -sfn` still ran the old code from some php-fpm workers for up to two minutes: every worker caches resolved
  paths for `realpath_cache_ttl` seconds (default 120) and the pool runs up to 20 workers, so one page could mix
  both checkouts. `php/zz-uo-dev.ini` sets it to 1 s (never 0: that means "never expire"); `tests/realpath-cache.test.sh`
  proves it with real PHP. The ini is picked up by `devstack update` (bootstrap copies it) but php-fpm reads it
  at start, so restart once afterwards: the PHP tab's restart per version, or `devstack restart`.
  `devstack restart <site>` does not help here: it only resets busy workers, and the stale entries sit in idle ones.
- Pre-release PHP (8.6) is rebuilt by its tap without a version bump, so an upgraded extension can target a newer
  PHP build than the one installed ("Unable to initialize module ... module API=2026…"). After every upgrade,
  `stack-upgrade` checks each touched PHP and runs `php-repair`, which reinstalls that PHP and all its extensions
  from the current bottles. The PHP page shows a **Repair** button, and `doctor` flags it.
- Valet runs php-fpm, nginx and dnsmasq as root, and `brew services` then makes their `bin/` root-owned. After an
  upgrade `brew cleanup` cannot delete the old build (about 100 MB each); `doctor` lists them with the `sudo rm -rf`
  line to run.
- `brew upgrade` reads stdin. Inside a `while read` loop it swallowed the rest of the list; give it `< /dev/null`.
- Homebrew installs `etc/php/<v>/php-fpm.d/www.conf` whenever it is missing, and Valet renames it away, so every PHP
  upgrade brings it back: after the 21 October upgrade PHP 7.4 restarted first, took port 9000, and PHP 8.4 (the
  default, every site) failed "unable to bind listening socket" every ten seconds until morning. See Guards.
- `brew services list` reports each formula twice when Valet runs it as root: loaded ("error", exit 78) in the root
  domain and "none" in the user's. Merging the two on "started or not" hid a dying php-fpm as merely off;
  `services_json` in `bin/lib.sh` keeps started, then error, then any other loaded state. And launchd says "started"
  the moment it has a pid, before php-fpm has read its pools, so `bin/service` looks again two seconds later and
  exits 1 with php-fpm's own reason when it did not stay up.
- A Mac migrated from Intel with Migration Assistant, or a Terminal with "Open using Rosetta" ticked, reports
  `x86_64` on an M-series chip and carries an Intel Homebrew in `/usr/local`. Homebrew then says "Tier 3", has no
  bottles, and builds PHP from source until the missing Command Line Tools make it fail. Bootstrap checks
  `hw.optional.arm64`, `sysctl.proc_translated` and the prefix before installing anything.
- `brew bundle` un-links keg-only `php@8.4` and hides what it is doing for minutes at a time (it printed 45
  "Installing …" lines on a teammate's Mac and then sat silent in a from-source build). Bootstrap now installs the
  Brewfile one formula at a time, says bottle or source up front, and re-links `php@8.4` itself before Valet runs.
- Valet's `valet` wrapper re-execs itself through `sudo`; the sudoers alias from `valet trust` matches
  `/opt/homebrew/bin/valet` only, and in a non-TTY shell the wrapper's own sudo hop still prompts. `valet()` in
  `bin/lib.sh` goes through `sudo -n` directly once trust exists.
- Valet 4.12.0 answers `.test` with `::1` but its nginx stubs only listen on `127.0.0.1`; bootstrap patches the stubs
  and the generated confs (`listen [::1]:…`) so Safari does not 404.
- Mail from Valet sites reaches whatever listens on :1025. If MailHog (MAMP) still runs there, stop it and
  `brew services start mailpit`; the sites need no change because `sendmail_path` already points at `mailpit sendmail`.
- Right after `valet secure`/`isolate`, nginx and php-fpm restart; a smoke test fired immediately sees 502/503.
  `wait_for_site` in `bin/lib.sh` polls first.
- `WP_HOME`/`WP_SITEURL` constants in wp-config override the database; import and migrate rewrite or drop them.
  `display_errors=On` sends CLI warnings to stdout, so WP-CLI runs with `-d display_errors=stderr` whenever its
  output is captured.
- `wp search-replace` skips `guid` on purpose; a handful of old GUIDs remain and that is fine.
- A stale `VIEW` whose base table is gone makes `mysqldump` abort. Dumps run with `--force`, imports compare base
  tables only and report missing views.
- View `DEFINER`s must exist before `CREATE VIEW` runs on import: the site's DB user is created first, and any extra
  definer (e.g. a test-suite DB user) must be created by hand beforehand.
- Some sites move wp-login.php (`/login/`, `/frontend-login/`); the login-form smoke check is informational only.
- MAMP PRO rewrites `~/.profile` (PATH plus `php`/`mysql`/`python` aliases) every time it runs, even on quit.
  `bin/mamp-backout` strips it and appends a guard to `~/.zshrc` that un-aliases and de-paths anything MAMP re-adds.
- WordPress and WP-CLI look one directory *above* a site for wp-config.php. A stray `~/Sites/wp-config.php` breaks
  `wp config create` for every new site. Keep `~/Sites` free of loose WordPress files.
- Under `set -o pipefail`, `tr … < /dev/urandom | head -c N` kills the script with SIGPIPE. `random_secret` reads a
  fixed chunk first.
- Xdebug from `shivammathur/extensions` ships as `conf.d/20-xdebug.ini`; off = renamed to `.off`. Bootstrap turns it off
  the first time it sees it, then `bin/php-xdebug` owns the state.
- Homebrew's newest PHP is the `php` formula, only *aliased* `php@X.Y` (service name `php`). Current Homebrew still
  links `opt/php@X.Y`, but into `Cellar/php/`, so "is there an `opt/php@X.Y`" does not tell the formula: `php_formula`
  in `bin/lib.sh` resolves the link, and every script that needs the formula or service name uses it. `php_bin` maps
  the binary. On 4 Dec 2026 `php` moved from 8.5 to 8.6: the 8.5 alias link went, `php@8.5` became a versioned
  keg-only formula nobody had installed, and the three sites isolated on 8.5 answered 502. `php_formula` now answers
  `php` for a missing version only when `php` carries it, so `php-repair 8.5` installs `php@8.5`.
- Valet writes a version's `valet-fpm.conf` (user, socket) only on `valet use` or `valet isolate`. The 8.6 that
  Homebrew's move brought had only `www.conf` and our `zz-devstack.conf`, whose `[valet]` section alone names no
  user, so php-fpm, run as root, refused to start ("[pool valet] 'user' directive has not been specified") and launchd
  retried it every ten seconds. `fpm_ensure_valet_pool` writes the file from Valet's own stub; bootstrap, `php-repair`
  and `stack-upgrade` run it.
- Valet 4.12.0 knows PHP versions up to 8.5. Bootstrap appends newer tap builds (8.6) to its `SUPPORTED_PHP_VERSIONS`
  so `valet isolate php@8.6` works; re-applied after every `composer global update`.
- The Redis *cask* cannot be managed by `brew services`; use the `redis` formula. A `redis.conf` with `daemonize yes`
  makes launchd think the service died; keep `daemonize no`. A Docker Redis bound to `*:6379` coexists with
  Homebrew's on `127.0.0.1:6379`, and `127.0.0.1` reaches Homebrew's.
- "Class not found" fatals after switching plugin branches are a stale Composer classmap: `composer dump-autoload`
  in the plugin repo, not a stack problem.
- The 2026 macOS SDK implements SwiftUI's `@State` as a macro whose plugin ships only with Xcode; the Command Line
  Tools cannot expand it ("plugin for module 'SwiftUIMacros' not found"). `app/` uses tiny `ObservableObject` form
  models instead of `@State` so it builds on either toolchain. `bin/app` prefers Xcode's toolchain when
  `xcodebuild -checkFirstLaunchStatus` passes and falls back to the Command Line Tools otherwise.
- `devstack app snapshot` orders its windows front without activating the app: an early version activated itself and
  swallowed a keystroke meant for another app. Never call `activate(ignoringOtherApps:)` from unattended code.
- macOS ships bash 3.2. Inside `$( … )`, a `case` pattern written as `*.ips)` ends the command substitution early
  ("unbound variable" from a line that sets it); write patterns as `(*.ips)`. `mapfile` does not exist either.
- Homebrew's service plists are `sh.brew.<formula>.plist` now (not `homebrew.mxcl.*`); every stack service has
  `KeepAlive` except nginx.
- php-fpm merges a second `[valet]` section from `php-fpm.d/zz-devstack.conf` over Valet's `valet-fpm.conf`, so pool
  tuning survives Valet regenerating its file.
- `nohup` on macOS refuses to run at all when there is no controlling terminal ("can't detach from console"), which is
  exactly the situation under php-fpm. Background work started from the dashboard uses a plain `cmd < /dev/null
  > log 2>&1 &` (plus `trap '' HUP` and `disown` in bash) instead.
- A GUI app starts with a bare environment. `bin/devstack` puts `/opt/homebrew/bin` first on `PATH`, and the sudoers
  rules from `valet trust` cover any process of the user, so `valet` and `brew services` work from the app without a TTY.
