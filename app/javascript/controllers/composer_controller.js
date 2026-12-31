import { Controller } from "@hotwired/stimulus"

// Sends the form a field is in by the keys the field names. A question's composer (the owner's pick L of `pergunta`): ↵
// sends the message, and so does ⌘↵ (Ctrl+↵), which submits any form (keyboard.md); Shift+↵ breaks the line, as a chat's
// box does. The setup's Sobre você: ⌘↵ alone, since its boxes hold more than one line. A key held for an IME composition is the
// composition's, and an empty box sends nothing (the field is required). What unfolds to be written in (a question's Outra coisa) gives its
// box the focus, by its key too: the letters he goes on typing are other answers' keys.
export default class extends Controller {
  send(event) {
    if (event.shiftKey || event.isComposing || event.altKey) return

    event.preventDefault()
    this.element.requestSubmit()
  }

  // The fold opens after the click is over.
  begin() {
    if (!this.element.open) setTimeout(() => this.element.querySelector("textarea").focus())
  }
}
