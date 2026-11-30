# Linux client — `cddos-feed`

Loads a clone-DDOS blocklist into an ipset (iptables) or an nftables set and blocks matching traffic.

**Status: in progress (test on a CentOS 7 / iptables router).**

Planned:
- `install.sh --key <subscriber key>`: checks prerequisites, writes `/etc/cddos-feed/feed.conf` (600),
  installs `/usr/local/bin/cddos-feed`, `cddos-feed.service` and `cddos-feed.timer`.
- Rules live in a dedicated chain (`CDDOS_FEED`), added when the service starts and removed when it stops:
  `systemctl stop cddos-feed` restores the firewall exactly as before.
- `cddos-feed status` · `cddos-feed uninstall`.
