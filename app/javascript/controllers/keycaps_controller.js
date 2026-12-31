import { Controller } from "@hotwired/stimulus"
import { acts, keyboardOff, keyLabel, openModal, isTyping } from "helpers/keyboard_helpers"

// Holding Shift shows each control's key (keyboard.md §2, E-03): a keycap at the control's corner, drawn in a layer
// over the page (b-keycap, position fixed), so no control moves. Releasing Shift, or the window losing focus, hides
// them. Not on mobile (E-21).
export default class extends Controller {
  static targets = [ "layer", "keycap" ]

  static get shouldLoad() {
    return !keyboardOff()
  }

  show(event) {
    if (event.key === "Shift" && !event.repeat && !isTyping(event.target)) {
      this.layerTarget.replaceChildren(...this.#controls.map((control) => this.#keycapFor(control)))
      this.layerTarget.hidden = false
    }
  }

  hide(event) {
    if (event.type === "blur" || event.key === "Shift") {
      this.layerTarget.hidden = true
      this.layerTarget.replaceChildren()
    }
  }

  // The visible controls with a key that acts; with a dialog open, only the dialog's own.
  get #controls() {
    const scope = openModal() || document
    return [ ...scope.querySelectorAll("[aria-keyshortcuts]") ].filter((control) => acts(control.getAttribute("aria-keyshortcuts")) && control.checkVisibility())
  }

  #keycapFor(control) {
    const keycap = this.keycapTarget.content.firstElementChild.cloneNode(true)
    const box = control.getBoundingClientRect()

    keycap.textContent = keyLabel(control.getAttribute("aria-keyshortcuts"))
    keycap.style.left = `${box.right}px`
    keycap.style.top = `${box.top}px`
    return keycap
  }
}
