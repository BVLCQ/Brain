import { Controller } from "@hotwired/stimulus"

// The /ask panel (O-02; the prototype's `perguntar` B): a dialog at the side of the page, over whatever page the owner
// is on. A link aimed at its frame (⌘K › Perguntar ao Brain, Sessões, a session) loads the frame, and the panel opens
// once the frame has loaded, with the focus in the question box. What the owner typed in ⌘K comes along into the box,
// in the page only: it is never sent in an address. Esc closes it (a dialog first, keyboard.md §4), and it closes
// before Turbo caches the page. However it closes (Esc, the backdrop, Fechar, a page change), its frame is emptied:
// a closed panel keeps no control whose key could still press it from the page underneath (keyboard.md §1).
export default class extends Controller {
  static targets = [ "frame" ]

  remember(event) {
    const link = event.target.closest?.("[data-turbo-frame=ask_panel]")
    if (!link) return

    this.expected = true
    this.pending = link.dataset.askQuestion
  }

  // Opens on a load the owner asked for (a link aimed at the frame) or inside the open panel. A load that lands after
  // the panel closed (a slow answer) is emptied at once, so it leaves no hidden control behind.
  open() {
    if (!this.element.open && !this.expected) return this.clear()

    this.expected = false
    if (!this.element.open) this.element.showModal()

    const input = this.element.querySelector("[data-ask-target=input]")
    if (input) {
      if (this.pending) input.value = this.pending
      this.pending = null
      input.focus()
    }

    const turns = this.element.querySelectorAll("article[data-turn]")
    turns[turns.length - 1]?.scrollIntoView({ block: "start" })
  }

  clear() {
    this.expected = false
    this.frameTarget.removeAttribute("src")
    this.frameTarget.replaceChildren()
  }

  close() {
    if (this.element.open) this.element.close()
  }
}
