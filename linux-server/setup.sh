#!/bin/bash
# =============================================================================
#  cddos-feed-server — one-command setup for Linux servers / VPS
#  https://github.com/clone-ddos/firewall-clients · MIT
#
#  As root, paste the command shown in your clone-DDOS subscriber area:
#    curl -fsSL https://raw.githubusercontent.com/clone-ddos/firewall-clients/main/linux-server/setup.sh \
#      | bash -s -- 'https://feeds.clone-ddos.org/v1/<key>/blocklist.txt'
#
#  The script does everything else:
#    1. checks the system (distribution, nftables, Python 3, systemd) and installs what is missing;
#    2. finds the ports your server really exposes to the internet (listening on a public address);
#    3. finds the address you are connected from (SSH) and puts it on the allowlist: never filtered;
#    4. downloads and installs the client, starts it in OBSERVATION mode (nothing is blocked yet).
#  Then, after a day or two:  cddos-feed-server block   (back: cddos-feed-server observe / off)
#
#  Options:  --dry-run  show what would be done, change nothing
#            --tcp 22,443 / --udp 53|none   force the ports instead of detecting them
# =============================================================================
{   # whole script in one block: a truncated download (curl | bash) is never run half-way
set -uo pipefail
RAW="https://raw.githubusercontent.com/clone-ddos/firewall-clients/main/linux-server"
URL=""; KEY=""; DRY=0; YES=0; TCP=""; UDP=""; FORCE_TCP=0; FORCE_UDP=0
while [ $# -gt 0 ]; do case "$1" in
    --dry-run) DRY=1; shift;;
    --yes|-y) YES=1; shift;;
    --tcp) TCP="$2"; FORCE_TCP=1; shift 2;;
    --udp) UDP="$2"; FORCE_UDP=1; shift 2;;
    --key) KEY="$2"; shift 2;;
    https://*|[0-9a-f]*) KEY="$1"; shift;;   # older commands: key or URL as argument
    *) echo "usage: setup.sh [--dry-run] [--yes] [--key <device key>] [--tcp 22,443] [--udp 53|none]"; exit 2;; esac; done

case "${LANG:-}${LC_ALL:-}" in fr*|*fr_*) FR=1;; *) FR=0;; esac
say()  { if [ "$FR" = 1 ]; then echo "$1"; else echo "$2"; fi; }
ok()   { say "  ✓ $1" "  ✓ $2"; }
die()  { say "  ✗ $1" "  ✗ $2"; exit 1; }
# Questions : lues sur le terminal (/dev/tty), même quand le script arrive par « curl | bash ». Sans terminal ou avec --yes :
# réponse par défaut. ask "question FR" "question EN" -> 0 = oui
TTY=0; [ "$YES" = 0 ] && [ -r /dev/tty ] && { : </dev/tty; } 2>/dev/null && TTY=1
ask() {
    [ "$TTY" = 1 ] || return 0
    local r; if [ "$FR" = 1 ]; then printf '  ? %s [O/n] ' "$1"; else printf '  ? %s [Y/n] ' "$2"; fi
    read -r r </dev/tty || r=""
    case "$r" in n|N|non|no|No|Non) return 1;; *) return 0;; esac
}
edit() {  # edit "libellé FR" "label EN" valeur -> nouvelle valeur (Entrée = garder)
    [ "$TTY" = 1 ] || { echo "$3"; return; }
    local r; if [ "$FR" = 1 ]; then printf '  ? %s [%s] (Entrée pour garder) ' "$1" "$3" >/dev/tty; else printf '  ? %s [%s] (Enter to keep) ' "$2" "$3" >/dev/tty; fi
    read -r r </dev/tty || r=""
    echo "${r:-$3}" | tr -d ' '
}

say "clone-DDOS — installation de la protection du serveur" "clone-DDOS — server protection setup"
[ "$DRY" = 1 ] && say "(simulation : rien ne sera modifié)" "(dry run: nothing will be changed)"

# ── 0. root + device URL ─────────────────────────────────────────────────────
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
. /etc/os-release 2>/dev/null || true
ok "${PRETTY_NAME:-Linux inconnu}" "${PRETTY_NAME:-unknown Linux}"
command -v systemctl >/dev/null && command -v journalctl >/dev/null || die "systemd est nécessaire" "systemd is required"
PM=""; for p in dnf yum apt-get zypper; do command -v $p >/dev/null && { PM=$p; break; }; done
need=()
command -v nft >/dev/null || need+=(nftables)
if command -v python3 >/dev/null && python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 6) else 1)'; then :; else need+=(python3); fi
command -v ss >/dev/null || need+=(iproute2)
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
if [ "$DRY" = 1 ]; then
    command -v nft >/dev/null && nft list tables >/dev/null 2>&1 && ok "nftables présent" "nftables present"
else
    nft add table inet cddos_setup_test 2>/dev/null && nft delete table inet cddos_setup_test 2>/dev/null \
        && ok "nftables fonctionne" "nftables works" \
        || die "nftables ne fonctionne pas sur ce noyau (système trop ancien ?)" "nftables does not work on this kernel (system too old?)"
fi
ok "Python 3, systemd" "Python 3, systemd"
systemctl is-active -q firewalld 2>/dev/null && ok "firewalld actif : conservé tel quel (table séparée)" "firewalld active: left as is (separate table)"
command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q active && ok "ufw actif : conservé tel quel (table séparée)" "ufw active: left as is (separate table)"

# ── 2. exposed ports ─────────────────────────────────────────────────────────
say "2. Ports ouverts" "2. Open ports"
# Every listening port, with its program: "pub|lan port name". pub = listens on a public address or on all addresses
# (0.0.0.0 / ::), lan = only on private addresses (local network: not filtered). Loopback and ephemeral ports ignored.
scan() {  # $1 = t | u
    ss -Hl"$1"np 2>/dev/null | while read -r _ _ _ a _ proc; do
        a="$(echo "$a" | sed -E 's/%[^:]*:/:/')"; p="${a##*:}"; h="${a%:*}"; h="${h#[}"; h="${h%]}"
        case "$p" in ''|*[!0-9]*) continue;; esac
        [ "$p" -ge 32768 ] && continue                                                       # ephemeral ports (RPC helpers…)
        [ "$1" = u ] && { [ "$p" = 68 ] || [ "$p" = 546 ] || [ "$p" = 5353 ]; } && continue   # DHCP / mDNS clients
        n="$(echo "$proc" | sed -nE 's/.*\(\("([^"]+)".*/\1/p')"; n="${n##*/}"
        case "$h" in 127.*|::1|::ffff:127.*) continue;;
            10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*|100.6[4-9].*|100.[7-9][0-9].*|100.1[01][0-9].*|100.12[0-7].*|169.254.*|fe80*|fd*|fc*) echo "lan $p ${n:-?}";;
            *) echo "pub $p ${n:-?}";;
        esac
    done | sort -k1,1 -k2,2n -u
}
# "22 (sshd), 53 (named)" from scan lines of one scope; same port seen twice (v4 + v6) shown once
label() { awk -v s="$1" '$1==s && !seen[$2]++ {printf "%s%s (%s)", (n++?", ":""), $2, $3}'; }
plist() { awk -v s="$1" '$1==s {print $2}' | sort -n -u | paste -sd, -; }
ST="$(scan t)"; SU="$(scan u)"
[ "$FORCE_TCP" = 1 ] || TCP="$(echo "$ST" | plist pub)"
[ "$FORCE_UDP" = 1 ] || UDP="$(echo "$SU" | plist pub)"
[ -n "$TCP" ] || TCP=22
[ -n "$UDP" ] || UDP=none
lt="$(echo "$ST" | label pub)"; lu="$(echo "$SU" | label pub)"
ok "TCP : ${lt:-$TCP}" "TCP: ${lt:-$TCP}"
ok "UDP : ${lu:-$UDP}" "UDP: ${lu:-$UDP}"
# ports listening only on the local network: not protected, but shown so that nothing is left out silently
nt="$(echo "$ST" | awk 'NR==FNR{if($1=="pub")p[$2]=1;next} $1=="lan" && !p[$2]' - <(echo "$ST") | label lan)"
nu="$(echo "$SU" | awk 'NR==FNR{if($1=="pub")p[$2]=1;next} $1=="lan" && !p[$2]' - <(echo "$SU") | label lan)"
if [ -n "$nt$nu" ]; then
    say "  non protégés, car ils n'écoutent que sur le réseau local :" "  not protected, as they only listen on the local network:"
    [ -n "$nt" ] && say "    TCP : $nt" "    TCP: $nt"
    [ -n "$nu" ] && say "    UDP : $nu" "    UDP: $nu"
    say "    (ajoutez-les ci-dessous si Internet peut les atteindre)" "    (add them below if the internet can reach them)"
fi
# no public address on the machine: it sits behind a router (NAT); only the ports the router forwards get internet traffic
PUBIP="$(ip -o addr show scope global 2>/dev/null | awk '{sub(/\/.*/,"",$4); print $4}' \
    | grep -vE '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.|169\.254\.|f[cd]|fe80)' | head -1)"
if [ -z "$PUBIP" ]; then
    say "  ! cette machine n'a pas d'adresse publique : elle est derrière un routeur. Seuls les ports que votre routeur" \
        "  ! this machine has no public address: it sits behind a router. Only the ports your router forwards to it"
    say "    redirige vers elle reçoivent du trafic d'Internet. Pour protéger tout le réseau, installez plutôt le logiciel" \
        "    receive internet traffic. To protect the whole network, install the software on the router instead"
    say "    sur le routeur (type « Routeur / pare-feu Linux »)." "    (“Linux router / firewall” type)."
fi
say "  seuls ces ports seront protégés ; vous pouvez corriger les listes :" "  only these ports will be protected; you can correct the lists:"
TCP="$(edit "ports TCP" "TCP ports" "$TCP")"
UDP="$(edit "ports UDP (none = aucun)" "UDP ports (none = no UDP)" "$UDP")"

# ── 3. your own address ──────────────────────────────────────────────────────
say "3. Votre adresse de connexion (jamais filtrée)" "3. Your connection address (never filtered)"
ALLOW=""
# only YOUR session: SSH_CONNECTION / SSH_CLIENT, or `who -m` when sudo dropped them (never other established
# connections: a brute-force attempt in progress must not end up on the allowlist)
SSH_CONNECTION="${SSH_CONNECTION:-}"; SSH_CLIENT="${SSH_CLIENT:-}"; SELF=" $(hostname -I 2>/dev/null) "
cands="${SSH_CONNECTION%% *} ${SSH_CLIENT%% *} $(who -m 2>/dev/null | sed -nE 's/.*\(([0-9a-fA-F.:]+)\).*/\1/p')"
for ip in $cands; do
    case "$SELF" in *" $ip "*) continue;; esac   # never one of this server's own addresses
    case "$ip" in ""|127.*|::1|10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*) continue;; esac
    case ",$ALLOW," in *",$ip,"*) ;; *) ALLOW="${ALLOW:+$ALLOW,}$ip";; esac
done
if [ -n "$ALLOW" ]; then ok "$ALLOW" "$ALLOW"; else say "  (aucune adresse publique détectée : réseau privé ou console)" "  (no public address found: private network or console)"; fi

# ── 4. enrolment, 5. install ───────────────────────────────────────────────────────────────
enrol 4
say "5. Installation" "5. Install"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
for f in cddos-feed-server cddos-feed-server.service cddos-feed-server.timer feed.conf.example install.sh; do
    curl -fsSL "$RAW/$f" -o "$TMP/$f" || die "téléchargement impossible : $RAW/$f" "download failed: $RAW/$f"
done
chmod 755 "$TMP/install.sh" "$TMP/cddos-feed-server"
new=1; [ -f /etc/cddos-feed-server/feed.conf ] && new=0
bash "$TMP/install.sh" --url "$URL" --tcp "$TCP" --udp "$UDP" >"$TMP/install.log" 2>&1 || { cat "$TMP/install.log"; die "l'installation a échoué" "installation failed"; }
if [ "$new" = 1 ] && [ -n "$ALLOW" ]; then sed -i "s#^ALLOW=.*#ALLOW=$ALLOW#" /etc/cddos-feed-server/feed.conf; /usr/local/bin/cddos-feed-server >/dev/null 2>&1; fi
[ "$new" = 0 ] && say "  configuration existante conservée (/etc/cddos-feed-server/feed.conf)" "  existing configuration kept (/etc/cddos-feed-server/feed.conf)"
ok "installé, mode OBSERVATION : rien n'est bloqué, ce qui l'aurait été est noté" "installed, OBSERVATION mode: nothing is blocked, what would be is logged"
/usr/local/bin/cddos-feed-server status | sed 's/^/    /'
echo
say "Ensuite :" "Next:"
say "  • d'ici une minute, cet équipement apparaît dans votre espace abonné ; il démarre sans liste" "  • within a minute this device shows in your subscriber area; it starts without a list"
say "  • vérifiez que c'est bien cette machine (nom, adresse), puis cliquez sur « valider » : la liste est chargée au relevé suivant" "  • check it is this machine (name, address), then click “validate”: it is loaded at the next fetch"
say "  • ce qui aurait été bloqué : tail -f /var/log/cddos-feed-server.log" "  • what would have been blocked: tail -f /var/log/cddos-feed-server.log"
say "  • après un jour ou deux, pour bloquer : cddos-feed-server block" "  • after a day or two, to block: cddos-feed-server block"
say "  • revenir en arrière : cddos-feed-server observe  ·  tout arrêter : cddos-feed-server off" "  • go back: cddos-feed-server observe  ·  stop everything: cddos-feed-server off"
exit 0
}
