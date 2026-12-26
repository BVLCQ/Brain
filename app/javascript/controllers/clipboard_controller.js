import { Controller } from "@hotwired/stimulus"

// Copies a value the page shows once (a new token, P4-01) without showing it: the field stays masked, and the button
// says it was copied. A longer text (the setup's diagnosis) is a field in a closed <details>, opened when the browser refuses.
export default class extends Controller {
  static targets = [ "source" ]

  async copy({ currentTarget, params: { done } }) {
    try {
      await navigator.clipboard.writeText(this.sourceTarget.value)
    } catch {
      this.sourceTarget.closest("details")?.setAttribute("open", "")
      if (this.sourceTarget instanceof HTMLInputElement) this.sourceTarget.type = "text"
      this.sourceTarget.select()
      return
    }
    if (done) currentTarget.textContent = done
  }
}
