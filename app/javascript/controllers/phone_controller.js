import { Controller } from "@hotwired/stimulus"

// What a page of his needs on the phone alone (P8-18): the network goes in the middle of a press, the phone sleeps, and his access may end
// while a page is open.
export default class extends Controller {
  static targets = [ "unanswered" ]
  static values = { ended: String, known: String }

  connect() {
    this.gone = new MutationObserver((changes) => { if (changes.some(({ target }) => !target.hasAttribute("connected"))) this.ask() })
    this.gone.observe(document.body, { subtree: true, attributes: true, attributeFilter: [ "connected" ] })
    // A socket that is refused, or never was, says nothing of it.
    this.without = setInterval(() => { if (document.querySelector("turbo-cable-stream-source:not([connected])")) this.ask() }, 5_000)
  }

  disconnect() {
    clearInterval(this.without)
    this.gone.disconnect()
  }

  // Brain closes the socket of a phone he took away, and a phone that slept may have missed it. Whether it is still in, the door says of a
  // file that only a phone of his gets. With no answer the page stays: the computer sleeps, and nothing was taken.
  async ask() {
    if (document.visibilityState !== "visible") return

    const known = await this.#answer(this.knownValue)
    if (known?.status !== 404) return

    // With the way off there is no such page either: it was not this phone that went.
    const ended = await this.#answer(this.endedValue)
    if (ended && ended.status !== 404) location.replace(this.endedValue)
  }

  // Voltar may bring a page back as it was, with no request: it is covered as it goes, and asked for again when it comes back.
  leave({ persisted }) {
    if (persisted) document.documentElement.hidden = true
  }

  comeBack({ persisted }) {
    if (persisted) location.reload()
  }

  // A press with no answer: Brain may have done it. The form stays as it was, and pressing it again does it once (Phone::Pressed).
  unanswered() {
    document.getElementById("toasts")?.append(this.unansweredTarget.content.cloneNode(true))
  }

  // Private

  #answer(address) {
    return fetch(address, { cache: "no-store" }).catch(() => null)
  }
}
