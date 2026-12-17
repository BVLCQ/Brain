import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { formSubmissionUnderWay } from "helpers/turbo_helpers"

// A live job's card (E-12, U3). The run's stream refreshes the page as each step resolves (Run#broadcast_progress), but
// a broadcast sent before the stream first confirms, while the socket was down, or while the tab slept, is lost, and the
// card would stay on a step that already ended. So while the run is unfinished, the card asks for the page again,
// morphed in place, when its stream confirms (the first time too) or the tab is shown again. Turbo also drops a refresh
// that lands while a visit is under way (Session#refresh), and that visit may have fetched the page before the step
// ended; so a message heard after a visit started asks for the page again once that visit loads. It never polls, and it
// never locks the screen: the owner may leave at any time.
export default class extends Controller {
  static values = { following: Boolean }

  connect() {
    this.source = this.element.querySelector("turbo-cable-stream-source")
    this.dropped = this.source ? !this.source.hasAttribute("connected") : false
    this.observer = new MutationObserver(() => this.#socketChanged())
    this.heard = () => { this.heardSinceVisit = true }
    if (this.source) {
      this.observer.observe(this.source, { attributes: true, attributeFilter: [ "connected" ] })
      this.source.addEventListener("message", this.heard)
    }
  }

  disconnect() {
    this.observer.disconnect()
    this.source?.removeEventListener("message", this.heard)
  }

  // A visit that starts now fetches the page after every message heard so far.
  visited() {
    this.heardSinceVisit = false
  }

  // Turbo forgets the visit only after `turbo:load`, so the page is asked for once it has.
  loaded() {
    if (this.heardSinceVisit) {
      this.heardSinceVisit = false
      queueMicrotask(() => { if (this.element.isConnected) this.#refresh() })
    }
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

  // Never while the owner's own submit is on its way: a visit would stop it, and its answer is fresh anyway.
  #refresh() {
    if (this.followingValue && !formSubmissionUnderWay()) Turbo.visit(window.location.href, { action: "replace" })
  }
}
