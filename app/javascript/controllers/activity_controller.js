import { Controller } from "@hotwired/stimulus"
import { openModal } from "helpers/keyboard_helpers"

// The activity drawer (E-10): the page header's button opens it on the right, its close button, a tap outside or Esc
// closes it. daisyUI's drawer reads the checkbox; this keeps aria-expanded and the focus in step with it.
export default class extends Controller {
  static targets = [ "checkbox", "opener" ]

  open() {
    this.#toggle(true)
    document.getElementById("activity")?.querySelector(".drawer-side button")?.focus()
  }

  close() {
    this.#toggle(false)
    this.openerTargets.find((opener) => opener.checkVisibility())?.focus()
  }

  // The Esc that closes it does nothing else: the page's own Esc (Voltar) waits for the next one. A dialog open over
  // it takes Esc first (keyboard.md §4).
  closeOnEscape(event) {
    if (this.checkboxTarget.checked && !openModal()) {
      event.preventDefault()
      this.close()
    }
  }

  sync() {
    this.openerTargets.forEach((opener) => opener.setAttribute("aria-expanded", this.checkboxTarget.checked))
  }

  #toggle(open) {
    this.checkboxTarget.checked = open
    this.sync()
  }
}
