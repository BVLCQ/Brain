import { Controller } from "@hotwired/stimulus"

// The form of a memory server that is not Brain's (P5-14, configurations/memory/_where_form). What a test found is of what was typed then:
// another letter takes it away, with the press it allowed. While a call is out the fields wait, so an answer is never drawn beside another
// address. It decides nothing: the server judges the press by the test's own proof.
export default class extends Controller {
  static targets = [ "field", "result", "untested", "use" ]

  changed({ target }) {
    if (!this.fieldTargets.includes(target) || this.resultTarget.dataset.memoryServerAnswer === "untested") return

    this.resultTarget.replaceWith(this.untestedTarget.content.cloneNode(true))
  }

  hold() {
    this.fieldTargets.forEach((field) => { field.readOnly = true })
  }

  release() {
    this.fieldTargets.forEach((field) => { field.readOnly = false })
  }

  // ⌘↵ from a field, where ↵ alone tests.
  use(event) {
    event.preventDefault()
    if (this.hasUseTarget && !event.repeat) this.useTarget.click()
  }
}
