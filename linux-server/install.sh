#!/bin/bash
# cddos-feed-server installer — https://github.com/clone-ddos/firewall-clients (MIT)
#   install.sh [--url 'https://feeds.clone-ddos.org/v1/<key>/blocklist.txt'] [--tcp 22,80,443] [--udp none] [--block]
#   install.sh --uninstall
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
URL=""; TCP="22,80,443"; UDP="none"; MODE="observe"; UNINSTALL=0
while [ $# -gt 0 ]; do case "$1" in
    --url) URL="$2"; shift 2;; --tcp) TCP="$2"; shift 2;; --udp) UDP="$2"; shift 2;; --block) MODE=block; shift;;
    --uninstall) UNINSTALL=1; shift;;
    *) echo "usage: $0 [--url <feed URL>] [--tcp 22,80,443] [--udp none|53] [--block] | --uninstall"; exit 2;; esac; done
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }

if [ "$UNINSTALL" = 1 ]; then
    systemctl disable --now cddos-feed-server.timer 2>/dev/null || true
    /usr/local/bin/cddos-feed-server stop 2>/dev/null || true
    rm -f /etc/systemd/system/cddos-feed-server.service /etc/systemd/system/cddos-feed-server.timer /usr/local/bin/cddos-feed-server /usr/local/bin/cddos
    systemctl daemon-reload; rm -rf /var/lib/cddos-feed-server
    echo "uninstalled (configuration kept in /etc/cddos-feed-server — remove it by hand if you want)"; exit 0
fi

# --url is optional: without it the software is installed but not linked to an account (cddos-feed-server link)
[ -z "$URL" ] || echo "$URL" | grep -Eq '^https://feeds\.clone-ddos\.org/v1/[a-f0-9]{40}/blocklist\.txt$' \
    || { echo "--url must be your device URL: https://feeds.clone-ddos.org/v1/<key>/blocklist.txt"; exit 1; }
for c in nft python3 systemctl journalctl; do command -v $c >/dev/null || { echo "missing: $c"; exit 1; }; done
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 6) else 1)' || { echo "python 3.6+ required"; exit 1; }

install -m 755 "$SRC/cddos-feed-server" /usr/local/bin/cddos-feed-server
[ -f "$SRC/cddos" ] && install -m 755 "$SRC/cddos" /usr/local/bin/cddos   # the application (light edition, terminal)
install -d -m 700 /etc/cddos-feed-server
umask 077
if [ ! -f /etc/cddos-feed-server/feed.conf ]; then
    sed -e "s#^FEED_URL=.*#FEED_URL=$URL#" -e "s#^MODE=.*#MODE=$MODE#" -e "s#^PORTS_TCP=.*#PORTS_TCP=$TCP#" -e "s#^PORTS_UDP=.*#PORTS_UDP=$UDP#" \
        "$SRC/feed.conf.example" > /etc/cddos-feed-server/feed.conf
else
    echo "keeping the existing /etc/cddos-feed-server/feed.conf"
fi
install -m 644 "$SRC/cddos-feed-server.service" "$SRC/cddos-feed-server.timer" /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now cddos-feed-server.timer
/usr/local/bin/cddos-feed-server && /usr/local/bin/cddos-feed-server status
echo "mode: $MODE — log: /var/log/cddos-feed-server.log — stop now: cddos-feed-server stop"
