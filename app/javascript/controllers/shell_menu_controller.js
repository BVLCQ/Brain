import { Controller } from "@hotwired/stimulus"

// The sidebar as a drawer below 900 px (E-21, the owner's pick A of `mobile`): a real button opens it, its own button or
// a tap outside closes it, and Esc does too. daisyUI's drawer reads the checkbox; this keeps aria-expanded and the
// focus in step with it.
export default class extends Controller {
  static targets = [ "checkbox", "opener" ]

  open() {
    this.#toggle(true)
    document.getElementById("shell-sidebar")?.querySelector("button, a")?.focus()
  }

  close() {
    this.#toggle(false)
    if (this.hasOpenerTarget && this.openerTarget.checkVisibility()) this.openerTarget.focus()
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
