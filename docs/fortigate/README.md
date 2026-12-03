# FortiGate

No installation needed: FortiOS downloads your clone-DDOS list as an external threat feed.

You need your device URL, from your clone-DDOS account: **blocklists** → **devices** tab (currently in French: « Appareils »):

```
https://feeds.clone-ddos.org/v1/<your-key>/blocklist.txt
```

The list is plain text, one IPv4 address or CIDR block per line, regenerated every minute.

## Set up

1. **Security Fabric → External Connectors → Create New → Threat Feeds → IP Address**
   - Name: `CDDOS_BLOCKLIST`
   - URI of external resource: your device URL
   - HTTP basic authentication: disabled
   - Refresh rate: 1 to 5 minutes
2. **Policy & Objects → Firewall Policy → Create New** (above your other inbound policies):
   - Incoming interface: WAN, Outgoing interface: the internal side
   - Source: `CDDOS_BLOCKLIST`, Destination: all, Service: ALL
   - Action: **DENY**, log violating traffic if you want to see the hits
3. Optional: a policy LAN → WAN with `CDDOS_BLOCKLIST` as **destination** and action DENY, to stop internal machines from reaching listed addresses.

Check the connector status (**View entries**) to see the number of loaded addresses.

## Notes

- The list only contains addresses that are attacking right now (within the time window you chose); it changes constantly.
- The key in the URL is personal: one key per firewall, revocable from your account.
- FortiGate does not report back; your account shows when the list was last downloaded.
