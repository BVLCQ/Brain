import { Controller } from "@hotwired/stimulus"
import { onceRead, pressedByKey } from "helpers/reading_helpers"

// A button that acts on what the page shows beside it, whose key passes to the next one's as soon as it acts (Permitir, on Limites dos
// agentes): the second of two quick presses would say yes to what nobody read. No key presses it until it has been there for a gate's second.
// It is told apart by being connected: the key and this come to a button together. `data-read` only says so.
export default class extends Controller {
  connect() {
    this.read = false
    this.giveUp = onceRead(() => {
      this.read = true
      this.element.setAttribute("data-read", "")
    })
  }

  disconnect() {
    this.giveUp()
    this.element.removeAttribute("data-read")
  }

  hold(event) {
    if (this.read || !pressedByKey(event)) return

    event.preventDefault()
    event.stopImmediatePropagation()
  }
}
