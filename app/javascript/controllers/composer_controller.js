import { Controller } from "@hotwired/stimulus"

// Sends the form a field is in by the keys the field names. A question's composer (the owner's pick L of `pergunta`): ↵
// sends the message, and so does ⌘↵ (Ctrl+↵), which submits any form (keyboard.md); Shift+↵ breaks the line, as a chat's
// box does. The setup's Sobre você: ⌘↵ alone, since its boxes hold more than one line. A key held for an IME composition is the
// composition's, and an empty box sends nothing (the field is required).
export default class extends Controller {
  send(event) {
    if (event.shiftKey || event.isComposing || event.altKey) return

    event.preventDefault()
    this.element.requestSubmit()
  }
}
