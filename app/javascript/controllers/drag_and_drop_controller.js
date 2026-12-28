import { Controller } from "@hotwired/stimulus"

// Dragging a card to another column of the board (E-20; Fizzy's drag_and_drop_controller, without request.js, which
// Brain does not pin). The card goes into the column at once, and the move is posted with the board's own form, which
// Turbo submits as any form; the page the server sends back is the truth. A move the model refuses comes back with the
// card where it was and the model's reason in a toast, so the card snaps back. Onto Feita, or a done card onto another
// column, the drop presses the card's own Concluir, which asks how it went, or Reabrir, which acts at once. A drop decides nothing: the
// model does (Task::Movable), and the card's ← and → buttons post the same command for a phone and for the keys.
export default class extends Controller {
  static targets = [ "item", "container", "form" ]
  static classes = [ "hover" ]

  dragStart(event) {
    const item = this.#itemContaining(event.target)
    if (!item) return

    event.dataTransfer.effectAllowed = "move"
    event.dataTransfer.setData("text/plain", item.dataset.card)
    this.dragItem = item
    this.sourceContainer = this.#containerContaining(item)
  }

  dragOver(event) {
    if (!this.dragItem) return

    event.preventDefault()
    this.#clearHover()
    const container = this.#containerContaining(event.target)
    if (container && container !== this.sourceContainer && this.#takes(container)) container.classList.add(...this.hoverClasses)
  }

  drop(event) {
    if (!this.dragItem) return

    event.preventDefault()
    const item = this.dragItem
    const target = this.#containerContaining(event.target)
    this.#clearHover()
    if (!target || target === this.sourceContainer) return

    if (!item.dataset.moveUrl) {
      this.#press(item, this.#moveTo(target))
    } else if (item.dataset.open !== "true") {
      this.#press(item, "[data-card-reopen]")
    } else if (target.dataset.column === "fechada") {
      this.#press(item, "[data-card-close]")
    } else {
      this.moved = { item, cards: item.parentElement, next: item.nextElementSibling }
      this.#insert(item, target)
      this.#submitMove(item, target.dataset.column)
    }
  }

  // A move that got no answer (the server is down) puts the card back; any answer is a page, which redraws the board.
  submitEnd({ detail: { success } }) {
    if (!success && this.moved) {
      const { item, cards, next } = this.moved
      cards.insertBefore(item, next)
      item.removeAttribute("data-moving")
    }
    this.moved = null
  }

  dragEnd() {
    this.#clearHover()
    this.dragItem = null
    this.sourceContainer = null
  }

  // A card with no address to post to moves by its own buttons alone, each naming the column it leads to (a package's board, P7-01f): a
  // drop presses the one of that column, with its gate and its undo, and a column no button leads to takes nothing.
  #takes(container) {
    return this.dragItem.dataset.moveUrl || this.dragItem.querySelector(this.#moveTo(container))
  }

  #moveTo(container) {
    return `[data-card-move="${container.dataset.column}"]`
  }

  #press(item, selector) {
    item.querySelector(selector)?.click()
  }

  #insert(item, container) {
    const cards = container.querySelector("[data-drag-and-drop-cards]")
    cards.querySelector("[data-column-empty]")?.remove()
    cards.prepend(item)
    item.setAttribute("data-moving", "")
  }

  #submitMove(item, column) {
    const form = this.formTarget
    form.action = item.dataset.moveUrl
    form.querySelector("[name='task[column]']").value = column
    form.requestSubmit()
  }

  #clearHover() {
    this.containerTargets.forEach((container) => container.classList.remove(...this.hoverClasses))
  }

  #itemContaining(element) {
    return this.itemTargets.find((item) => item === element || item.contains(element))
  }

  #containerContaining(element) {
    return this.containerTargets.find((container) => container === element || container.contains(element))
  }
}
