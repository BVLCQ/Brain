import { Controller } from "@hotwired/stimulus"
import { openModal } from "helpers/keyboard_helpers"

// The activity drawer (E-10): the page header's button opens it, a panel from the bottom (the owner's pick D of
// `atividade`); its close button, a tap outside or Esc closes it. daisyUI's modal reads the checkbox; this keeps
// aria-expanded and the focus in step with it. Opened, the focus goes to the filter's picked tab, where ← and → walk
// the filter, or to the close button while the list is still empty.
export default class extends Controller {
  static targets = [ "checkbox", "opener", "close" ]

  open() {
    this.#toggle(true)
    const filter = document.querySelector("#activity [role=tab][aria-selected=true]")
    filter?.checkVisibility() ? filter.focus() : this.closeTarget.focus()
  }

  close() {
    this.#toggle(false)
    this.openerTargets.find((opener) => opener.checkVisibility())?.focus()
  }

  // The Esc that closes it does nothing else: the page's own Esc (Voltar) waits for the next one. A dialog open over
  // it takes Esc first (keyboard.md §4).
  closeOnEscape(event) {
    if (this.hasCheckboxTarget && this.checkboxTarget.checked && !openModal()) {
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
