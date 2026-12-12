# Changelog

One version number for the whole repository (file `VERSION`, git tag `vX.Y.Z`). The `stable` branch always points
to the latest published tag: the commands shown in the clone-DDOS subscriber area use it. `main` is work in progress.
Each `setup.sh` downloads the files of its own tag, so the script and the software it installs always match.

## 0.4.10 — 2026-12-12

- `linux-server/setup.sh`: "clone-DDOS is not installed on this machine yet" instead of "not installed yet: full installation".

## 0.4.9 — 2026-12-12

- `linux-server/setup.sh`: first screen titled "clone-DDOS — check and installation", language question below it.

## 0.4.8 — 2026-12-12

- `linux-server/setup.sh`: every run starts with the inventory (what `--dry-run` showed), so the current state is
  always checked first; the edition question (1 light / 2 web / Q) comes after it, in part B. `--dry-run` stays for
  tests (stops after the inventory).

## 0.4.7 — 2026-12-12

- `linux-server/setup.sh`: language chosen first (1 Français / 2 English, default = system language; `--lang`).
  No "inventory only" entry in the menu any more: every run starts with the inventory and asks before installing,
  so it can always be stopped (Q). "Not installed yet" shown as a notice (!), like the other notices.

## 0.4.6 — 2026-12-12

- `linux-server/setup.sh` menu: 1 install / update the **light edition** (interface in the terminal, over SSH),
  2 the **web edition** (terminal + local web page through an SSH tunnel), 3 inventory only, Q quit. The choice is
  kept in `feed.conf` (`UI=light|web`, also `--ui`). The interfaces come with a later version: until then both
  editions install the protection only, and the script says so.

## 0.4.5 — 2026-12-12

- `linux-server/setup.sh`: after the inventory (0-5), straight to **"B. Ready to install cddos-feed"**: what will be done
  (packages, device, install or update) and one question, or Q. No configuration question any more (allowlist = the
  address you are connected from; settings later in the client application). Steps renamed C. Installation (6-8).
- Fix (both setup scripts): `/etc/os-release` overwrote the script's `VERSION` (e.g. "update 0.2.1 → 10 (Coughlan)").

## 0.4.4 — 2026-12-12

- `linux-server/setup.sh`: no more "ports to protect" question — choosing what clone-DDOS protects belongs to the
  client application. New installation: every port (new incoming connections from listed addresses, whatever the
  port, so a service added later is covered). Update: current configuration kept. `--tcp` / `--udp` remain.

## 0.4.3 — 2026-12-12

- `linux-server/setup.sh`, part B rewritten: each choice explained (what protected ports and the allowlist do, what is
  offered and why), answers checked (ports 1-65535, `none`/`aucun` for UDP, addresses or networks, `-` to empty) and
  asked again when wrong, summary table before the actions.

## 0.4.2 — 2026-12-12

- `linux-server/setup.sh`: start menu — 1 install / update, 2 inventory only (dry run), Q quit. After a dry run chosen
  from the menu, the installation can follow right away with the same choices. `--dry-run` still works.

## 0.4.1 — 2026-12-12

- `linux-server/setup.sh`: behind a router, lists the other ways to apply the list to the whole network (Linux router
  client, pfSense / OPNsense, FortiGate; coming: OpenWrt, MikroTik, Palo Alto, Sophos, Check Point).

## 0.4.0 — 2026-12-12

- `linux-server/setup.sh`, one command, no key in it: **A. inventory** (system, network interfaces and addresses,
  public or behind a router, firewall in place, listening ports with program and reachability, your SSH address),
  **B. choices** (ports, allowlist — editable), **C. actions** each asked first (missing packages, enrolment with the
  device key typed on the terminal and checked, installation in observation mode without a list). Colours, `Q` to
  quit at any question, check commands at the end. Re-running it on an installed machine is an **update**
  (configuration and device kept).
- `linux-router/setup.sh`: same principle (checks, key asked after them, internet interface detected).
- Both clients send their host name in the status report (shown to the subscriber to validate a new device) and
  read the latest published version in the answer: `update available` once a day in the log and in `status`.
  Nothing is ever updated automatically.
- `cddos-feed-server --version`, `cddos-feed version`; `cddos-feed-server block | observe | off`.

## 0.3.x and earlier

First published clients (linux-router: iptables/ipset; linux-server: nftables, observe / block modes).
