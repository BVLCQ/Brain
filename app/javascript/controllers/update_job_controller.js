import { Controller } from "@hotwired/stimulus"
import { formSubmissionUnderWay } from "helpers/turbo_helpers"

// The live job of an update (E-12) on Atualização: while it runs, ask for its JSON twice a second and draw the page again
// (a Turbo visit, which morphs it in place) when a step resolves. Brain stops in the middle of an update, so a request that
// fails is a normal answer: the page waits and asks again, and never reloads onto an error. Leaving the page leaves the
// job running; it is a file, not this page.
export default class extends Controller {
  static values = { url: String, signature: String, interval: { type: Number, default: 1500 } }

  connect() {
    this.timer = setInterval(() => this.#look(), this.intervalValue)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  async #look() {
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return

      const { data } = await response.json()
      // Never while the owner's own submit is on its way: a visit would stop it, and the next look asks again.
      if (data.signature !== this.signatureValue && !formSubmissionUnderWay()) window.Turbo.visit(window.location.href, { action: "replace" })
    } catch {
      // Brain is restarting: ask again.
    }
  }
}
