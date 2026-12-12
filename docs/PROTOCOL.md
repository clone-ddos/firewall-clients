# clone-DDOS feeds — protocol

Everything a firewall exchanges with clone-DDOS. All connections are **outbound from the firewall**
(works behind NAT / CGNAT). Server: `feeds.clone-ddos.org` — a dedicated host serving static files, independent
from the clone-ddos.org website.

## 1. Subscriber side (clone-ddos.org)

1. Subscribe (free) and sign in on https://clone-ddos.org.
2. Open **my blocklists** (`/account/feeds`):
   - choose what the list contains: all active attacking IPs, and/or countries, networks (AS: active IPs only, or
     all ranges of the AS), IPs/CIDRs always blocked; an allowlist (IPs/CIDRs, AS) that is never blocked;
   - choose when an inactive IP leaves the list: 30 min, 1 h, 6 h or 24 h without activity;
   - create **one URL per device**. The URL contains a 40-hex personal key: anyone who knows it can read your list.
     Revoke it from the same page if it leaks.
3. Changing the settings never requires a change on the firewall: the same URL serves the new list within a minute.

## 2. Download — `GET https://feeds.clone-ddos.org/v1/<key>/blocklist.txt`

- Regenerated every minute; the file is rewritten **only when its content changes**.
- Send `If-None-Match: <ETag>` (or `If-Modified-Since`): the answer is `304 Not Modified` when nothing changed.
- `200` body: comment lines starting with `#`, then one IPv4 address or CIDR per line, sorted.
  ```
  # clone-DDOS blocklist — <device name>
  # generated: 2026-11-30 14:53:15 UTC · entries: 1817 · active window: 60 min
  # one IPv4 address or CIDR per line · settings: https://clone-ddos.org/account/feeds · abuse@clone-ddos.org
  1.2.3.4
  5.6.7.0/24
  ```
- The first line always starts with `# clone-DDOS blocklist`: a client must refuse any other content (captive
  portal, error page…) and **keep its previous list**.
- `404`: unknown or revoked key. Keep the previous list, alert the administrator.
- Never in a list: private / reserved addresses, the clone-DDOS infrastructure.
- Plain HTTP is redirected to HTTPS (the key is in the URL).
- Recommended polling: every 1 to 5 minutes. Each download is recorded (date, source IP, count) and shown to the
  subscriber.

## 3. Status report — `POST https://feeds.clone-ddos.org/v1/<key>/report`

Optional, sent by the clone-DDOS clients (commercial firewalls cannot send it: only their downloads are visible).
`Content-Type: application/json`, max 256 KB, at most one report every 30 s per key.

```json
{
  "client": "cddos-feed/0.1.0",
  "host": "web1.example.net",
  "list_sha1": "<sha1 of the loaded entries>",
  "entries": 1817,
  "loaded_at": "2026-11-30T14:55:02Z",
  "rejected_packets": 12,
  "blocks": [ {"ip": "45.148.10.188", "src": "192.168.1.50", "port": 443, "hits": 3} ]
}
```

- `blocks`: blocked attempts **since the previous accepted report** — listed IP, local device that tried, destination
  port, count (max 1000 items). Aggregated per day on the server.
- Answers: `200 {"status":"ok","blocks":N,"latest":{"cddos-feed-server":"0.4.0","cddos-feed":"0.4.0"}}` · `404` unknown/revoked key · `400` invalid JSON · `405` not POST ·
  `429` too many reports. A client keeps its blocked attempts and retries when the answer is not `200`.
- `host`: the machine's name, shown to the subscriber with the sending address so that a new device can be checked
  ("is this really my machine?") before its list is activated.
- `latest` (answer): latest published version of each client. A client that is behind logs `update available`
  (once a day) and shows it in `status`; it never updates itself.
- Nothing else is sent: no configuration, no traffic other than the blocked attempts.

## 4. What the subscriber sees (clone-ddos.org/account/feeds)

Per device: entries of its list, last download (UTC date, source IP, number of downloads), last status report
(client, entries loaded, time), blocked attempts today.
