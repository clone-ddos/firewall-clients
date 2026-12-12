#!/bin/bash
# =============================================================================
#  cddos-feed — one-command setup for a Linux router / gateway (LAN behind it)
#  https://github.com/clone-ddos/firewall-clients · MIT
#
#  As root, paste the command shown in your clone-DDOS subscriber area:
#    curl -fsSL https://raw.githubusercontent.com/clone-ddos/firewall-clients/stable/linux-router/setup.sh | bash
#
#  The script:
#    1. checks the system (systemd, ipset, iptables, curl) and asks before installing what is missing;
#    2. finds the interface towards the internet (default route) — you can correct it;
#    3. asks for confirmation, then downloads and installs the client.
#  Traffic from the LAN (and from the router itself) TO listed addresses is then blocked.
#  Stop: systemctl stop cddos-feed · uninstall: see README.
#
#  Options:  --dry-run  show what would be done, change nothing  ·  --yes  no questions  ·  --wan IFACE
# =============================================================================
{   # whole script in one block: a truncated download (curl | bash) is never run half-way
set -uo pipefail
VERSION="0.4.10"   # same number for the whole repository (file VERSION, tag v0.4.10)
# Files are taken from the tag of THIS version (never from a moving branch): script and software always match.
# --ref main : take them from the work-in-progress branch instead (tests).
REF="v$VERSION"
RAW="https://raw.githubusercontent.com/clone-ddos/firewall-clients/$REF/linux-router"
URL=""; KEY=""; REF_ARG=""; DRY=0; YES=0; WAN=""
while [ $# -gt 0 ]; do case "$1" in
    --dry-run) DRY=1; shift;;
    --ref) REF_ARG="$2"; shift 2;;
    --version) echo "0.4.0"; exit 0;;
    --yes|-y) YES=1; shift;;
    --wan) WAN="$2"; shift 2;;
    --key) KEY="$2"; shift 2;;
    https://*|[0-9a-f]*) KEY="$1"; shift;;   # older commands: key or URL as argument
    *) echo "usage: setup.sh [--dry-run] [--yes] [--key <device key>] [--wan IFACE]"; exit 2;; esac; done
[ -n "$REF_ARG" ] && { REF="$REF_ARG"; RAW="${RAW%/*}"; RAW="${RAW%/*}/$REF/linux-router"; }

case "${LANG:-}${LC_ALL:-}" in fr*|*fr_*) FR=1;; *) FR=0;; esac
say()  { if [ "$FR" = 1 ]; then echo "$1"; else echo "$2"; fi; }
ok()   { say "  ✓ $1" "  ✓ $2"; }
die()  { say "  ✗ $1" "  ✗ $2"; exit 1; }
TTY=0; [ "$YES" = 0 ] && [ -r /dev/tty ] && { : </dev/tty; } 2>/dev/null && TTY=1
ask() {
    [ "$TTY" = 1 ] || return 0
    local r; if [ "$FR" = 1 ]; then printf '  ? %s [O/n] ' "$1"; else printf '  ? %s [Y/n] ' "$2"; fi
    read -r r </dev/tty || r=""
    case "$r" in n|N|non|no|No|Non) return 1;; *) return 0;; esac
}
edit() {
    [ "$TTY" = 1 ] || { echo "$3"; return; }
    local r; if [ "$FR" = 1 ]; then printf '  ? %s [%s] (Entrée pour garder) ' "$1" "$3" >/dev/tty; else printf '  ? %s [%s] (Enter to keep) ' "$2" "$3" >/dev/tty; fi
    read -r r </dev/tty || r=""
    echo "${r:-$3}" | tr -d ' '
}

say "clone-DDOS — installation de la protection du routeur v$VERSION$([ "$REF" = "v$VERSION" ] || echo " ($REF)")" "clone-DDOS — router protection setup v$VERSION$([ "$REF" = "v$VERSION" ] || echo " ($REF)")"
[ "$DRY" = 1 ] && say "(simulation : rien ne sera modifié)" "(dry run: nothing will be changed)"
[ "$(id -u)" = 0 ] || die "lancez la commande en root (sudo -i, puis recommencez)" "run the command as root (sudo -i, then try again)"

# ── enrolment: only once every check is green ────────────────────────────────
# The device key is asked here, on the terminal (not in the command line: not kept in the shell history, not visible
# to other users in the process list). It is checked against feeds.clone-ddos.org before anything is installed.
# The device then starts WITHOUT a list: its first report (machine name + address) shows in the subscriber area,
# where the subscriber validates it ("is this really my machine?") and activates the list.
enrol() {
    say "$1. Inscription de l'équipement" "$1. Device enrolment"
    ok "toutes les vérifications sont au vert" "every check is green"
    if [ "$DRY" = 1 ]; then say "  simulation terminée : relancez sans --dry-run pour installer" "  dry run done: run again without --dry-run to install"; exit 0; fi
    ask "Passer à l'inscription et à l'installation ?" "Go on with enrolment and installation?" \
        || { say "  annulé : rien n'a été installé" "  cancelled: nothing was installed"; exit 0; }
    local k="$KEY" try
    for try in 1 2 3; do
        if [ -z "$k" ]; then
            [ "$TTY" = 1 ] || die "pas de terminal : donnez la clé de l'équipement en argument" "no terminal: give the device key as an argument"
            if [ "$FR" = 1 ]; then printf '  ? Collez la clé de l'"'"'équipement (espace abonné › Équipements) : ' >/dev/tty
            else printf '  ? Paste the device key (subscriber area › Devices): ' >/dev/tty; fi
            read -r k </dev/tty || k=""
        fi
        k="$(echo "$k" | grep -oE '[a-f0-9]{40}' | head -1)"
        if [ -n "$k" ]; then
            code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 "https://feeds.clone-ddos.org/v1/$k/blocklist.txt")"
            case "$code" in
                200|304) URL="https://feeds.clone-ddos.org/v1/$k/blocklist.txt"; ok "clé reconnue" "key accepted"; return 0;;
                404) say "  ✗ clé inconnue ou révoquée" "  ✗ unknown or revoked key";;
                *) die "feeds.clone-ddos.org injoignable (HTTP $code) : vérifiez l'accès HTTPS sortant" "feeds.clone-ddos.org unreachable (HTTP $code): check outgoing HTTPS";;
            esac
        else say "  ✗ ce n'est pas une clé d'équipement (40 caractères 0-9 a-f)" "  ✗ not a device key (40 characters 0-9 a-f)"; fi
        k=""; [ "$TTY" = 1 ] || exit 1
    done
    die "trop d'essais" "too many attempts"
}

# ── 1. system ────────────────────────────────────────────────────────────────
say "1. Système" "1. System"
PRETTY_NAME="$( . /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-}")"   # in a subshell: os-release defines VERSION too
ok "${PRETTY_NAME:-Linux inconnu}" "${PRETTY_NAME:-unknown Linux}"
command -v systemctl >/dev/null && command -v journalctl >/dev/null || die "systemd est nécessaire" "systemd is required"
PM=""; for p in dnf yum apt-get zypper; do command -v $p >/dev/null && { PM=$p; break; }; done
need=()
command -v ipset >/dev/null || need+=(ipset)
command -v iptables >/dev/null || need+=(iptables)
command -v curl >/dev/null || need+=(curl)
command -v ip >/dev/null || need+=(iproute2)
if [ ${#need[@]} -gt 0 ]; then
    [ -n "$PM" ] || die "à installer : ${need[*]} (gestionnaire de paquets introuvable)" "to install: ${need[*]} (no package manager found)"
    pk=(); for n in "${need[@]}"; do case "$n:$PM" in iproute2:dnf|iproute2:yum|iproute2:zypper) pk+=(iproute);; *) pk+=("$n");; esac; done
    say "  manquant : ${pk[*]}" "  missing: ${pk[*]}"
    ask "Installer ${pk[*]} avec $PM ?" "Install ${pk[*]} with $PM?" \
        || die "installez-les vous-même ($PM install ${pk[*]}), puis relancez la commande" "install them yourself ($PM install ${pk[*]}), then run the command again"
    if [ "$DRY" = 0 ]; then
        [ "$PM" = apt-get ] && apt-get update -qq
        $PM install -y -q "${pk[@]}" >/dev/null 2>&1 || die "échec de l'installation de ${pk[*]}" "could not install ${pk[*]}"
    fi
fi
ok "ipset, iptables, curl, systemd" "ipset, iptables, curl, systemd"
[ "$(cat /proc/sys/net/ipv4/ip_forward 2>/dev/null)" = 1 ] && ok "routage actif (machine passerelle)" "forwarding enabled (gateway machine)" \
    || say "  ! le routage IP n'est pas actif : cette machine ne semble pas être une passerelle (pour un serveur, utilisez « Serveur Linux / VPS »)" \
           "  ! IP forwarding is off: this machine does not look like a gateway (for a server, use “Linux server / VPS”)"

# ── 2. internet interface ────────────────────────────────────────────────────
say "2. Interface vers Internet" "2. Interface towards the internet"
[ -n "$WAN" ] || WAN="$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
[ -n "$WAN" ] || die "aucune route par défaut : précisez l'interface avec --wan" "no default route: give the interface with --wan"
ok "$WAN ($(ip -4 -o addr show dev "$WAN" 2>/dev/null | awk '{print $4}' | head -1))" "$WAN ($(ip -4 -o addr show dev "$WAN" 2>/dev/null | awk '{print $4}' | head -1))"
WAN="$(edit "interface Internet" "internet interface" "$WAN")"
ip link show "$WAN" >/dev/null 2>&1 || die "interface introuvable : $WAN" "interface not found: $WAN"

# ── 3. enrolment, 4. install ───────────────────────────────────────────────────────────────
enrol 3
say "4. Installation" "4. Install"
say "  rien n'est bloqué tant que vous n'avez pas validé l'équipement dans votre espace abonné" "  nothing is blocked until you validate the device in your subscriber area"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
for f in cddos-feed cddos-feed.service cddos-feed-update.service cddos-feed-update.timer install.sh; do
    curl -fsSL "$RAW/$f" -o "$TMP/$f" || die "téléchargement impossible : $RAW/$f" "download failed: $RAW/$f"
done
chmod 755 "$TMP/install.sh" "$TMP/cddos-feed"
bash "$TMP/install.sh" --url "$URL" --wan "$WAN" >"$TMP/install.log" 2>&1 || { cat "$TMP/install.log"; die "l'installation a échoué" "installation failed"; }
ok "installé" "installed"
/usr/local/bin/cddos-feed status 2>/dev/null | sed 's/^/    /'
echo
say "Ensuite :" "Next:"
say "  • d'ici une minute, cet équipement apparaît dans votre espace abonné ; il démarre sans liste" "  • within a minute this device shows in your subscriber area; it starts without a list"
say "  • vérifiez que c'est bien cette machine (nom, adresse), puis cliquez sur « valider » : le blocage commence au relevé suivant" "  • check it is this machine (name, address), then click “validate”: blocking starts at the next fetch"
say "  • état : cddos-feed status  ·  journal : journalctl -t cddos-feed" "  • status: cddos-feed status  ·  log: journalctl -t cddos-feed"
say "  • tout arrêter : systemctl stop cddos-feed" "  • stop everything: systemctl stop cddos-feed"
exit 0
}
