# cddos-feed-server — Linux servers (nftables)

Protects a **server** with your clone-DDOS blocklist: new **incoming** connections from listed addresses are
filtered, on the ports your server exposes. For a router or gateway (traffic going *to* listed addresses from your
LAN), use [`../linux-router`](../linux-router) instead.

- Own nftables table `inet cddos_feed` (input hook, priority -5): nothing else in your firewall is modified,
  `cddos-feed-server stop` removes it entirely.
- Only new connections are filtered (established ones are left alone); outgoing traffic is never filtered.
- Private ranges, `ALLOW=` addresses and optional existing nftables sets (`ALLOW_NFT_SETS=`) are never filtered.
- The list is refreshed every minute (ETag/304) and replaced atomically; on any error the previous list stays.
- **Starts in observation mode**: it logs what it *would* block (`/var/log/cddos-feed-server.log`), without blocking.
  When you are satisfied, set `MODE=block` in `/etc/cddos-feed-server/feed.conf` (applied within a minute).
- Status reports (list version, entries, blocked attempts in block mode) are visible in your subscription page.

## Requirements

nftables (`nft`), Python 3.6+, systemd with journald. Tested on AlmaLinux / CentOS Stream 10.

## Install (one command)

As root:

```sh
curl -fsSL https://raw.githubusercontent.com/clone-ddos/firewall-clients/stable/linux-server/setup.sh | bash
```

The script works in three parts. **A. Inventory** (reads only): system and required tools, network interfaces and
addresses (public, or behind a router), firewall in place (firewalld, ufw, nftables tables, iptables, fail2ban),
listening ports with their program and whether the internet can reach them, your SSH address. **B. Choices**: ports to
protect and addresses never filtered, shown and editable. **C. Actions**, each asked first: missing packages, enrolment
(the **device key** from subscriber area › Devices is asked on the terminal and checked — it is not kept in the shell
history), installation in observation mode without a list. Then validate the device (machine name and address) in the
subscriber area: the list is loaded at the next fetch. `--dry-run` stops after the inventory and choices.

`setup.sh` checks the system and asks before installing missing packages (nftables, Python 3), detects the ports
your server exposes (you can correct them), allowlists the address you are connected from, then installs the client
in observation mode. Options: `--dry-run` (change nothing), `--yes` (no questions), `--tcp` / `--udp` (force ports).
Then: `cddos-feed-server block` (or `observe`, `off`).

## Manual install

```sh
git clone https://github.com/clone-ddos/firewall-clients.git
cd firewall-clients/linux-server
./install.sh --url 'https://feeds.clone-ddos.org/v1/<key>/blocklist.txt' --tcp 22,80,443 [--udp 53] [--block]
```

`--tcp` / `--udp`: the ports to protect (comma-separated, ranges allowed; empty = all, `--udp none` = UDP not filtered).

## Use

```sh
cddos-feed-server status      # mode, entries, counters
tail -f /var/log/cddos-feed-server.log
cddos-feed-server stop        # remove the table now (the timer re-creates it unless MODE=off)
./install.sh --uninstall
```

Configuration: see [`feed.conf.example`](feed.conf.example).
