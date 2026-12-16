import { Controller } from "@hotwired/stimulus"
import { keyboardOff } from "helpers/keyboard_helpers"

// Início's one-time hint (keyboard.md §2, E-03): "Segure Shift para ver os atalhos." It shows until the owner holds
// Shift or dismisses it, and the browser remembers either. Holding Shift only marks it learned: hiding it then would
// move the page while the keycaps are drawn over it, so it goes on the next visit. Not on mobile, where there are no
// keys (E-21).
const STORAGE_KEY = "brain:shift-hint"

export default class extends Controller {
  static get shouldLoad() {
    return !keyboardOff()
  }

  connect() {
    this.element.hidden = localStorage.getItem(STORAGE_KEY) === "seen"
  }

  learn(event) {
    if (event.key === "Shift") localStorage.setItem(STORAGE_KEY, "seen")
  }

  dismiss() {
    localStorage.setItem(STORAGE_KEY, "seen")
    this.element.hidden = true
  }
}
