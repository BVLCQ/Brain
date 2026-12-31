# 0035 — Brain from the owner's phone

**Status:** proposed (interpretation of N-14, B-01, N-01, N-02, L-02, D-10, D-11 and spec/01 §8; P8-13 to P8-18). Its tables (P8-13) and the Core's door (P8-14, P8-14b) are built. The owner may
overrule any item; each names its fallback. What a phone may do is his and still open ([Q-144](../plan/QUESTIONS.md)): item 9 says how any answer is
held, not which. The facts about Tailscale, with their sources, are in [`../reference/tailscale.md`](../reference/tailscale.md).

## Context

N-14 lets the owner reach his installed Brain from his phone, in 3.0, through his own Tailscale network. The way there is an official extension, off by
default. Who gets in stays with the Core, because it is the trust boundary (N-01), and the Core names no vendor. Brain still listens on this machine alone,
for one user (B-01).

Today three things together say "this is the owner, at his computer": the port is on loopback, the host is a loopback name, and the session came from a code
only his user can read. A proxy on this machine that brings a phone in breaks the first two: its requests come from `127.0.0.1` too. And `Current.voice ==
"owner"` is what every "in person" rule asks (restore, keys, developer mode, uninstall). A phone that spoke as `owner` would pass all of them.

One fact decided the shape. Tailscale's proxy picks what to serve by the name in the TLS handshake, and hands Brain the `Host` header the client wrote, whatever
it is. So on one shared port, a device in the network could write `Host: localhost` and look like the computer.

## Decision

1. **Two halves, one point.** The Core has the devices, their sessions, the address it accepts and what a phone may do. An extension registers a `phone_way`: it
   gives one address (`https`, one host, one port), its steps and failures, and turns the address on and off. One way is on at a time, as with the memory
   provider. The Core has no word of Tailscale's.
   - *Fallback:* all of it in the extension. It would hold the trust boundary, against N-01.
2. **The phone comes in by a door of its own.** The same Puma listens on a second port of `127.0.0.1`, and a way sends its traffic there alone. A request is
   a phone's when it was accepted on that socket. `Host`, `SERVER_PORT` (which Rack takes from `Host`), `X-Forwarded-*` and any header a vendor adds never decide
   it. With no way on, that port answers 404, empty, to everything. If the port is taken at the start, Brain starts without it and the page says so.
   - *Fallback:* one port, where any forwarded header or any host but loopback means a phone. It rests on a proxy that always adds the header.
3. **At that door everything is refused unless it is named.** Named: the pages and commands of item 9, the pairing page, the assets, the manifest, the service worker, `/parado`
   and `/cable` with a device's session. Never there: `/mcp`, `/session/new` (the launcher's code), `/commands`, `/up`, `/release`, `/dev`, Configurações, and **any
   request with an `Authorization` header**, refused before the token is looked up. So an agent's token, stolen or not, opens nothing from
   outside. The sweep of routes runs at both ports, so a new route fails until it is named or left out.
   - *Fallback:* none; a list of what to refuse would let a new route in.
4. **The address is exact.** `Host` must be the way's host and port, and an `Origin`, when there is one, must be that same `https` address. A write with no `Origin` is refused there,
   since a browser always sends one. The scheme is `https` because the way says so, never because a header does. Every forwarded header and every header of the vendor's is
   taken out before Rails reads it (Rails would take `request.host` from `X-Forwarded-Host`). Who the vendor says the person is
   is never read: **being in his network is not enough**, and it is no part of the answer.
   - *Fallback:* none.
5. **TLS ends at the way's proxy, on this machine.** From there to Brain it is plain text on loopback, as the computer's own page is today. Brain holds no certificate and no key of the way's.
   - *Fallback:* Brain ends TLS itself, and then has a private key to keep and renew.
6. **The cookie is another one.** `__Host-brain_phone`: `Secure`, `HttpOnly`, `SameSite=Strict`, no `Domain`. It has 256 random bits, and Brain keeps only their
   digest. Each request looks the device up, so one that was taken away is out at its next request. It is not `_brain_session`: neither door reads the other's cookie. Form tokens are bound to the
   device. It is not changed on each use: an iPhone copies Safari's cookies into the window it puts on the home screen, and one copy would look like a thief.
   It ends after **30 days without use**, and the devices' list says so.
   - *Fallback:* 90 days. A device that never ends is refused.
7. **Pairing takes both screens.** The owner, at the computer, presses Autorizar um celular. Brain shows a QR good for **2 minutes and one use**. The code goes after the `#`, so it is in no
   log and in no line of the proxy's. For the window on the home screen, which has no camera of ours, the same code can be typed: 8 letters and digits, 5 tries in all, and then it is dead.
   The phone that offers the code gets nothing yet: both screens show the same number, and the owner presses **Autorizar at the computer**. Only then
   does the device exist. One pairing at a time. The code is kept as a digest, goes with Brain's restart, and is filtered from the log like the launcher's.
   - *Fallback:* the QR alone lets the phone in. Whoever photographs the screen first, from inside the network, would be let in.
8. **The home-screen window is the same device when the browser copies the cookie, and pairs itself when it does not.** WebKit says iOS 17.2 and later copy it when the window is made. So the
   order taught is: authorise, then install. A window with no cookie shows the field for the code, never an error.
   - *Fallback:* install first, then type the code inside the window (the prototype's option C).
9. **A phone is the owner, but not in person.** The presence is `owner` and `via` is `phone`; the **voice is a new one, `phone`**. So each rule that asks for `voice == "owner"` refuses it with no
   change. *In person* now means: the owner's session at the computer's own port. `Autonomy::Policy` gets a column for the voice, where a door and an approval
   are refused, and an owner act and a fact pass only when the command declares `phone: true`. A new command, and one of an extension's, starts at the computer
   only. The refusal is `forbidden_presence`, in the words "Faça no computador": no new code in F-06's list. What he decides from the phone counts as decided by him (D-11): `owner_voice?` includes it, and each of its callers is read again, one by one, in P8-15.
   Desfazer from the phone takes back only what a phone may do. Q-144's answer is the list of `phone: true`, and nothing else.
   - *Fallback:* the voice `owner` with a flag. Every rule already written would have to remember to look at it.
10. **History names the device.** `events` gets a `device_id`, empty for all else, and the drawer says "Você, pelo iPhone". A device taken away keeps its row, so its past keeps its name. Pairing, taking away, and turning the way on and
    off are events.
    - *Fallback:* the name in the event's particulars, with no migration, and no way to list what one phone did.
11. **A lost phone is one press.** Tirar o acesso ends the device at its next request, closes its live socket, and has no Desfazer (the reason: authorise it again). Tirar todos does it for all. Turning the extension
    off closes the door first and removes the address after, so a Tailscale that does not answer cannot keep it open. The devices stay listed, with no way in. The refusal asks the browser to drop
    what it kept (`Clear-Site-Data`). What somebody already read, nobody takes back, and the page says that the phone's own lock is the first protection.
    - *Fallback:* turning the way off takes every device away too.
12. **Nothing of his stays on the phone.** Every answer at that door is `no-store`, Turbo keeps no copy of a page, and the service worker keeps what it keeps today, `/parado` and its styles, with words
    of the phone's: the computer is off or asleep, or Tailscale is off on this phone. Originals are read in the reader; Baixar stays at the computer, since a file saved on a phone outlives the access.
    - *Fallback:* Baixar allowed, with a warning.
13. **Limits count the door, not the address.** All comes from `127.0.0.1`, so a limit by address is one limit for all. Before a device is known: small bodies only, 10 requests to pair a minute for the whole door,
    and one of Puma's threads at most, so a device of the network cannot hold the owner's pages at the computer.
    - *Fallback:* a limit by what the proxy says the address is. It is a header, so no.
14. **Funnel is refused in four places.** The address uses a port Funnel does not have (it has 443, 8443 and 10000). The extension does not turn on while Funnel shows either of Brain's ports. It looks again every
    minute; if one is public, the Core closes the door and Saúde is red. And a request that says it came through Funnel is refused.
    - *Fallback:* none.
15. **The extension changes one thing in Tailscale: its own port.** It never signs in or out, never turns Tailscale or HTTPS on, never clears the whole configuration, and refuses a port that serves something else. It installs nothing:
    the page opens the maker's download page. It reads this computer's own state and forgets the rest (the state lists every person and device of the network). An answer it does not know is "não deu para saber", never "pronto".
    - *Fallback:* none.

## Attacking it

| What someone tries | What holds | What is left |
|---|---|---|
| A device of the network, not authorised | items 3, 4, 6: it meets the pairing page and nothing else | it learns that a Brain is there |
| The same, writing `Host: localhost:8790` | item 2 | nothing |
| It asks for `/mcp`, or an agent's JSON, with a stolen token | item 3 | nothing from outside; at the computer the token is as good as before |
| A photo of the QR | items 7: one use, two minutes, and the number on both screens | the owner who presses without reading the number |
| Guessing the typed code | item 7: 40 bits, 5 tries, 2 minutes | somebody in the network can kill a code, and he makes another |
| A page on the internet that calls the address from the phone's browser | items 4 and 6: `Origin`, `SameSite=Strict`, no CORS | nothing |
| Another program or user of the computer calls the second port | item 6: it has no device's cookie. It is as close as it is to the first port today | a program of his own user can read his browser's cookies, as today |
| A stolen phone, unlocked | item 11, and item 9: no door, no setting, no key | it reads and changes tasks until he presses Tirar |
| Someone takes over his Tailscale account | item 4: they reach the pairing page | they could serve another page at that address. Its name is right and its certificate is good, so a cookie would go to it; it is worth nothing at the computer, and Tirar todos ends it |
| Funnel is turned on by hand | item 14 | up to a minute, in which the internet meets the pairing page |
| Another `https` service at the same machine name, on another port | cookies ignore ports, so his phone sends it `__Host-brain_phone` too when he opens that service. `Secure`, `HttpOnly` and `SameSite=Strict` keep it from plain `http`, from scripts and from other sites, and only a program that his own computer serves at that name gets it | that program can be the phone until he presses Tirar, or for thirty days without use. It is worth nothing at the computer |
| Whatever takes the phone's port while Brain is stopped | the address still leads there, so his phone sends it the cookie. A page of Brain's asks for nothing else, and a start on another port takes the address back | a program of his computer, of another user too, gets a cookie good until he presses Tirar, or for thirty days without use. P8-17 has a line that would close it at a clean stop |
| The phone holds the threads with slow requests | item 13 | an authorised phone can still be slow for him |

**What this design does not solve.** The computer has to be on, awake and signed in. Brain cannot wake it, and does not keep it awake by itself.

## Consequences

- N-14 is met with no server mode: both ports are on `127.0.0.1`, and with the extension off nothing is reachable.
- One more thing has to be asked of each new command: may a phone do it? Silence is no.
- The number of voices goes from six to seven, so every table that lists them is touched once, in P8-15.
- No machine of the build has a Tailscale we may touch. The suite uses a fake program; the real one is proven by the owner (P8-19).

## Amendment (P8-14 and P8-14b, interpretation, 2026-12-29): what building the door settled

- **How the port is told** (item 2). `Brain::PhonePort` asks the accepted socket itself for its local port (`getsockname`). Puma's own `env["puma.socket"]` is that socket. When the system can no
  longer say, the request is refused as a phone's. The number is 8840, or the next of ten that nobody has: apart from 8790 to 8799, which the installer gives the Brains
  of one computer, so the phone's port of one never keeps another from starting, and from the memory's 8870 to 8989. A Puma plugin adds the listener to Puma's own, since `rails server` hands PORT over as the
  user's and Puma then ignores every bind of the file, a second `port` line among them. The listener is opened in one step and handed over open, so nobody takes the number between the look and the use.
  A checkout has the port only with `BRAIN_PHONE_PORT`; a demo and the preview, never. A number that is none stops nothing: Brain starts without the port, and Saúde says so.
- **The number is known only once the server is up.** `rails server` loads the whole app before Puma's launcher runs the plugin. So an address left on is judged in `after_booted`, and not as Rails starts, when every way would
  seem to lead to another port.
- **In a container** that is told its PORT and publishes that one, the preview's switch opens no second port. Without the switch, with production and a data folder, there is one on the container's own 127.0.0.1, which nothing
  outside it reaches, whatever `BINDING` says.
- **What answers before the door does.** Puma refuses by itself a request that is no HTTP (400, a second `Host` among them), a body past 64 KB (413) and a verb it does not know (501). None says anything of Brain's. All else with no way on is 404, empty.
- **The way is kept in a file of the data folder** (item 1), 0600, and not in a row, so no copy and no restore opens the door. It holds for the port it was turned on with: when Brain starts with another
  number, the address would lead to some other program, so it is taken back and the owner turns it on again.
  - The file's name says where the way stands. Turning on writes the leaving one first, asks the extension, records it, and renames it open last. Turning off renames it back first, closes the live sockets and only then asks. A cut
    anywhere leaves the door closed and the address remembered, and the next start asks for it again.
  - An extension takes its way with it however it goes off: its switch, a native that did not load, developer mode, the catalog, a removal, a restore.
- **The phone's listener holds 32 connections at most** (item 13), and the rest wait in the system's queue, which costs Brain no file. launchd gives a process 256 open files, and 300 idle connections at that port left the computer's own pages with none.
  What is left: whoever keeps all 32 busy keeps his phone out, never his computer.
- **The headers are a list of those that stay** (item 4), not of those that go. A header nobody thought of says nothing to Rails.
- **`Clear-Site-Data` never says `"cookies"`** (item 11). It would take the cookies of every name under the same registrable domain, another computer of his among them. It says `"cache", "storage"`, and Brain's own
  cookie is ended by name.
- **The number has two digits** (item 7), as in the prototype, worked out from the two digests. Two are enough because a code is spent by the first phone that offers it: the other phone gets a refusal and no number at all, so
  whoever took the code first has one chance in one number, not a hundred tries. The page tells him not to authorise when his phone shows another number, or none.
- **The code is worked out from a key that only the running process has**, so nothing written down gives it back, and a restart ends it.
- **A stranger waits for none of Puma's threads** (item 13). While one stranger is answered, the next gets a 503 that asks again in two seconds. Slow requests hold no thread, since Puma reads a request whole before it takes one.
  How many connections the listener holds is bounded too, above.
- **A stranger writes nothing in the log.** Each visit would add 320 bytes, and 139 a second were measured. Errors are still written, and a wrong code that ends a pairing is told on the computer's page.
- **Why a code ended is said to who made it**, for ten minutes: five wrong codes, which may be somebody else's doing, or the two minutes. The phone is told neither.
- **"Ask again" keeps the code.** The 503 makes the browser ask with a GET, which carries no form, so the page keeps what was sent in the tab's own storage until an answer comes, and offers it again. It never goes into the address.
- **The voice `phone` came here** and not in P8-15 (item 9), because Início opens to a device. Until P8-15 gives it a column, the policy refuses it everything, and no write is named at the door but the pairing.
- **A phone that a restore shut** (item 11, and what P8-13 left open). Tirar o acesso is offered for it too. A restore writes the row alone and leaves the session's digest, so there is still something to take away. His press records his
  act and deletes the digest. That is a change since the restore, so it goes along to the Brain that was kept, and the phone does not get in there either ([ADR-0025](0025-the-readings-of-the-backup.md) item 25).
  - *Options:* leave it listed with nothing to press, which lets a lost phone in again with the way back; end it for good in the restore, which would take from him the phone he still has. *Fallback:* the second.

## Amendment (P8-15, interpretation, 2026-12-29): how the rule is held

- **One source for the door and for the act** (items 3 and 9). A command says `phone: true`, and a controller says which of its pages a phone reads (`phone_pages`), for itself and never for a controller that inherits from it.
  `Phone::Reach` asks the router which action an address is and asks that action. The door asks it before Rails reads the request, and the action that runs asks again. There is no list of addresses to keep beside the
  commands, so the two cannot drift. What says nothing is closed.
- **What the word never opens.** A door, an approval, a command of an agent's own, one that is his in person, and a gate that asks for more than a look (`exact_payload`, `structural`, `reason`, `typed_consent`), whatever the command
  says. An extension's command may say it, with the same limits, and none of the official ones does (Q-144 A).
- **The word may be a list of params.** Q-144 gives a phone a task's text, list and date, and `actions.update` changes more. So it says `phone: %i[ title list due ]`: another param is refused, and the form there has those fields alone.
  A command with a param no form shows (`input: :none`, or where a fact came from) has to list them, and never that one, or Brain does not load: a closing also takes the text of a win, and `phone: true` let a phone rewrite one
  that was recorded at the computer.
- **The policy holds it too.** The voice's column allows a fact, an autonomous act and an owner act only while a command that says so is running (`Current.for_a_phone`, which the command layer alone sets). A write reached any other
  way, by a page that writes or a command run inside another, is refused in the model.
- **A gate from a phone is a look, and never an approval.** Answering a question keeps its `confirm` gate, with its ticket, and records no `Approval`: item 9 gives a phone none. An answer that lets an agent do more
  ("liberar sempre") is refused there, for it writes the agent's own rules. *Fallback:* take the word off `questions.answer`.
  The ticket names the question and the answer, not the phone, so one shown on a phone also works from another of his. Nothing is gained by it: that phone may give the same answer itself, with one more press.
- **Desfazer from a phone takes back what was done from a phone** (`events.device_id`), and nothing else. It is narrower than "an event whose command a phone may run", and needs no table from verbs to commands that could go stale. What he did at
  the computer he takes back there, or by Reabrir, which a phone has. *Fallback:* a list of verbs beside the commands.
- **No run starts from a phone**, an extension's included (`Run.start`).
- **"Faça no computador" is told only to a phone that is in.** It asked for an address of Brain's that is not a phone's, so it reads where to do it (403, `forbidden_presence` in JSON, inside the frame that asked). What it sent is dropped at the
  door. A stranger, and an address nobody has, still get the empty 404 of item 3.
- **Live updates** (item 9 again). The owner's stream carries the drawer's entries, which a phone does not read. A phone's pages follow a stream of their own that says only "ask again".

## Amendment (P8-15b, interpretation, 2026-12-29): what shows, and how "feito" comes back

- **One place decides what is drawn.** Every button, link, form and lazy frame goes through four helpers, and on a phone each asks the door before it is drawn (`PhoneControlsHelper`). What would be refused is not there; a link inside a
  sentence stays as words, marked "no computador". In Revisão, what is not a question says "Faça no computador", why, and that it is in Revisão there (the owner's pick A). The computer's pages ask nothing.
  What a button is not alone in saying goes with it: a package's form, a drop zone, "liberar sempre" among a question's answers, and the words that name a control say instead that it is at the computer. A question whose agent could be
  resumed is only answered from a phone, and the agent applies it later: resuming is a run.
- **"Feito, Desfazer" waits in the process's memory** (`Phone::Said`), under the phone that acted. Its next page takes it, once, and it is gone in a minute. The door still lets no session through: nothing of it is in a cookie or on the disk, and a
  restart forgets it. It lives in one Puma process, and the service is one (nothing sets `WEB_CONCURRENCY`):
  a second would need another place. A lock makes taking it and adding to it one step each: two acts before a page came are both said, each with its Desfazer. Two windows on one phone share it, so the other may show it. *Fallback:* the redirect carries nothing, and the record's page offers Desfazer, by the event.
- **What Brain did because of a phone's act keeps that phone too** (`events.device_id`), or Desfazer could take back only half of it: a proposal settled by a task he closed. It still reads as "Sistema": only what is his says "Você, pelo iPhone".
- **The computer's drawer is drawn for the computer**, whoever acted: the live entry of a phone's act has the buttons that work there.

## Amendment (P8-16, interpretation, 2026-12-29): the page at the computer

- **The way says how it stands, and the Core draws it** (item 14, N-02). The extension's class may have a `look` ([spec/11](../spec/11-extensions.md) §3): a problem, what he has to accept, what is worth knowing. It is read strictly, and an answer that cannot
  be read is never "pronto". It is asked again as the way turns on, so a page left open turns nothing on that has a problem now. *Fallback:* an extension with no `look` is one step, on or off.
- **What the way's class is asked, it answers as itself** (item 7): `look`, `title` and `refuses` have the extension's voice, with nothing of his request, and write nothing. Drawn with his voice, a `title` could let a phone in.
- **"É este" is a press, and not only his voice.** Code of an extension that a page of his draws (a panel, a card, a tab) runs in his request, with his voice. So letting a phone in also asks for `Current.letting_in`, which only that press's
  controller says, for that one phone. It stops a call made by mistake or by the way; it is no wall against code that means harm, which runs in Brain's own process. *Fallback:* every point of an extension under its own voice, which is the
  Core's to do for all of them. *Since issue 464 that is so* ([ADR-0003](0003-autonomy-approvals-and-undo.md), its amendment), and the press stays asked for too.
- **What he accepted is kept in the event of the way that opened**, by the extension's own word for it, and asked again when that is another. *Fallback:* a column.
- **The QR is drawn by Brain.** What it says is a secret for two minutes, and one mode of the standard is all it needs. *Fallback:* the gem `rqrcode`.
- **A pairing is let in or refused by its id and its number** (item 7). Two digits alone are the same in one pairing of a hundred, and a window left open would act on another's. The way going off ends the pairing that waits.
- **The phone's name is his to give, in person**, with Desfazer: it is what History says did it. An agent reads the phones (`settings.phones`) and names none.
- **Tirar o acesso stays open to a relay in the model** (P8-14b), and no command offers it: from this page it is his alone. *Fallback:* a command of its own, the day he asks his agent for it.
- **Privacidade counts what it can.** The pages a phone opens go to it by the way that is on, on the side that leaves; the register has none of them, and the sentences that said "nada" now leave those pages out in words.

## Amendment (P8-17, interpretation, 2026-12-29): the way by Tailscale

- **What counts is what Tailscale lists, never how its program ended** (item 15). It ends well having done nothing when `https` is off. After each change the extension reads the list again, and an address that is not there was not turned on.
- **The port of the address is the number of Brain's own door, or the first free one of the nine after it**, never one that Funnel has. With all ten in use it does not turn on, and says so. *Fallback:* he chooses.
- **An address he removed by hand is not put back.** The page says it is gone and he turns it off and on. *Fallback:* Brain puts it back at the minute's look.
- **An answer it does not recognise stops the turning on and closes nothing.** A Tailscale that was updated should not cut his phone off. What closes is Funnel, and a name that is no longer the one he accepted. *Fallback:* it closes too.
- **One lock among Brain's processes** (`phone.lock`), since the minute's look runs in a worker: without it, an address being turned on reads as a leftover and is taken back. The door closes before the wait, never after it.
- **Saúde stays red after Brain closes the way for a reason, until he turns it on again** (item 14). An address that Funnel opened goes with Brain's own, so a minute later nothing else would say that it happened. *Fallback:* red only while the problem is there.
- **No permission is known only by trying**, since nothing asks Tailscale who may change it. So the press that turns the way on may bring a problem back, and the page shows it in place (`PhoneWayRefused`),
  with a 422. It is read as strictly as a `look`'s problem, in the extension's voice and with writes prevented, and its words are marked as somebody's when the extension did not ship with Brain. *Fallback:* a fixed sentence.
- **All that a page asks of Tailscale takes four and a half seconds together**, under the five the Core waits, so what he reads is "não respondeu" and not "não deu para saber". A question of the press has ten seconds and a change fifteen, for a computer that
  is busy. Past any of them nothing opens and nothing closes, and the minute's look asks again. *Fallback:* longer limits, with the Core's.
- **With the program gone, the address stays remembered**, and the page and the uninstall say that it may still be there. Nothing else can take it back. *Fallback:* call it gone with the program.
- **A cut before the address was known** leaves each of Brain's ten ports that leads to its door to be taken back. Two Brains of one computer have doors of their own, so neither takes the other's; only one that starts on the door the other had when it
  was cut could, and that address would have led to the wrong Brain.
- **The suite cannot reach the real program.** Only an installed Brain knows the places it may be at. A test gives its own, and the servers that tests start in production are told there are none.

## Amendment (P8-17b, interpretation, 2026-12-29): the address while Brain is stopped, and the button that opens Tailscale

- **The address goes down at a clean stop and the same one goes up at the next start.** It answers the row "Whatever takes the phone's port while Brain is stopped" above. Puma lets its listeners go as it begins to stop, before the
  address is taken back, so Brain keeps the same socket once more (`PhonePort::Plugin`) until its process ends, and there is no moment when another program can have the port with the address on. A phone that comes meanwhile waits
  in the system's queue, unread, and is let go as the process ends. A queue whose Puma was killed holds the port with the others it inherited, for the seven seconds it takes to see that and end. His word stands, so History says nothing. Only that address comes back, on the same port, with the extension on and the name he accepted; otherwise the door closes and he turns it on.
  *Fallback:* the address stays up while Brain is stopped, as before.
- **A crash is not covered**, nor a stop with Tailscale off: the address stays, and the start finds it. A stop waits ten seconds for it at most, and says in the log when it gave up.
  The queue ends in five after it, within the twenty that the shortest stop has. launchd does not say how long it waits, so the service's file asks for twenty-five; a service from before this is told so when Brain is installed again, or by an update inside Brain (P8-22).
- **A start after a crash asks History too**: an address left open whose last word there is not his turning it on is closed.
- **What puts it up again is his word in two places**: the file Brain left as it stopped, and the last thing History has of that way, which must be the turning on of this very address. So a copy he restored while Brain was stopped, which never heard of it or
  has it off, opens nothing, and neither does another port, another name or an extension that went off. The start does it as the system, and no request does. *Fallback:* the file alone.
- **A socket file in place of the port would cover both, and cannot be used**: Tailscale asks for `root` to serve one, even from its operator, and refuses it on Windows ([`tailscale.md`](../reference/tailscale.md)).
- **A Tailscale that starts after Brain** is waited for, a minute at a time, and the page says that the address is coming back.
- **"Abrir o Tailscale" is a press of Brain's own page that opens its window** by the system's opener, with the app as its one argument. It takes the press
  itself (`Current.opening_program`), as letting a phone in does: his voice alone is not enough, since code of an extension runs as a page of his is drawn. It runs as the extension, writes nothing, and finds the program by itself: nothing of the request or of a `look` reaches it. *Fallback:* words that say where its icon is.

## Amendment (P8-18, interpretation, 2026-12-30): what the phone sees

- **A phone that was in is told that it is not** (item 11). Its dead cookie brings it, from whatever page it asked for, to `/celular/acesso`, which anybody may read and which says nothing of the owner's. What a page asks for by itself still gets
  the empty 404, and so does a stranger, who learns no address. That 404 empties the caches and leaves the dead cookie, or the next page he opened would be a stranger's: an empty one. *Fallback:* the pairing page, as before.
- **It is told so until it asks for the field of the code** (item 11, 2026-12-30). The secret leaves the phone with the first page he asks for, and the cookie says `over` in its place, a fixed word that opens nothing, for thirty days or until
  `/celular` is opened. Without it the browser's Voltar was a stranger's, an empty 404 at an address with a task's code. It tells who holds the phone that it was in once, as the page of the ended access already does. *Fallback:* no cookie,
  and that 404.
- **An open page leaves by itself.** When its live socket goes, while it has none, or when the phone wakes, it asks the door for a file that only a phone of his gets. Refused, it goes to that page. With no answer, or with the way off, it stays: nothing was taken. *Fallback:* at its next press.
- **"Faça no computador" is a page of Brain's like any other**, with its menu, since only a phone that is in reads it. The pages of a phone that is not in, and of a computer that does not answer, ask for no file, so their colours are written in them, read from
  `themes.css`, and follow the system: which theme he chose is his.
- **What was done is not done twice.** A press whose answer was lost says so, and the same press again is known by the token of its form, which each page draws anew: it leads where the first led (`Phone::Pressed`, ten minutes, in the memory of the
  process, as `Phone::Said`). A restart in between forgets it. The computer's pages have no such network, and stay as they were. *Fallback:* words that ask him to look before pressing again.
- **A computer that sleeps refuses nothing, so the worker stops waiting**: eight seconds for a page, twenty for an act. The proxy's own 502 and 504 count as no answer, to a page and to a press. The limit is of the silence, and starts again with each piece that comes, so a
  slow network gets the time it needs. The worker hands a page over once all of it is here: one that stops in the middle is no answer either, and he never reads part of a list as the whole. He pays for it with a page that shows at its end and not as it comes.
  The first page of a phone, which no worker serves yet, and a file that is no page, come as the browser takes them. At the computer the worker is the one it was. *Fallback:* the browser's own limit, a minute or more.
- **`SameSite=Strict` holds back less once the worker is there** (item 6). The worker asks for a page by its address, which makes the request Brain's own. So a link on another site opens the page as his, where without the worker the phone was a stranger. It is `GET` alone,
  which writes nothing, and the other site sees nothing of the answer. A form of another site still says where it comes from, and the door refuses it (item 4). *Fallback:* the worker passes on the browser's own request, which can be given no limit.
- **The program is named by its extension** (`phone_program`, optional; [spec/11](../spec/11-extensions.md) §3), and only by one that ships with Brain. With another, the page speaks of "o programa que liga este celular ao computador". *Fallback:* always that.
- **The pages that wait ask by a small request, and change only when the answer does.** The number's page reloaded itself every three seconds, which takes a screen reader back to the top each time. *Fallback:* the page that reloads itself.
- **The door's worker and manifest name nothing of the computer's**: the start address, which the computer's worker has in the name of its cache, was in the phone's too (item 12).
- **The history of the browser keeps the titles of his pages**, and nothing of Brain's can take them out. The page of the ended access says so. *Fallback:* one title for every page, which a screen reader pays for.
- **44 px is one rule of the shared controls, on the phone's door alone** ([ui-style.md](../design/ui-style.md) §8). A narrow window of the computer keeps its sizes. *Fallback:* by the kind of pointer, which changes the computer's pages on a touch screen.
