# dimazigel/tap

Homebrew formulae by dimazigel.

## unbound-doh

[Unbound](https://nlnetlabs.nl/projects/unbound/) built from the
[dimazigel/unbound-doh](https://github.com/dimazigel/unbound-doh) fork
(branch `doh-adblock-native`), which adds:

- `forward-https-upstream`: DNS-over-HTTPS (RFC 8484, HTTP/2) to forwarders;
- the `adblock:` clause: DNS filtering with AdGuard / Adblock filter lists,
  downloaded and checked by Unbound itself.

It installs a ready configuration (`$(brew --prefix)/etc/unbound/unbound.conf`):

- listens on `127.0.0.1` and `::1`, port 53;
- forwards every query over DNS-over-HTTPS to Cloudflare, Google and Quad9;
- blocks ads and trackers with the
  [AdGuard DNS filter](https://adguardteam.github.io/AdGuardSDNSFilter/Filters/filter.txt),
  refreshed every 24 hours;
- validates DNSSEC.

```bash
brew install dimazigel/tap/unbound-doh
```

```bash
sudo brew services start dimazigel/tap/unbound-doh
```

Then point the system at it, for example on macOS:

```bash
networksetup -setdnsservers Wi-Fi 127.0.0.1 ::1
```

Back to the DHCP-provided servers:

```bash
networksetup -setdnsservers Wi-Fi empty
```

The formula is keg-only, so it does not conflict with Homebrew's `unbound`;
the binaries are in `$(brew --prefix unbound-doh)/sbin`. If an
`unbound.conf` already exists, Homebrew keeps it and installs the default as
`unbound.conf.default` next to it.

This is not an official NLnet Labs release.
