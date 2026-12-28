import { Controller } from "@hotwired/stimulus"
import { keyboardOff, openModal, openDrawer, isTyping } from "helpers/keyboard_helpers"

// A key presses a visible control (keyboard.md §1, E-02): Fizzy's hotkey controller. Brain also ignores IME
// composition, selects and contenteditable, and a control behind an open dialog (the dialog owns the keys while it is
// open). Esc closes an open drawer, when no dialog is over it, and does nothing else, so a control that Esc presses
// (Voltar) waits for the next one.
// A held key presses once (keyboard.md §1): the repeats the keyboard sends are swallowed, so nothing acts on what the owner has
// not read yet. What only moves the selection (j/k, navigable_list) goes on repeating.
// No keys on mobile (E-21): the control stays, the key goes.
export default class extends Controller {
  static get shouldLoad() {
    return !keyboardOff()
  }

  click(event) {
    if (this.#isClickable && !this.#shouldIgnore(event)) {
      event.preventDefault()
      if (!event.repeat) this.element.click()
    }
  }

  focus(event) {
    if (this.#isClickable && !this.#shouldIgnore(event)) {
      event.preventDefault()
      this.element.focus()
    }
  }

  #shouldIgnore(event) {
    return event.defaultPrevented || event.isComposing || isTyping(event.target) || this.#behindDialog || this.#closesDrawer(event) ||
      this.#outsideSelection
  }

  // A control inside an item of a list the keys walk answers only while that item is the selected one: j/k move the
  // selection, and a key never acts on an item the owner moved away from (Revisão's open item, P3-08).
  get #outsideSelection() {
    const item = this.element.closest("[data-navigable-list-target~=item]")
    return item && item.getAttribute("aria-selected") !== "true" && item.getAttribute("data-selected") !== "true"
  }

  #closesDrawer(event) {
    return event.key === "Escape" && !openModal() && openDrawer()
  }

  get #behindDialog() {
    const dialog = openModal()
    return dialog && !dialog.contains(this.element)
  }

  // Nor does a control folded away in a closed <details>: only its summary is on the page.
  get #isClickable() {
    // A disabled control is no control (the Sondar press while a probe run is unfinished): the key does nothing.
    return !this.element.disabled && this.element.getAttribute("aria-disabled") !== "true" &&
      getComputedStyle(this.element).pointerEvents !== "none" && !this.element.closest("details:not([open]) > :not(summary)")
  }
}
