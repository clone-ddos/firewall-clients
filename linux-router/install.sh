#!/bin/bash
# cddos-feed installer — https://github.com/clone-ddos/firewall-clients (MIT)
#   install.sh --url 'https://feeds.clone-ddos.org/v1/<key>/blocklist.txt' [--wan eth0]
#   install.sh --uninstall
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
URL=""; WAN=""; UNINSTALL=0
while [ $# -gt 0 ]; do case "$1" in
    --url) URL="$2"; shift 2;; --wan) WAN="$2"; shift 2;; --uninstall) UNINSTALL=1; shift;;
    *) echo "usage: $0 --url <feed URL> [--wan IFACE] | --uninstall"; exit 2;; esac; done
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }

if [ "$UNINSTALL" = 1 ]; then
    systemctl disable --now cddos-feed-update.timer cddos-feed.service 2>/dev/null || true
    rm -f /etc/systemd/system/cddos-feed.service /etc/systemd/system/cddos-feed-update.service /etc/systemd/system/cddos-feed-update.timer
    systemctl daemon-reload
    rm -f /usr/local/bin/cddos-feed; rm -rf /var/lib/cddos-feed
    echo "uninstalled (configuration kept in /etc/cddos-feed — remove it by hand if you want)"; exit 0
fi

echo "$URL" | grep -Eq '^https://feeds\.clone-ddos\.org/v1/[a-f0-9]{40}/blocklist\.txt$' \
    || { echo "--url must be your device URL: https://feeds.clone-ddos.org/v1/<key>/blocklist.txt"; exit 1; }
for c in ipset iptables curl systemctl journalctl sha1sum awk; do command -v $c >/dev/null || { echo "missing: $c"; exit 1; }; done

install -m 755 "$SRC/cddos-feed" /usr/local/bin/cddos-feed
install -d -m 700 /etc/cddos-feed
umask 077
{ echo "# cddos-feed — $(date -u +%F)"; echo "FEED_URL='$URL'"; [ -n "$WAN" ] && echo "WAN_IF='$WAN'"; } > /etc/cddos-feed/feed.conf
install -m 644 "$SRC/cddos-feed.service" "$SRC/cddos-feed-update.service" "$SRC/cddos-feed-update.timer" /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now cddos-feed.service cddos-feed-update.timer
/usr/local/bin/cddos-feed status
