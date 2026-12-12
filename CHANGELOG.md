# Changelog

One version number for the whole repository (file `VERSION`, git tag `vX.Y.Z`). The `stable` branch always points
to the latest published tag: the commands shown in the clone-DDOS subscriber area use it. `main` is work in progress.
Each `setup.sh` downloads the files of its own tag, so the script and the software it installs always match.

## Unreleased (main)

- `linux-server/setup.sh`: the installation asks no key any more. Step 7 keeps the current link on an update; a new
  server is installed **not linked to an account** (nothing filtered, nothing sent). `--key` stays for unattended
  installs. "Next" explains how to link it.
- `cddos-feed-server`: runs without `FEED_URL` (not linked: no table, logged once a day, `status` says so);
  new command `cddos-feed-server link` (device key typed on the terminal, checked, then written).
- `install.sh`: `--url` optional.
- New **`cddos`** (light edition, terminal over SSH): full-screen read-only view of the server — summary of what to
  check (no firewall, risky services on the Internet, SSH passwords / root login, refused SSH attempts), firewall in
  place (firewalld with open ports resolved, ufw, nftables, iptables, fail2ban), listening ports and where they are
  reachable from (closed by firewalld or not), refused SSH attempts per hour over 24 h with top addresses and
  accounts, the clone-DDOS client (link, mode, listed addresses seen, log). Changes nothing, sends nothing, no network
  request. `cddos --text` prints it. Installed by setup.sh (menu choice 1; choice 2 installs it too until the web page).

## 0.5.0 — 2026-12-12

First version of the one-command installation (replaces the test versions 0.4.0 to 0.4.10 published the same day).

- `linux-server/setup.sh`, one command, no key in it: checks that the client can be installed, then installs it.
  - First screen: language (Français / English, default = system language, `--lang`). Screen cleared at start,
    colours (green ok, yellow notice or exposed, red error or missing), `Q` to quit at every question.
  - **A. Inventory**, on every run, read only: 0 clone-DDOS already on this machine (version, service, mode, device,
    ports, allowlist), 1 system and required tools, 2 network interfaces and addresses (public or behind a router,
    with the other ways to protect a whole network), 3 firewall in place (firewalld, ufw, nftables tables, iptables,
    fail2ban), 4 listening ports (program, listening address, reachable from the internet or local network only),
    5 your connection (SSH address).
  - **B. Ready to install cddos-feed**: what will be done, then the edition: 1 light (interface in the terminal),
    2 web (terminal + local web page), Q quit. The interfaces come with a later version: for now both install the
    protection only (choice kept in `feed.conf`, `UI=light|web`).
  - **C. Installation**: 6 missing packages (asked first), 7 enrolment (device key typed on the terminal and
    checked — never in the command line or the shell history), 8 installation in observation mode without a list,
    every port watched, your SSH address never filtered; or update (configuration and device kept). Check commands
    listed at the end. The device is then validated in the subscriber area (machine name and address).
- `linux-router/setup.sh`: same principle (checks, key asked after them, internet interface detected).
- Both clients send their host name in the status report and read the latest published version in the answer:
  `update available` once a day in the log and in `status`; nothing is ever updated automatically.
  `cddos-feed-server --version`, `cddos-feed version`, `cddos-feed-server block | observe | off`.
- Versioning: one number for the repository (`VERSION`), tag per release, `stable` branch, `tools/release.sh`;
  each `setup.sh` downloads the files of its own tag.

## 0.3.x and earlier

First published clients (linux-router: iptables/ipset; linux-server: nftables, observe / block modes).
