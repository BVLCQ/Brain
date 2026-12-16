import { Controller } from "@hotwired/stimulus"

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

  closeOnEscape() {
    if (this.checkboxTarget.checked) this.close()
  }

  sync() {
    this.openerTargets.forEach((opener) => opener.setAttribute("aria-expanded", this.checkboxTarget.checked))
  }

  #toggle(open) {
    this.checkboxTarget.checked = open
    this.sync()
  }
}
