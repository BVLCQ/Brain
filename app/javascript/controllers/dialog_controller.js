import { Controller } from "@hotwired/stimulus"
import { keyboardOff } from "helpers/keyboard_helpers"

// A dialog the server opens over its page (Configurações › Extensões: what turning an extension on or off does). It is
// modal as soon as it is on the page, so only its own controls take keys (keyboard.md §4). Esc presses its visible
// Cancelar, which goes back to the page underneath, and ⌘↵ (Ctrl+↵) its visible submit button even from one of its
// fields, where keys otherwise stay with the field (keyboard.md §4's exceptions). It closes before Turbo caches the
// page, so a visit back opens it again from the server's answer. A form's opens on its first field, and never on a combobox,
// whose list would open with it. Left alone, the browser picks the ✕, where ↵ throws the form away. The ↵ that opened it, held or
// pressed again, sends nothing: in a field it counts once he has done anything else there. A gate opens on no field, and never
// on the button that approves.
export default class extends Controller {
  static targets = [ "dismiss", "submit" ]

  connect() {
    if (this.element.open) return

    this.element.showModal()
    if (!keyboardOff()) this.#startingField?.focus()
  }

  cancel(event) {
    event.preventDefault()
    this.dismissTarget.click()
  }

  // Any key, press or text (dictated or pasted, it comes with no key) but a bare ↵ is his; ⌘↵ and the button always send.
  settle(event) {
    if (event.key !== "Enter") this.settled = true
    else if (!this.settled && !event.metaKey && !event.ctrlKey && event.target.matches("input, select")) event.preventDefault()
  }

  submit(event) {
    if (this.hasSubmitTarget && !event.defaultPrevented) {
      event.preventDefault()
      this.submitTarget.click()
    }
  }

  close() {
    this.element.close()
  }

  // Private

  get #startingField() {
    return [ ...this.element.querySelectorAll("[data-form-field]:not([type=hidden], [role=combobox])") ].find((field) => field.checkVisibility())
  }
}
