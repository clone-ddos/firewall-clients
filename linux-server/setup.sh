#!/bin/bash
# =============================================================================
#  cddos-feed-server — one-command setup for Linux servers / VPS
#  https://github.com/clone-ddos/firewall-clients · MIT
#
#  As root:
#    curl -fsSL https://raw.githubusercontent.com/clone-ddos/firewall-clients/stable/linux-server/setup.sh | bash
#
#  A. Inventory (reads only, changes nothing)
#     1. system          distribution, kernel, systemd, package manager, required tools
#     2. network         interfaces and addresses, default route, public address or behind a router (NAT)
#     3. firewall        firewalld, ufw, nftables tables, iptables, fail2ban, clone-DDOS already installed?
#     4. listening ports program, listening address, reachable from the internet or local network only
#     5. your connection the address you are connected from (SSH): it will never be filtered
#  B. Choices          ports to protect, addresses never filtered — shown, and editable
#  C. Actions          (each one asked first)
#     6. missing packages installed (nftables, Python 3…)
#     7. enrolment       the device key is asked (subscriber area › Devices), checked with clone-DDOS
#     8. installation    the client is installed in OBSERVATION mode, without a list (nothing is blocked)
#  Then validate the device in your subscriber area: its list is loaded at the next fetch.
#  After a day or two:  cddos-feed-server block   (back: cddos-feed-server observe / off)
#
#  Options:  --lang fr|en · --ui light|web · --yes (no questions) · --key <device key> · --dry-run (tests: inventory only)
#            --tcp 22,443 / --udp 53|none (force the ports instead of detecting them)
# =============================================================================
{   # whole script in one block: a truncated download (curl | bash) is never run half-way
set -uo pipefail
VERSION="0.4.6"   # same number for the whole repository (file VERSION, tag v0.4.6)
# Files are taken from the tag of THIS version (never from a moving branch): script and software always match.
# --ref main : take them from the work-in-progress branch instead (tests).
REF="v$VERSION"
RAW="https://raw.githubusercontent.com/clone-ddos/firewall-clients/$REF/linux-server"
URL=""; KEY=""; REF_ARG=""; UI=""; LNG=""; DRY=0; YES=0; TCP=""; UDP=""; FORCE_TCP=0; FORCE_UDP=0
while [ $# -gt 0 ]; do case "$1" in
    --dry-run) DRY=1; shift;;
    --lang) LNG="$2"; shift 2;;   # fr | en
    --ui) UI="$2"; shift 2;;   # light (terminal) | web (terminal + local web page)
    --ref) REF_ARG="$2"; shift 2;;
    --version) echo "0.4.0"; exit 0;;
    --yes|-y) YES=1; shift;;
    --tcp) TCP="$2"; FORCE_TCP=1; shift 2;;
    --udp) UDP="$2"; FORCE_UDP=1; shift 2;;
    --key) KEY="$2"; shift 2;;
    https://*|[0-9a-f]*) KEY="$1"; shift;;   # older commands: key or URL as argument
    *) echo "usage: setup.sh [--lang fr|en] [--yes] [--ui light|web] [--key <device key>] [--tcp 22,443] [--udp 53|none]"; exit 2;; esac; done
[ -n "$REF_ARG" ] && { REF="$REF_ARG"; RAW="${RAW%/*}"; RAW="${RAW%/*}/$REF/linux-server"; }

# ── output helpers ───────────────────────────────────────────────────────────
case "${LNG:-${LANG:-}${LC_ALL:-}}" in fr*|*fr_*) FR=1;; *) FR=0;; esac   # default: --lang, else the system language
T()    { if [ "$FR" = 1 ]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }   # pick the text of the user's language
say()  { T "$1" "$2"; echo; }
# colours (only on a terminal): green = ok, yellow = warning, red = error / missing, grey = not present
if [ -t 1 ]; then G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; D=$'\033[90m'; B=$'\033[1m'; C=$'\033[1;36m'; N=$'\033[0m'; else G=; Y=; R=; D=; B=; C=; N=; fi
ok()   { say "  ${G}✓${N} $1" "  ${G}✓${N} $2"; }
warn() { say "  ${Y}! $1${N}" "  ${Y}! $2${N}"; }
die()  { say "  ${R}✗ $1${N}" "  ${R}✗ $2${N}"; exit 1; }
title(){ echo; printf '%s%s%s\n' "$B" "$(T "$1" "$2")" "$N"; }
part() { echo; printf '%s══ %s ══%s\n' "$C" "$(T "$1" "$2")" "$N"; }
# tbl: TAB-separated lines on stdin, the first one is the header; prints an aligned table. Widths are counted in
# characters whatever the locale (UTF-8 continuation bytes removed); empty cells are kept (\x1f is not a blank for read).
wid() { printf '%s' "$1" | sed $'s/\033\\[[0-9;]*m//g' | LC_ALL=C tr -d '\200-\277' | wc -c; }   # colour codes take no room
tbl() {
    local -a rows w c; local l i n=0 x
    mapfile -t rows
    [ ${#rows[@]} -gt 1 ] || { say "    (rien)" "    (none)"; return; }
    for l in "${rows[@]}"; do IFS=$'\x1f' read -ra c <<<"${l//$'\t'/$'\x1f'}"; for i in "${!c[@]}"; do x=$(wid "${c[i]}"); [ "$x" -gt "${w[i]:-0}" ] && w[i]=$x; done; done
    for l in "${rows[@]}"; do
        IFS=$'\x1f' read -ra c <<<"${l//$'\t'/$'\x1f'}"; printf '    '
        for i in "${!w[@]}"; do x=$(wid "${c[i]:-}"); printf '%s%*s  ' "${c[i]:-}" $(( w[i] - x )) ''; done; echo
        if [ $n = 0 ]; then printf '    '; for i in "${!w[@]}"; do x="$(printf '%*s' "${w[i]}" '')"; printf '%s  ' "${x// /─}"; done; echo; fi
        n=1
    done
}
# Questions: read on the terminal (/dev/tty), even when the script comes through "curl | bash". No terminal or --yes:
# default answer. ask "question FR" "question EN" -> 0 = yes
TTY=0; [ "$YES" = 0 ] && [ -r /dev/tty ] && { : </dev/tty; } 2>/dev/null && TTY=1
# Q at any question: quit, nothing changed by the script after that point
quit() { say "  ${Y}abandon : arrêté à votre demande$N" "  ${Y}quit: stopped at your request$N"; exit 0; }
isq()  { case "$1" in q|Q|quit|quitter) return 0;; *) return 1;; esac; }
ask() {
    [ "$TTY" = 1 ] || return 0
    local r; if [ "$FR" = 1 ]; then printf '  ? %s [O/n, Q pour quitter] ' "$1"; else printf '  ? %s [Y/n, Q to quit] ' "$2"; fi
    read -r r </dev/tty || r=""
    isq "$r" && quit
    case "$r" in n|N|non|no|No|Non) return 1;; *) return 0;; esac
}
edit() {  # edit "label FR" "label EN" value -> new value (Enter = keep) ; status 3 = Q (the caller quits: we are in $( ))
    [ "$TTY" = 1 ] || { echo "$3"; return; }
    local r; if [ "$FR" = 1 ]; then printf '  ? %s [%s] (Entrée pour garder, Q pour quitter) ' "$1" "$3" >/dev/tty; else printf '  ? %s [%s] (Enter to keep, Q to quit) ' "$2" "$3" >/dev/tty; fi
    read -r r </dev/tty || r=""
    isq "$r" && return 3
    echo "${r:-$3}" | tr -d ' '
}
PRIV='^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.|169\.254\.|127\.|f[cd]|fe80|::1$)'
scope() { if echo "$1" | grep -qE "$PRIV"; then T "privée" "private"; else printf '%s' "$G$(T "publique" "public")$N"; fi; }

[ -t 1 ] && printf '\033[H\033[2J\033[3J'   # clear the screen (and scrollback) on a terminal only
# language, first question of the script (on a terminal, unless --lang / --yes)
if [ "$TTY" = 1 ] && [ -z "$LNG" ]; then
    d=$([ "$FR" = 1 ] && echo 1 || echo 2)
    printf '%sclone-DDOS%s — Langue / Language :  %s1%s Français   %s2%s English   %sQ%s quitter / quit\n' "$B" "$N" "$B" "$N" "$B" "$N" "$B" "$N"
    while :; do
        printf '  ? [%s] ' "$d"; read -r c </dev/tty || c=""
        isq "$c" && { echo "  quit"; exit 0; }
        case "${c:-$d}" in 1|fr|FR) FR=1; break;; 2|en|EN) FR=0; break;; esac
    done
    printf '\033[H\033[2J\033[3J'
fi
printf '%sclone-DDOS — %s%s\n' "$B" "$(T "installation de la protection du serveur" "server protection setup") v$VERSION$([ "$REF" = "v$VERSION" ] || echo " ($REF)")" "$N"
[ "$(id -u)" = 0 ] || die "lancez la commande en root (sudo -i, puis recommencez)" "run the command as root (sudo -i, then try again)"

# ── menu (on a terminal, without --dry-run / --yes) ──────────────────────────
# Two editions of the client application (12/12/2026): LIGHT = protection + interface in the terminal (curses, over
# SSH); WEB = the same + a local web page (127.0.0.1, reached through an SSH tunnel). The choice is kept in feed.conf
# (UI=light|web). The interfaces themselves come with a later version: until then both install the protection only.
UI_READY=0
[ -n "$UI" ] || UI="$(sed -n 's/^UI=//p' /etc/cddos-feed-server/feed.conf 2>/dev/null | tail -1)"
case "$UI" in light|web) ;; *) UI=light;; esac
MENU=0
if [ "$DRY" = 0 ] && [ "$TTY" = 1 ]; then
    MENU=1
    if [ -f /etc/cddos-feed-server/feed.conf ]; then m1="$(T "Mettre à jour" "Update")"; else m1="$(T "Installer" "Install")"; fi
    soon=""; [ "$UI_READY" = 1 ] || soon=" $D$(T "(interface à venir)" "(interface coming)")$N"
    echo
    say "Que voulez-vous faire ?" "What do you want to do?"
    say "  ${B}1${N}  $m1 cddos-feed — version légère : interface dans le terminal (SSH)$soon" \
        "  ${B}1${N}  $m1 cddos-feed — light edition: interface in the terminal (SSH)$soon"
    say "  ${B}2${N}  $m1 cddos-feed — version web : terminal + page web locale (tunnel SSH)$soon" \
        "  ${B}2${N}  $m1 cddos-feed — web edition: terminal + local web page (SSH tunnel)$soon"
    say "  ${B}Q${N}  Quitter" "  ${B}Q${N}  Quit"
    d=1; [ "$UI" = web ] && d=2
    while :; do
        printf '  ? %s ' "$(T "Votre choix [$d] :" "Your choice [$d]:")"
        read -r c </dev/tty || c=""
        isq "$c" && quit
        case "${c:-$d}" in 1) UI=light; break;; 2) UI=web; break;; esac
    done
fi
[ "$DRY" = 1 ] && say "(simulation : état des lieux seulement, rien ne sera modifié)" "(dry run: inventory only, nothing will be changed)"

# =============================================================================
part "A. État des lieux (lecture seule, rien n'est modifié)" "A. Inventory (read only, nothing is changed)"
# =============================================================================

# ── 1. system ────────────────────────────────────────────────────────────────
title "0. clone-DDOS sur cette machine" "0. clone-DDOS on this machine"
# Already installed? Then running the script again is an UPDATE: software replaced, configuration and device kept
# (each value shown in B can still be changed).
CONF=/etc/cddos-feed-server/feed.conf; INST=0; IVER=""; IKEY=""
cget() { sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tail -1; }
if [ -f "$CONF" ] || [ -x /usr/local/bin/cddos-feed-server ]; then
    INST=1
    IVER="$(sed -n "s/^VERSION = '\([0-9.]*\)'.*/\1/p" /usr/local/bin/cddos-feed-server 2>/dev/null)"
    IKEY="$(cget FEED_URL | grep -oE '[a-f0-9]{40}')"
    if [ -z "$IVER" ]; then vst="$R$(T "absent" "missing")$N"
    elif [ "$IVER" = "$VERSION" ]; then vst="$G$(T "à jour" "up to date")$N"
    else vst="$Y$(T "mise à jour : $IVER → $VERSION" "update: $IVER → $VERSION")$N"; fi
    {
        printf '%s\t%s\t%s\n' "$(T "Élément" "Item")" "$(T "État" "Status")" "$(T "Détail" "Detail")"
        printf '%s\t%s\t%s\n' "$(T "Logiciel" "Software")" "$vst" "cddos-feed-server ${IVER:-?}"
        printf '%s\t%s\t%s\n' "Service" "$(systemctl is-active -q cddos-feed-server.timer 2>/dev/null && echo "$G$(T "actif" "active")$N" || echo "$R$(T "arrêté" "stopped")$N")" "cddos-feed-server.timer"
        printf '%s\t%s\t%s\n' "Mode" "$(cget MODE)" "$(T "observe = note sans bloquer · block = bloque · off = arrêté" "observe = logs without blocking · block = blocks · off = stopped")"
        printf '%s\t%s\t%s\n' "$(T "Équipement" "Device")" "${IKEY:+…${IKEY: -6}}" "$(T "clé de l'équipement (fin)" "device key (end)")"
        printf '%s\t%s\t%s\n' "$(T "Ports protégés" "Protected ports")" "" "TCP $(cget PORTS_TCP) · UDP $(cget PORTS_UDP)"
        al="$(cget ALLOW)"; printf '%s\t%s\t%s\n' "$(T "Liste blanche" "Allowlist")" "$(echo "$al" | tr ',' '\n' | grep -c .) $(T "adresse(s)" "address(es)")" "$al"
    } | tbl
    warn "déjà installé : relancer le script fait une MISE À JOUR (logiciel remplacé, configuration et équipement conservés)" \
         "already installed: running the script again is an UPDATE (software replaced, configuration and device kept)"
else
    warn "pas encore installé : installation complète" "not installed yet: full installation"
fi

title "1. Système" "1. System"
PRETTY_NAME="$( . /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-}")"   # in a subshell: os-release defines VERSION too
PM=""; for p in dnf yum apt-get zypper; do command -v $p >/dev/null && { PM=$p; break; }; done
need=()
v_py="$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])' 2>/dev/null)"
py_ok=0; python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 6) else 1)' 2>/dev/null && py_ok=1
command -v nft >/dev/null || need+=(nftables)
[ "$py_ok" = 1 ] || need+=(python3)
command -v ss >/dev/null || need+=(iproute2)
command -v curl >/dev/null || need+=(curl)
yes_="$G$(T "✓ présent" "✓ present")$N"; no_="$R$(T "✗ manquant" "✗ missing")$N"
{
    printf '%s\t%s\t%s\n' "$(T "Élément" "Item")" "$(T "État" "Status")" "$(T "Détail" "Detail")"
    printf '%s\t%s\t%s\n' "Distribution" "$G✓$N" "${PRETTY_NAME:-?}"
    printf '%s\t%s\t%s\n' "$(T "Noyau" "Kernel")" "$G✓$N" "$(uname -r)"
    printf '%s\t%s\t%s\n' "systemd" "$(command -v systemctl >/dev/null && echo "$yes_" || echo "$no_")" "$(systemctl --version 2>/dev/null | head -1)"
    printf '%s\t%s\t%s\n' "$(T "Gestionnaire de paquets" "Package manager")" "$([ -n "$PM" ] && echo "$yes_" || echo "$no_")" "${PM:-—}"
    printf '%s\t%s\t%s\n' "nftables" "$(command -v nft >/dev/null && echo "$yes_" || echo "$no_")" "$(nft --version 2>/dev/null)"
    printf '%s\t%s\t%s\n' "Python 3.6+" "$([ "$py_ok" = 1 ] && echo "$yes_" || echo "$no_")" "${v_py:-—}"
    printf '%s\t%s\t%s\n' "iproute (ss)" "$(command -v ss >/dev/null && echo "$yes_" || echo "$no_")" ""
    printf '%s\t%s\t%s\n' "curl" "$(command -v curl >/dev/null && echo "$yes_" || echo "$no_")" ""
} | tbl
command -v systemctl >/dev/null && command -v journalctl >/dev/null || die "systemd est nécessaire" "systemd is required"

# ── 2. network ───────────────────────────────────────────────────────────────
title "2. Réseau" "2. Network"
PUBIP=""
{
    printf '%s\t%s\t%s\t%s\n' "Interface" "$(T "État" "State")" "$(T "Adresses" "Addresses")" "$(T "Portée" "Scope")"
    for i in $(ip -o link show 2>/dev/null | awk -F': ' '{sub(/@.*/,"",$2); print $2}'); do
        case "$i" in lo|veth*) continue;; esac
        st="$(ip -o link show dev "$i" 2>/dev/null | grep -q 'state UP\|LOWER_UP' && echo "${G}UP$N" || echo "${R}DOWN$N")"
        addrs="$(ip -o addr show dev "$i" scope global 2>/dev/null | awk '{sub(/\/.*/,"",$4); print $4}')"
        if [ -z "$addrs" ]; then printf '%s\t%s\t%s\t%s\n' "$i" "$st" "—" ""; continue; fi
        first=1
        for a in $addrs; do
            sc="$(scope "$a")"; echo "$a" | grep -qE "$PRIV" || PUBIP="${PUBIP:-$a}"
            if [ $first = 1 ]; then printf '%s\t%s\t%s\t%s\n' "$i" "$st" "$a" "$sc"; first=0; else printf '\t\t%s\t%s\n' "$a" "$sc"; fi
        done
    done
} | tbl
# the subshell of the table cannot export PUBIP: compute it again
PUBIP="$(ip -o addr show scope global 2>/dev/null | awk '{sub(/\/.*/,"",$4); print $4}' | grep -vE "$PRIV" | head -1)"
GW="$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++){if($i=="via")v=$(i+1); if($i=="dev")d=$(i+1)}} END{if(d!="") print v" ("d")"}')"
ok "$(T "route par défaut" "default route") : ${GW:-—}" "default route: ${GW:-—}"
if [ -n "$PUBIP" ]; then
    ok "adresse publique : $PUBIP — la machine est directement sur Internet" "public address: $PUBIP — the machine is directly on the internet"
else
    warn "aucune adresse publique : la machine est derrière un routeur (NAT). Seuls les ports que le routeur redirige" \
         "no public address: the machine sits behind a router (NAT). Only the ports the router forwards to it"
    say "    vers elle reçoivent du trafic d'Internet." "    receive internet traffic."
    say "    Pour protéger tout le réseau, la liste peut aussi être appliquée sur le routeur ou le pare-feu :" \
        "    To protect the whole network, the list can also be applied on the router or firewall:"
    say "      • routeur / passerelle Linux : logiciel clone-DDOS (type « Routeur / pare-feu Linux »)" \
        "      • Linux router / gateway: clone-DDOS software (“Linux router / firewall” type)"
    say "      • pfSense / OPNsense : alias « URL Table », sans rien installer" \
        "      • pfSense / OPNsense: “URL Table” alias, nothing to install"
    say "      • FortiGate : « External Threat Feed », sans rien installer" \
        "      • FortiGate: “External Threat Feed”, nothing to install"
    say "      • à venir : OpenWrt, MikroTik, Palo Alto, Sophos, Check Point" \
        "      • coming: OpenWrt, MikroTik, Palo Alto, Sophos, Check Point"
    say "      liste à jour : https://github.com/clone-ddos/firewall-clients#supported-firewalls" \
        "      up-to-date list: https://github.com/clone-ddos/firewall-clients#supported-firewalls"
fi

# ── 3. firewall ──────────────────────────────────────────────────────────────
title "3. Pare-feu en place" "3. Firewall in place"
act_="$G$(T "actif" "active")$N"; ina_="$Y$(T "inactif" "inactive")$N"; abs_="$D$(T "absent" "not installed")$N"
{
    printf '%s\t%s\t%s\n' "$(T "Composant" "Component")" "$(T "État" "Status")" "$(T "Détail" "Detail")"
    if command -v firewall-cmd >/dev/null; then
        if systemctl is-active -q firewalld 2>/dev/null; then
            z="$(firewall-cmd --get-default-zone 2>/dev/null)"
            np="$(firewall-cmd --list-ports 2>/dev/null | wc -w)"
            printf '%s\t%s\t%s\n' "firewalld" "$act_" "zone $z : $(firewall-cmd --list-services 2>/dev/null | tr ' ' ',')$([ "$np" -gt 0 ] && echo " + $np ports")"
        else printf '%s\t%s\t%s\n' "firewalld" "$ina_" ""; fi
    else printf '%s\t%s\t%s\n' "firewalld" "$abs_" ""; fi
    if command -v ufw >/dev/null; then
        if ufw status 2>/dev/null | grep -q 'Status: active'; then printf '%s\t%s\t%s\n' "ufw" "$act_" "$(ufw status 2>/dev/null | grep -cE 'ALLOW|DENY|REJECT|LIMIT') $(T "règles" "rules")"
        else printf '%s\t%s\t%s\n' "ufw" "$ina_" ""; fi
    else printf '%s\t%s\t%s\n' "ufw" "$abs_" ""; fi
    if command -v nft >/dev/null; then
        tl="$(nft list tables 2>/dev/null | awk '{print $2" "$3}')"
        if [ -z "$tl" ]; then printf '%s\t%s\t%s\n' "nftables" "$(T "vide" "empty")" ""
        else
            first=1
            while read -r fam name; do
                n="$(nft -a list table "$fam" "$name" 2>/dev/null | grep '# handle' | grep -cvE '^\s*(table|chain|set|map|flowtable)\b')"
                [ $first = 1 ] && c1="nftables" || c1=""; first=0
                printf '%s\t%s\t%s\n' "$c1" "$fam $name" "$n $(T "règles" "rules")"
            done <<<"$tl"
        fi
    else printf '%s\t%s\t%s\n' "nftables" "$abs_" ""; fi
    if command -v iptables >/dev/null; then
        printf '%s\t%s\t%s\n' "iptables" "$(iptables -S INPUT 2>/dev/null | awk '/^-P INPUT/{print "INPUT "$3}')" "$(iptables -S 2>/dev/null | grep -c '^-A') $(T "règles" "rules") ($(iptables -V 2>/dev/null | grep -o 'nf_tables\|legacy' | head -1))"
    fi
    if systemctl is-active -q fail2ban 2>/dev/null; then
        printf '%s\t%s\t%s\n' "fail2ban" "$act_" "$(fail2ban-client status 2>/dev/null | sed -n 's/.*Jail list:[[:space:]]*//p')"
    else printf '%s\t%s\t%s\n' "fail2ban" "$( command -v fail2ban-client >/dev/null && echo "$ina_" || echo "$abs_")" ""; fi
} | tbl
ok "rien de tout cela n'est modifié : clone-DDOS ajoute sa propre table (inet cddos_feed)" "none of this is changed: clone-DDOS adds its own table (inet cddos_feed)"

# ── 4. listening ports ───────────────────────────────────────────────────────
title "4. Ports en écoute" "4. Listening ports"
# one line per proto/port/program: "proto port program scope addresses" — scope pub = listens on a public address or
# on all addresses (0.0.0.0 / ::), lan = only on private addresses. Loopback, ephemeral ports, DHCP/mDNS clients ignored.
scan() {
    for pr in t u; do
        ss -Hl${pr}np 2>/dev/null | while read -r _ _ _ a _ proc; do
            a="$(echo "$a" | sed -E 's/%[^:]*:/:/')"; p="${a##*:}"; h="${a%:*}"; h="${h#[}"; h="${h%]}"
            case "$p" in ''|*[!0-9]*) continue;; esac
            [ "$p" -ge 32768 ] && continue
            [ $pr = u ] && { [ "$p" = 68 ] || [ "$p" = 546 ] || [ "$p" = 5353 ]; } && continue
            echo "$h" | grep -qE '^(127\.|::1$|::ffff:127\.)' && continue
            n="$(echo "$proc" | sed -nE 's/.*\(\("([^"]+)".*/\1/p')"; n="${n##*/}"
            case "$h" in '*'|0.0.0.0|::) sc=pub; h="$(T "toutes" "all")";; *) echo "$h" | grep -qE "$PRIV" && sc=lan || sc=pub;; esac
            echo "$([ $pr = t ] && echo TCP || echo UDP) $p ${n:-?} $sc $h"
        done
    done | awk '{k=$1" "$2" "$3; if(!(k in s)||$4=="pub") s[k]=($4=="pub"?"pub":s[k]=="pub"?"pub":"lan"); if(index(" "a[k]" "," "$5" ")==0) a[k]=(a[k]?a[k]" ":"")$5} END{for(k in s) print k, s[k], a[k]}' \
      | sort -k1,1 -k2,2n
}
SCAN="$(scan)"
{
    printf '%s\t%s\t%s\t%s\t%s\n' "Proto" "Port" "$(T "Programme" "Program")" "$(T "Écoute sur" "Listens on")" "$(T "Joignable" "Reachable")"
    echo "$SCAN" | while read -r pr p n sc a; do
        [ -n "$pr" ] || continue
        a="$( { printf '%s\n' $a | grep -vE "$PRIV"; printf '%s\n' $a | grep -E "$PRIV"; } | paste -sd' ' -)"   # public first
        set -- $a; [ $# -gt 3 ] && a="$1,$2,$3 +$(( $# - 3 ))" || a="$(echo "$*" | tr ' ' ',')"
        # behind a router (no public address): "internet" only if the router forwards the port to this machine
        printf '%s\t%s\t%s\t%s\t%s\n' "$pr" "$p" "$n" "$a" "$([ "$sc" = pub ] && { [ -n "$PUBIP" ] && printf '%s' "$Y$(T "Internet" "internet")$N" || printf '%s' "$Y$(T "si le routeur le redirige" "if the router forwards it")$N"; } || T "réseau local" "local network")"
    done
} | tbl

# ── 5. your connection ───────────────────────────────────────────────────────
title "5. Votre connexion" "5. Your connection"
# only YOUR session: SSH_CONNECTION / SSH_CLIENT, or `who -m` when sudo dropped them (never other established
# connections: a brute-force attempt in progress must not end up on the allowlist)
ALLOW=""
SSH_CONNECTION="${SSH_CONNECTION:-}"; SSH_CLIENT="${SSH_CLIENT:-}"; SELF=" $(hostname -I 2>/dev/null) "
cands="${SSH_CONNECTION%% *} ${SSH_CLIENT%% *} $(who -m 2>/dev/null | sed -nE 's/.*\(([0-9a-fA-F.:]+)\).*/\1/p')"
for ip in $cands; do
    case "$SELF" in *" $ip "*) continue;; esac   # never one of this server's own addresses
    echo "$ip" | grep -qE "$PRIV" && continue
    case ",$ALLOW," in *",$ip,"*) ;; *) ALLOW="${ALLOW:+$ALLOW,}$ip";; esac
done
if [ -n "$ALLOW" ]; then ok "vous êtes connecté depuis $ALLOW" "you are connected from $ALLOW"
else say "  (aucune adresse publique : connexion depuis le réseau local ou la console)" "  (no public address: connected from the local network or the console)"; fi

# =============================================================================
part "B. Prêt à installer cddos-feed" "B. Ready to install cddos-feed"
# =============================================================================
# No configuration question here (12/12/2026): what clone-DDOS protects is set in the client application.
# New installation: every port (new incoming connections from listed addresses, whatever the port: a service added
# later is covered too) and the address you are connected from never filtered. Update: current configuration kept.
# --tcp / --udp remain for experts.
if [ "$INST" = 1 ]; then
    [ "$FORCE_TCP" = 1 ] || TCP="$(cget PORTS_TCP)"
    [ "$FORCE_UDP" = 1 ] || UDP="$(cget PORTS_UDP)"
    ALLOW="$(cget ALLOW)"
fi
miss="${need[*]:-}"
say "  Ce qui va être fait :" "  What will be done:"
say "    6. paquets nécessaires : ${miss:-rien à installer}" "    6. required packages: ${miss:-nothing to install}"
if [ -n "$IKEY" ]; then say "    7. équipement : l'actuel (clé …${IKEY: -6}) ou un autre" "    7. device: the current one (key …${IKEY: -6}) or another"
else say "    7. inscription : la clé de l'équipement vous sera demandée (espace abonné › Équipements)" "    7. enrolment: you will be asked for the device key (subscriber area › Devices)"; fi
if [ "$UI" = web ]; then ed_fr="version web (terminal + page web locale)"; ed_en="web edition (terminal + local web page)"
else ed_fr="version légère (interface dans le terminal)"; ed_en="light edition (interface in the terminal)"; fi
[ "$UI_READY" = 1 ] || { ed_fr="$ed_fr — interface à venir dans une prochaine version, protection seule pour l'instant"; ed_en="$ed_en — interface coming in a later version, protection only for now"; }
if [ "$INST" = 1 ]; then say "    8. mise à jour ${IVER:-?} → $VERSION, configuration conservée (mode $(cget MODE))" "    8. update ${IVER:-?} → $VERSION, configuration kept (mode $(cget MODE))"
else say "    8. installation en observation, sans liste : rien n'est bloqué" "    8. installation in observation mode, without a list: nothing is blocked"
     say "       tous les ports surveillés ; jamais filtrée : ${ALLOW:-—} (réglages ensuite dans l'application)" \
         "       every port watched; never filtered: ${ALLOW:-—} (settings later in the application)"; fi
say "       $ed_fr" "       $ed_en"
echo
if [ "$DRY" = 1 ]; then
    say "  simulation terminée : rien n'a été modifié" "  dry run done: nothing was changed"
    # chosen from the menu: the inventory is done, the installation can follow right away
    if [ "$MENU" = 1 ] && ask "Installer cddos-feed maintenant ?" "Install cddos-feed now?"; then DRY=0
    else
        [ "$MENU" = 1 ] || say "  pour installer : relancez sans --dry-run" "  to install: run again without --dry-run"
        exit 0
    fi
else
    ask "Prêt à installer cddos-feed ?" "Ready to install cddos-feed?" || { say "  annulé : rien n'a été installé" "  cancelled: nothing was installed"; exit 0; }
fi

# =============================================================================
part "C. Installation" "C. Installation"
# =============================================================================
# ── 6. missing packages ──────────────────────────────────────────────────────
title "6. Paquets nécessaires" "6. Required packages"
if [ ${#need[@]} -gt 0 ]; then
    [ -n "$PM" ] || die "à installer vous-même : ${need[*]} (gestionnaire de paquets introuvable)" "install them yourself: ${need[*]} (no package manager found)"
    pk=(); for n in "${need[@]}"; do case "$n:$PM" in iproute2:dnf|iproute2:yum|iproute2:zypper) pk+=(iproute);; *) pk+=("$n");; esac; done
    ask "Installer ${pk[*]} avec $PM ?" "Install ${pk[*]} with $PM?" \
        || die "installez-les vous-même ($PM install ${pk[*]}), puis relancez la commande" "install them yourself ($PM install ${pk[*]}), then run the command again"
    [ "$PM" = apt-get ] && apt-get update -qq
    $PM install -y -q "${pk[@]}" >/dev/null 2>&1 || die "échec de l'installation de ${pk[*]}" "could not install ${pk[*]}"
    ok "installé : ${pk[*]}" "installed: ${pk[*]}"
else ok "rien à installer" "nothing to install"; fi
nft add table inet cddos_setup_test 2>/dev/null && nft delete table inet cddos_setup_test 2>/dev/null \
    && ok "nftables fonctionne" "nftables works" \
    || die "nftables ne fonctionne pas sur ce noyau (système trop ancien ?)" "nftables does not work on this kernel (system too old?)"

# ── 7. enrolment ─────────────────────────────────────────────────────────────
# The device key is asked here, on the terminal (not in the command line: not kept in the shell history, not visible
# to other users in the process list). It is checked against feeds.clone-ddos.org before anything is installed.
# The device then starts WITHOUT a list: its first report (machine name + address) shows in the subscriber area,
# where the subscriber validates it ("is this really my machine?") and activates the list.
title "7. Inscription de l'équipement" "7. Device enrolment"
k="$KEY"
if [ -z "$k" ] && [ -n "$IKEY" ]; then
    ask "Garder l'équipement actuel (clé …${IKEY: -6}) ?" "Keep the current device (key …${IKEY: -6})?" && k="$IKEY"
fi
for try in 1 2 3 4; do
    [ "$try" = 4 ] && die "trop d'essais" "too many attempts"
    if [ -z "$k" ]; then
        [ "$TTY" = 1 ] || die "pas de terminal : donnez la clé de l'équipement avec --key" "no terminal: give the device key with --key"
        printf '  ? %s ' "$(T "Collez la clé de l'équipement (espace abonné › Équipements), ou Q pour quitter :" "Paste the device key (subscriber area › Devices), or Q to quit:")" >/dev/tty
        read -r k </dev/tty || k=""
        isq "$k" && quit
    fi
    k="$(echo "$k" | grep -oE '[a-f0-9]{40}' | head -1)"
    if [ -z "$k" ]; then say "  ${R}✗ ce n'est pas une clé d'équipement (40 caractères 0-9 a-f)$N" "  ${R}✗ not a device key (40 characters 0-9 a-f)$N"; [ "$TTY" = 1 ] || exit 1; continue; fi
    code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 "https://feeds.clone-ddos.org/v1/$k/blocklist.txt")"
    case "$code" in
        200|304) URL="https://feeds.clone-ddos.org/v1/$k/blocklist.txt"; ok "clé reconnue" "key accepted"; break;;
        404) say "  ${R}✗ clé inconnue ou révoquée$N" "  ${R}✗ unknown or revoked key$N"; k=""; [ "$TTY" = 1 ] || exit 1;;
        *) die "feeds.clone-ddos.org injoignable (HTTP $code) : vérifiez l'accès HTTPS sortant" "feeds.clone-ddos.org unreachable (HTTP $code): check outgoing HTTPS";;
    esac
done

# ── 8. installation ──────────────────────────────────────────────────────────
if [ "$INST" = 1 ]; then title "8. Mise à jour ${IVER:-?} → $VERSION" "8. Update ${IVER:-?} → $VERSION"; else title "8. Installation" "8. Installation"; fi
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
for f in cddos-feed-server cddos-feed-server.service cddos-feed-server.timer feed.conf.example install.sh; do
    curl -fsSL "$RAW/$f" -o "$TMP/$f" || die "téléchargement impossible : $RAW/$f" "download failed: $RAW/$f"
done
ok "logiciel téléchargé" "software downloaded"
chmod 755 "$TMP/install.sh" "$TMP/cddos-feed-server"
new=1; [ -f /etc/cddos-feed-server/feed.conf ] && new=0
bash "$TMP/install.sh" --url "$URL" --tcp "$TCP" --udp "$UDP" >"$TMP/install.log" 2>&1 || { cat "$TMP/install.log"; die "l'installation a échoué" "installation failed"; }
# the choices of B (and the device of step 7) are written into the configuration, new or existing; MODE is kept
cset() { if grep -q "^$1=" "$CONF"; then sed -i "s#^$1=.*#$1=$2#" "$CONF"; else echo "$1=$2" >> "$CONF"; fi; }
cset FEED_URL "$URL"; cset PORTS_TCP "$TCP"; cset PORTS_UDP "$UDP"; cset ALLOW "$ALLOW"; cset UI "$UI"
/usr/local/bin/cddos-feed-server >/dev/null 2>&1
if [ "$new" = 1 ]; then ok "configuration écrite : $CONF" "configuration written: $CONF"
else ok "configuration mise à jour : $CONF (mode conservé)" "configuration updated: $CONF (mode kept)"; fi
MODE_NOW="$(cget MODE)"
case "$MODE_NOW" in
    block) ok "service actif (relevé chaque minute), mode BLOCAGE" "service active (fetch every minute), BLOCK mode";;
    off)   warn "mode OFF : le service ne filtre rien (cddos-feed-server observe pour reprendre)" "OFF mode: the service filters nothing (cddos-feed-server observe to resume)";;
    *)     ok "service actif (relevé chaque minute), mode OBSERVATION : rien n'est bloqué" "service active (fetch every minute), OBSERVATION mode: nothing is blocked";;
esac
/usr/local/bin/cddos-feed-server status | sed 's/^/    /'

# commands to check the installation (shown at the end, install or update)
checks() {
    title "Commandes de contrôle" "Check commands"
    {
        printf '%s\t%s\n' "$(T "Commande" "Command")" "$(T "Ce qu'elle montre" "What it shows")"
        printf '%s\t%s\n' "cddos-feed-server status" "$(T "version, mode, adresses chargées, paquets filtrés par port" "version, mode, addresses loaded, packets filtered per port")"
        printf '%s\t%s\n' "systemctl status cddos-feed-server.timer" "$(T "le relevé automatique (chaque minute) est actif" "the automatic fetch (every minute) is active")"
        printf '%s\t%s\n' "tail -f /var/log/cddos-feed-server.log" "$(T "chargements de liste, ce qui est observé ou bloqué, erreurs" "list loads, what is observed or blocked, errors")"
        printf '%s\t%s\n' "journalctl -u cddos-feed-server -n 20" "$(T "les derniers passages du service" "the last runs of the service")"
        printf '%s\t%s\n' "nft list table inet cddos_feed" "$(T "les règles et compteurs réellement en place" "the rules and counters actually in place")"
        printf '%s\t%s\n' "cat /etc/cddos-feed-server/feed.conf" "$(T "la configuration (mode, ports, liste blanche)" "the configuration (mode, ports, allowlist)")"
        printf '%s\t%s\n' "cddos-feed-server --version" "$(T "la version installée" "the installed version")"
    } | tbl
    say "  Et dans l'espace abonné : ligne de l'équipement, « dernier relevé » et « état remonté »." \
        "  And in the subscriber area: the device row, “last fetch” and “reported status”."
}
if [ "$INST" = 1 ] && [ "$k" = "$IKEY" ]; then
    title "Terminé" "Done"
    ok "mise à jour faite, même équipement : rien à valider dans l'espace abonné" "update done, same device: nothing to validate in the subscriber area"
    checks; exit 0
fi
title "Ensuite" "Next"
say "  1. d'ici une minute, cet équipement apparaît dans votre espace abonné, sans liste" "  1. within a minute this device shows in your subscriber area, without a list"
say "  2. vérifiez que c'est bien cette machine ($(hostname), ${PUBIP:-?}), puis cliquez sur « valider » : la liste est chargée au relevé suivant" \
    "  2. check it is this machine ($(hostname), ${PUBIP:-?}), then click “validate”: the list is loaded at the next fetch"
say "  3. ce qui aurait été bloqué : tail -f /var/log/cddos-feed-server.log" "  3. what would have been blocked: tail -f /var/log/cddos-feed-server.log"
say "  4. après un jour ou deux, pour bloquer : cddos-feed-server block" "  4. after a day or two, to block: cddos-feed-server block"
say "     revenir en arrière : cddos-feed-server observe  ·  tout arrêter : cddos-feed-server off" "     go back: cddos-feed-server observe  ·  stop everything: cddos-feed-server off"
checks
exit 0
}
