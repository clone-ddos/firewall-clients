# pfSense / OPNsense

No installation needed: the firewall downloads your clone-DDOS list itself.

You need your device URL, from your clone-DDOS account: **blocklists** → **devices** tab (currently in French: « Appareils »):

```
https://feeds.clone-ddos.org/v1/<your-key>/blocklist.txt
```

The list is plain text, one IPv4 address or CIDR block per line, regenerated every minute.

## pfSense

1. **Firewall → Aliases → IP → Add**
   - Type: **URL Table (IPs)**
   - URL: your device URL
   - Update frequency: 1 day (the minimum offered by the built-in alias)
   - Name: `CDDOS_BLOCKLIST`
2. **Firewall → Rules → WAN → Add** (at the top): Action **Block**, Source **Single host or alias** → `CDDOS_BLOCKLIST`.
3. Optional, to stop outgoing connections from your LAN to listed addresses: same rule on the **LAN** interface with the alias as **Destination**.

For a refresh more often than once a day, use the **pfBlockerNG** package (IPv4 list with your URL, update frequency down to 1 hour).

## OPNsense

1. **Firewall → Aliases → Add**
   - Type: **URL Table (IPs)**
   - Content: your device URL
   - Refresh frequency: e.g. 0 days 1 hour
   - Name: `CDDOS_BLOCKLIST`
2. **Firewall → Rules → WAN → Add**: Action **Block**, Source `CDDOS_BLOCKLIST`. Optionally a LAN rule with the alias as destination.

## Notes

- The list only contains addresses that are attacking right now (within the time window you chose); it changes constantly.
- The key in the URL is personal: one key per firewall, revocable from your account.
- These firewalls do not report back; your account shows when the list was last downloaded.
