# clone-DDOS — firewall clients

Clients and guides to load **clone-DDOS blocklists** into your firewall.

clone-DDOS is a distributed network of intrusion-detection probes. The lists contain the IP addresses
that are **attacking right now** (port scans, brute force…): an address enters the list while it is active
and leaves it as soon as it stops. Access requires a (free) clone-DDOS subscription and a personal key.

> **Status: beta.** The service is live and free. Formats may still evolve; changes are announced in this repository.

## Supported firewalls

| Firewall | How | Folder | Status |
|---|---|---|---|
| Linux router / gateway (ipset/iptables) | `cddos-feed` client, systemd timer | [`linux-router/`](linux-router/) | testing |
| Linux server / VPS (nftables) | `cddos-feed-server` client, incoming connections, observe mode first | [`linux-server/`](linux-server/) | testing |
| OpenWrt | banIP custom feed | [`openwrt/`](openwrt/) | planned |
| MikroTik RouterOS | `.rsc` script + scheduler | [`mikrotik/`](mikrotik/) | planned |
| Windows Firewall | PowerShell scheduled task | [`windows/`](windows/) | planned |
| CrowdSec | blocklist import | [`crowdsec/`](crowdsec/) | planned |
| pfSense / OPNsense | URL Table alias (no install) | [`docs/pfsense-opnsense/`](docs/pfsense-opnsense/) | available |
| FortiGate | External Threat Feed (no install) | [`docs/fortigate/`](docs/fortigate/) | available |
| Palo Alto | External Dynamic List (no install) | [`docs/paloalto/`](docs/paloalto/) | planned |
| Sophos Firewall | Third-party threat feed (no install) | [`docs/sophos/`](docs/sophos/) | planned |
| Check Point | Custom Intelligence Feed (CSV) | [`docs/checkpoint/`](docs/checkpoint/) | planned |

## Protocol

All exchanges (download, status report, what the subscriber sees): [`docs/PROTOCOL.md`](docs/PROTOCOL.md).

## Principles

- **Your firewall pulls the list** over HTTPS (outbound connection only: works behind NAT / CGNAT).
- One personal key per device, revocable from your clone-DDOS subscription page.
- The list is replaced atomically; if a download fails, the previous list stays in place (never an empty list).
- The Linux clients report back to clone-DDOS (list version loaded, blocked attempts), visible in your
  subscription page; nothing else is sent.

## Contact

https://clone-ddos.org · abuse@clone-ddos.org — license: MIT
