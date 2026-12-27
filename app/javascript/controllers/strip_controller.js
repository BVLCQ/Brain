import { Controller } from "@hotwired/stimulus"

// A strip wider than its place scrolls sideways inside itself (E-21): Tarefas' board, Configurações' row of sections. It
// opens on its start, which may sit off to the right: the first column with cards when a KPI filters the board (where the
// keys are on, navigable_list selects the same one), the section the owner is in. It scrolls the strip only, never the
// page, so what he tapped stays where it was. And it says on which side there is more (`data-more`), which b-more-x shades.
export default class extends Controller {
  static targets = [ "start" ]

  // A morph takes the strip's markup as the server sent it, which never says `data-more`: it is said again after one.
  connect() {
    this.resizes = new ResizeObserver(() => this.mark())
    this.resizes.observe(this.element)
    document.addEventListener("turbo:morph", this.#remark)
  }

  disconnect() {
    this.resizes.disconnect()
    document.removeEventListener("turbo:morph", this.#remark)
  }

  startTargetConnected(start) {
    const offset = start.getBoundingClientRect().left - this.element.getBoundingClientRect().left
    this.element.scrollTo({ left: this.element.scrollLeft + offset - this.#shade, behavior: "instant" })
  }

  mark() {
    const { scrollLeft, clientWidth, scrollWidth } = this.element
    const more = []

    if (scrollLeft > 1) more.push("left")
    if (scrollLeft + clientWidth < scrollWidth - 1) more.push("right")
    this.element.dataset.more = more.join(" ")
  }

  #remark = () => this.mark()

  // The room the shade takes, which the start keeps clear of.
  get #shade() {
    return parseFloat(getComputedStyle(this.element).scrollPaddingLeft) || 0
  }
}
