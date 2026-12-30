# Tailscale: what Brain relies on

Read on **2026-12-29**, from Tailscale's documentation and source, Microsoft's and WebKit's, for N-14 and [ADR-0035](../adr/0035-brain-from-the-phone.md).
**Nothing here was run**: on the build machine Tailscale serves the owner's own things, and no agent runs its program there, not even to ask its state. What only a real
machine can prove is the last section. **Read again on 2026-12-29 for P8-17**; what was new or different is marked *(P8-17)*. Read them again when Tailscale changes something here.

## Serving Brain inside the network

| Fact | What it means for Brain | Source |
|---|---|---|
| `tailscale serve` shares a port of this machine with the devices of the network, by `https`, at a `*.ts.net` name. TLS ends in Tailscale, on this machine | Brain stays on loopback and keeps no certificate | [Serve](https://tailscale.com/kb/1312/serve) |
| It goes on after a restart only when it was started with `--bg`, until turned off. Turning off names the same port; `reset` clears everything the machine serves | always with `--bg`, always off by its own port, **never `reset`** | [`serve` reference](https://tailscale.com/kb/1242/tailscale-serve) |
| It adds headers with who the person is, and takes out any the client wrote | Brain reads none of them (item 4) | [Serve](https://tailscale.com/kb/1312/serve) |
| It picks what to serve by the TLS name and **passes on the client's `Host` as it came** | the reason for a second port (item 2) | source: [`ipnlocal/serve.go`](https://github.com/tailscale/tailscale/blob/b3c6c81757947c70eb17104a2c5403dfbf3580a5/ipn/ipnlocal/serve.go) (`getServeHandler`, the `Rewrite` of its proxy) |
| The target is `http://127.0.0.1` with a port | the second port is on that address | [`serve` reference](https://tailscale.com/kb/1242/tailscale-serve) |
| `status --json` may change its format | read strictly; what is unknown is not "ready" | [CLI](https://tailscale.com/kb/1080/cli) |
| *(P8-17)* With `--peers=false` the answer leaves out the other devices. It ends well (exit 0) in any state, and `BackendState` says which: `NoState`, `NeedsLogin`, `NeedsMachineAuth`, `Stopped`, `Starting`, `Running` | the state is read from the answer, and Brain never asks for the other devices | source: `cmd/tailscale/cli/status.go`, `ipn/backend.go` |
| *(P8-17)* `serve status --json` answers what is served: `TCP`, `Web` (by name and port, then by path), `AllowFunnel`, `Foreground` and `Services`; `null` with nothing | what counts is this list read after each change, not how the program ended | source: `ipn/serve.go`, `cmd/tailscale/cli/serve_v2.go` |
| *(P8-17)* Without `https` on, turning an address on prints a text with a link and **ends well**, or waits for ever | never asked without `https`, always with a time limit, and read back | source: `serve_v2.go` (`enableFeatureInteractive`) |
| *(P8-17)* Turning on replaces what the port's `/` led to, with no question. Turning off without a path takes every path of the port, and works only with Tailscale running, under the name the computer has now | Brain refuses a port that has anything of his, takes back only `/` when he put a path beside it, and asks again later when Tailscale is off. An address of an old name answers nobody | source: `serve_v2.go`, `ipnlocal/serve.go` |
| *(P8-17)* A target may be a socket file (`unix:`), but it needs `root` even for the operator, and Windows refuses it | the target stays a port (ADR-0035) | [CLI](https://tailscale.com/kb/1080/cli), source: `ipn/serve.go` |

## Funnel: never

Funnel puts the same thing **on the public internet**. It uses only ports 443, 8443 and 10000, and needs a permission in the network's policy, which the program adds when Funnel is first used. The last of
`serve` and `funnel` on a port decides which one it is ([Funnel](https://tailscale.com/kb/1223/funnel), [`funnel` reference](https://tailscale.com/kb/1311/tailscale-funnel)). Tailscale's pages disagree on
whether it starts allowed: the Serve page says "enabled by default", the Funnel page "disabled by default". Brain relies on neither. In the source, a request that came through Funnel carries `Tailscale-Funnel-Request`,
and the configuration lists the public ports under `AllowFunnel`; no page documents either. *(P8-17)* The App Store and Standalone variants of macOS cannot turn Funnel on, so there it can only be on Linux, Windows and the open source one.

## Certificates, and the name that becomes public

- `https` has to be turned on once, by the owner, on the admin page (DNS › HTTPS Certificates). Turning it on asks him to accept that the names are published ([HTTPS](https://tailscale.com/kb/1153/enabling-https)).
- Each certificate goes to a public, permanent list (Certificate Transparency) with **the computer's name and the network's**. Anyone can read the name; nobody reaches the computer by it. A name such as
  `notebook-da-marina` would tell who he is, so the page shows the name **before** he turns the address on, and says how to change it. A name already published stays there.
- *(P8-17)* The certificate is asked for at the first visit, not when the address is turned on, so it is the phone that waits, up to a minute.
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

1. A port other than 443 for `https`: the reference now shows 8443 too, and still gives no list of what `serve` takes. Brain asks for its own door's number, 8840, or one of the nine after it.
2. That a second port of WSL2 is reached from Windows in both network modes, and that Brain in WSL2 can start Windows' own program.
3. The message each variant gives without permission, without `https` and signed out. The fake program's come from the source and the pages, and what Brain does not recognise it says so.
4. The copied cookie on the iPhones of today; `Clear-Site-Data` on them; Android's window.
5. How long the first certificate takes. The page has to wait for it and say so.
6. The live updates (`/cable`) through the proxy.
7. *(P8-17)* That `status --json --peers=false` and `serve status --json` answer, in each variant, what the source says, and both together in under four seconds and a half, on a computer that is busy too (`Tailscale::Program.patience`).
8. *(P8-17)* That what else his computer serves is the same after on, off and on: he compares what `serve status` says before and after.
9. *(P8-17)* The program at the places Brain looks: `Tailscale::Program::PLACES`. A Tailscale installed elsewhere reads as not installed.
10. *(P8-17)* Funnel turned on by hand for Brain's address: the door closed within a minute, and Saúde red.
11. *(P8-17b)* That the address goes down as Brain stops and is back after a restart of the computer, with Tailscale starting before and after Brain.
12. *(P8-17b)* "Abrir o Tailscale" on each system with a window: that it shows the window and not a second copy.

## What he looks at on his own phone (P8-19)

What P8-18 proved in Chrome with a phone's size, touch and name, and a real phone has to show. Each line is one thing to do and what to see.

1. **The camera.** At the computer, Configurações › Celular › Autorizar um celular; point the phone's camera and open the address. *See:* "Confira o número", the same number on both screens, and Início by itself a few seconds after "É este, autorizar".
2. **The icon, iPhone.** Início › Mostrar como, and follow the four steps. *See:* the names of the buttons are the ones on the page; if Compartilhar was not in sight, write down where it was. Open the icon: Brain with no bar of Safari's, already in. If it asks for a code instead, show another at the computer and type it: write that down, with the version of iOS.
3. **The icon, Android.** The same, on the Android tab. *See:* one of the two names of step 3 is in the menu, "Instalar" is offered and the icon opens a window of its own, already in.
4. **A computer asleep.** Put the computer to sleep and open Brain on the phone. *See:* within ten seconds "O seu computador não respondeu". Wake it: the page he wanted comes by itself.
5. **Tailscale off on the phone.** Turn it off there and open Brain. *See:* the same page, whose third question names Tailscale. Turn it on: Brain comes back.
6. **The company's VPN.** Turn it on, on the phone. *See:* the same page as in 5, and Brain back when it goes off.
7. **After the pocket.** Open Tarefas, lock the phone for ten minutes, change a title at the computer, unlock. *See:* the new title in a few seconds, with nothing pressed.
8. **A press with no network.** Open a new task, write its title, turn on airplane mode, press Criar. *See:* "O computador não respondeu…", with the words he wrote still there. Turn it off and press again: one task, not two.
9. **Taken away.** With Tarefas open on the phone, press Tirar o acesso at the computer. *See:* "Este celular não entra mais" by itself. Press Voltar as many times as he likes: none of his pages comes back. Do it on the icon's window too, which is the same phone when its cookie was copied.
10. **What stays behind.** After 9, in the iPhone's Ajustes › Safari › Avançado › Dados dos Sites, look for the address. *See:* nothing, or a few KB with no page of his: `Clear-Site-Data` is what only a real Safari answers for.
11. **Big letters.** Raise the size of the text in the phone's own settings to the largest, and open Início, Tarefas and one task. *See:* nothing cut at the edge, and every button there.
12. **The keyboard.** In a new task, write in the last field. *See:* Criar above the keyboard, or a short scroll away.
13. **Sideways.** Turn the phone with Tarefas open. *See:* the same page, and no key drawn on any button.
14. **The wrong clock.** If the phone's date is ever wrong by a day, `https` itself may refuse the address, before Brain. *See:* the browser's own warning, and Brain back with the date right.
