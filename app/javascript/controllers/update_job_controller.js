import { Controller } from "@hotwired/stimulus"
import { formSubmissionUnderWay, pageUnderWay, refreshPage } from "helpers/turbo_helpers"

// The live job of an update (E-12) on Atualização: while it runs, ask for its JSON twice a second and draw the page again
// (a Turbo visit, which morphs it in place) when a step resolves. Brain stops in the middle of an update, so a request that
// fails is a normal answer: the page waits and asks again, and never reloads onto an error. Leaving the page leaves the
// job running; it is a file, not this page. A restore and the demo's card (Boas-vindas) are followed the same way.
// Criar com seu agente follows the drafts and their preview, on a page where he writes and opens dialogs: with `live`, the page is drawn
// again as a live update draws it (live_controller), which leaves both as he has them, and nothing is asked while the tab is hidden.
// One look at a time, whoever is followed: a slow answer is waited for and never asked for twice, and one that does not come (Brain stopped in the
// middle of it) is given up, so the page always asks again.
const PATIENCE = 20_000

export default class extends Controller {
  static values = { url: String, signature: String, interval: { type: Number, default: 1500 }, live: Boolean }

  connect() {
    this.#follow()
  }

  // The morph keeps the element and its controller, so a page that wants to be asked for more or less often says it here.
  intervalValueChanged() {
    this.#follow()
  }

  disconnect() {
    clearInterval(this.timer)
  }

  #follow() {
    clearInterval(this.timer)
    this.timer = setInterval(() => this.#look(), this.intervalValue)
  }

  async #look() {
    if (this.liveValue && document.visibilityState !== "visible") return
    if (this.looking) return

    this.looking = true
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "application/json" }, credentials: "same-origin", signal: AbortSignal.timeout(PATIENCE) })
      if (!response.ok) return

      const { data } = await response.json()
      if (data.signature === this.signatureValue) return
      // Never while the owner's own submit is on its way: a visit would stop it, and the next look asks again.
      if (this.liveValue) {
        if (!pageUnderWay()) refreshPage()
      } else if (!formSubmissionUnderWay()) {
        window.Turbo.visit(window.location.href, { action: "replace" })
      }
    } catch {
      // Brain is restarting: ask again.
    } finally {
      this.looking = false
    }
  }
}
