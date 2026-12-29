# Tailscale: what Brain relies on

Read on **2026-12-29**, from Tailscale's documentation and source, Microsoft's and WebKit's, for N-14 and [ADR-0035](../adr/0035-brain-from-the-phone.md).
**Nothing here was run**: on the build machine Tailscale serves the owner's own things, and no agent runs its program there, not even to ask its state. What only a real
machine can prove is the last section. Read each page again before building (P8-17).

## Serving Brain inside the network

| Fact | What it means for Brain | Source |
|---|---|---|
| `tailscale serve` shares a port of this machine with the devices of the network, by `https`, at a `*.ts.net` name. TLS ends in Tailscale, on this machine | Brain stays on loopback and keeps no certificate | [Serve](https://tailscale.com/kb/1312/serve) |
| It goes on after a restart only when it was started with `--bg`, until turned off. Turning off names the same port; `reset` clears everything the machine serves | always with `--bg`, always off by its own port, **never `reset`** | [`serve` reference](https://tailscale.com/kb/1242/tailscale-serve) |
| It adds headers with who the person is, and takes out any the client wrote | Brain reads none of them (item 4) | [Serve](https://tailscale.com/kb/1312/serve) |
| It picks what to serve by the TLS name and **passes on the client's `Host` as it came** | the reason for a second port (item 2) | source: [`ipnlocal/serve.go`](https://github.com/tailscale/tailscale/blob/b3c6c81757947c70eb17104a2c5403dfbf3580a5/ipn/ipnlocal/serve.go) (`getServeHandler`, the `Rewrite` of its proxy) |
| The target is `http://127.0.0.1` with a port | the second port is on that address | [`serve` reference](https://tailscale.com/kb/1242/tailscale-serve) |
| `status --json` may change its format | read strictly; what is unknown is not "ready" | [CLI](https://tailscale.com/kb/1080/cli) |

## Funnel: never

Funnel puts the same thing **on the public internet**. It uses only ports 443, 8443 and 10000, and needs a permission in the network's policy, which the program adds when Funnel is first used. The last of
`serve` and `funnel` on a port decides which one it is ([Funnel](https://tailscale.com/kb/1223/funnel), [`funnel` reference](https://tailscale.com/kb/1311/tailscale-funnel)). Tailscale's pages disagree on
whether it starts allowed: the Serve page says "enabled by default", the Funnel page "disabled by default". Brain relies on neither. In the source, a request that came through Funnel carries `Tailscale-Funnel-Request`,
and the configuration lists the public ports under `AllowFunnel`; no page documents either.

## Certificates, and the name that becomes public

- `https` has to be turned on once, by the owner, on the admin page (DNS › HTTPS Certificates). Turning it on asks him to accept that the names are published ([HTTPS](https://tailscale.com/kb/1153/enabling-https)).
- Each certificate goes to a public, permanent list (Certificate Transparency) with **the computer's name and the network's**. Anyone can read the name; nobody reaches the computer by it. A name such as
  `notebook-da-marina` would tell who he is, so the page shows the name **before** he turns the address on, and says how to change it. A name already published stays there.
- The certificates end after 90 days. Those that Serve uses are made by Tailscale; the page that says he renews them himself is about files saved by hand.

## Each system

| System | What is different | Source |
|---|---|---|
| macOS, App Store | The program is inside the app, `/Applications/Tailscale.app/Contents/MacOS/Tailscale`. From a script it needs `TAILSCALE_BE_CLI=1`, or the app opens instead. It can share a port, not files. It runs only while he is signed in | [CLI](https://tailscale.com/kb/1080/cli), [variants](https://tailscale.com/kb/1065/macos-variants), [`serve` reference](https://tailscale.com/kb/1242/tailscale-serve) |
| macOS, Standalone | The one Tailscale recommends. The same as above, and he can install a launcher at `/usr/local/bin/tailscale` | the same |
| macOS, open source | No window; runs before sign-in; the only one with Funnel | [variants](https://tailscale.com/kb/1065/macos-variants) |
| Linux | Only `root` changes what is served, until his user is made the operator (`tailscale set --operator`), once, with `sudo`. Brain never uses `sudo` | [CLI](https://tailscale.com/kb/1080/cli) |
| Windows with WSL2 | Tailscale says to run it **on Windows, not inside WSL2**, and never on both. Windows reaches a port of WSL2's loopback at its own `localhost` (`localhostForwarding`, on by default in the NAT mode; ignored in the mirrored mode, where the two share loopback) | [WSL2](https://tailscale.com/kb/1295/install-windows-wsl2), [Microsoft](https://learn.microsoft.com/en-us/windows/wsl/wsl-config) |
| Windows, signed out | Tailscale stops until he signs in again, unless he turns on its unattended mode | [unattended](https://tailscale.com/docs/how-to/run-unattended) |

## The phone, and the account

- **A phone has one VPN at a time** ([other VPNs](https://tailscale.com/docs/reference/faq/other-vpns)). With his company's VPN on, Tailscale is off, and Brain does not open. The page says so.
- **The free plan is for non-commercial use**, says the [prices page](https://tailscale.com/pricing): up to 6 people, with no limit to a person's devices. Brain is for professional work, so whether the free plan fits is the owner's to
  check with Tailscale. The extension says it once and decides nothing.
- **A computer's sign-in ends after 180 days** by default, and then nothing reaches it until he signs in again ([key expiry](https://tailscale.com/docs/features/access-control/key-expiry)). The extension warns two weeks before.
- **A computer that is asleep or off answers nobody.** No page of Tailscale's says it in those words; it follows from the program running on that computer.
- **iPhone:** when he puts the page on the home screen, iOS 17.2 and later copy Safari's cookies to the new window ([WebKit](https://webkit.org/blog/14787/webkit-features-in-safari-17-2/)); after that each has its own.

## Only a real machine proves

1. A port other than 443 for `https`: the reference shows 443 alone, and gives no list of what `serve` takes.
2. That a second port of WSL2 is reached from Windows in both network modes, and that Brain in WSL2 can start Windows' own program.
3. The message each variant gives without permission, without `https` and signed out.
4. The copied cookie on the iPhones of today; `Clear-Site-Data` on them; Android's window.
5. How long the first certificate takes. The page has to wait for it and say so.
6. The live updates (`/cable`) through the proxy.
