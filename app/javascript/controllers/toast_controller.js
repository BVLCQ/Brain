import { Controller } from "@hotwired/stimulus"

// A toast goes when the owner dismisses it (E-11). ⌘Z presses the Desfazer of the newest toast that has one, so when
// such a toast arrives the older ones give their key up: two controls never share a key (keyboard.md §1).
export default class extends Controller {
  connect() {
    if (!this.element.querySelector("[aria-keyshortcuts]")) return

    document.querySelectorAll("#toasts [aria-keyshortcuts]").forEach((control) => {
      if (!this.element.contains(control)) {
        control.removeAttribute("aria-keyshortcuts")
        control.removeAttribute("data-action")
      }
    })
  }

  dismiss() {
    this.element.remove()
  }
}
