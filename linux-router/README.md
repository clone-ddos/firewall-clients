# Linux client — `cddos-feed`

Loads your clone-DDOS blocklist into an **ipset** and rejects traffic **leaving through the WAN interface** towards
the listed IPs: LAN devices (`FORWARD`) and the machine itself (`OUTPUT`). Behind NAT/CGNAT nothing comes in from
the Internet anyway: the useful case is a local device contacting an attacking IP.

Exchanges with clone-DDOS: [`../docs/PROTOCOL.md`](../docs/PROTOCOL.md).

## Requirements
bash, ipset, iptables, curl, systemd/journalctl, sha1sum, awk — tested on CentOS 7 (curl 7.29, ipset 7.1).

## Install (one command)

As root on the router:

```sh
curl -fsSL https://raw.githubusercontent.com/clone-ddos/firewall-clients/stable/linux-router/setup.sh | bash
```

The script runs every check first. Only when they are all green does it ask for the **device key** (subscriber area ›
Devices › add): pasted on the terminal, it is not kept in the shell history. The device then starts without a list;
its first report (machine name and address) appears in the subscriber area, where you check it is your machine and
validate it — the list is loaded at the next fetch.

`setup.sh` checks the system and asks before installing missing packages (ipset, iptables, curl), detects the
interface towards the internet (you can correct it), asks for confirmation, then installs the client.
Options: `--dry-run`, `--yes`, `--wan IFACE`.

## Manual install
1. On https://clone-ddos.org/account/feeds create a URL for this device.
2. On the firewall, as root:
   ```
   git clone https://github.com/clone-ddos/firewall-clients.git && cd firewall-clients/linux-router
   ./install.sh --url 'https://feeds.clone-ddos.org/v1/<key>/blocklist.txt'     # --wan eth0 if needed
   ```
   The installer writes `/etc/cddos-feed/feed.conf` (600), installs `/usr/local/bin/cddos-feed` and three systemd
   units, starts them, and prints the status.

## How it works
| Unit | Role |
|---|---|
| `cddos-feed.service` | `start`: creates set `cddos_feed` (hash:net, 262 144 max), chain `CDDOS_FEED`, jumps from `FORWARD` and `OUTPUT` (`-o <WAN>`, position 1), first download · `stop`: removes all of it |
| `cddos-feed-update.timer` | every minute: `cddos-feed update` |

`update`: download with `If-None-Match` → `304` nothing to do · `200` keep valid public IPv4/CIDR lines, load them into
`cddos_feed_new`, **`ipset swap`** (no gap), keep the ETag · any error: the previous list stays loaded · then send the
status report.

Chain `CDDOS_FEED`:
```
-m set --match-set cddos_feed dst -m limit 30/min -j LOG --log-prefix "CDDOS_FEED_BLOCK "
-p tcp -m set --match-set cddos_feed dst -j REJECT --reject-with tcp-reset
-m set --match-set cddos_feed dst -j REJECT --reject-with icmp-host-prohibited
```
`REJECT` (not `DROP`): the local device fails immediately instead of waiting. The report counts blocked attempts
from the `CDDOS_FEED_BLOCK` kernel log lines (rate-limited) and the total from the chain counters.

Rules are **never written to `/etc/sysconfig/iptables`**: if the service is stopped or not started, the firewall is
exactly as before.

## Commands
```
cddos-feed status                      # entries, load time, rejected packets, last report
systemctl stop cddos-feed              # removes the rules and the set immediately
systemctl start cddos-feed             # puts them back and downloads
journalctl -t cddos-feed               # client log
./install.sh --uninstall               # removes everything (keeps /etc/cddos-feed)
```
