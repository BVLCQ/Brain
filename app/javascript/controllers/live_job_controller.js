import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// A live job's card (E-12, U3). The run's stream refreshes the page as each step resolves (Run#broadcast_progress), but
// a broadcast sent before the stream first confirms, while the socket was down, or while the tab slept, is lost, and the
// card would stay on a step that already ended. So while the run is unfinished, the card asks for the page again,
// morphed in place, when its stream confirms (the first time too) or the tab is shown again. It never polls, and it
// never locks the screen: the owner may leave at any time.
export default class extends Controller {
  static values = { following: Boolean }

  connect() {
    this.source = this.element.querySelector("turbo-cable-stream-source")
    this.dropped = this.source ? !this.source.hasAttribute("connected") : false
    this.observer = new MutationObserver(() => this.#socketChanged())
    if (this.source) this.observer.observe(this.source, { attributes: true, attributeFilter: [ "connected" ] })
  }

  disconnect() {
    this.observer.disconnect()
  }

  shown() {
    if (document.visibilityState === "visible") this.#refresh()
  }

  // A morph takes the page's markup as the server sent it, which never says `connected`: it would take the attribute
  // off a stream that is still subscribed, and the card would take that for a drop. Only the socket says it.
  keepConnected(event) {
    if (event.target.localName === "turbo-cable-stream-source" && event.detail.attributeName === "connected") event.preventDefault()
  }

  // Private

  #socketChanged() {
    if (!this.source.hasAttribute("connected")) {
      this.dropped = true
    } else if (this.dropped) {
      this.dropped = false
      this.#refresh()
    }
  }

  #refresh() {
    if (this.followingValue) Turbo.visit(window.location.href, { action: "replace" })
  }
}
