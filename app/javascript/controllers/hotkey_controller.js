import { Controller } from "@hotwired/stimulus"
import { keyboardOff, openModal, openDrawer, isTyping } from "helpers/keyboard_helpers"

// A key presses a visible control (keyboard.md §1, E-02): Fizzy's hotkey controller. Brain also ignores IME
// composition, selects and contenteditable, and a control behind an open dialog (the dialog owns the keys while it is
// open). Esc closes an open drawer, when no dialog is over it, and does nothing else, so a control that Esc presses
// (Voltar) waits for the next one.
// No keys on mobile (E-21): the control stays, the key goes.
export default class extends Controller {
  static get shouldLoad() {
    return !keyboardOff()
  }

  click(event) {
    if (this.#isClickable && !this.#shouldIgnore(event)) {
      event.preventDefault()
      this.element.click()
    }
  }

  focus(event) {
    if (this.#isClickable && !this.#shouldIgnore(event)) {
      event.preventDefault()
      this.element.focus()
    }
  }

  #shouldIgnore(event) {
    return event.defaultPrevented || event.isComposing || isTyping(event.target) || this.#behindDialog || this.#closesDrawer(event)
  }

  #closesDrawer(event) {
    return event.key === "Escape" && !openModal() && openDrawer()
  }

  get #behindDialog() {
    const dialog = openModal()
    return dialog && !dialog.contains(this.element)
  }

  get #isClickable() {
    return getComputedStyle(this.element).pointerEvents !== "none"
  }
}
