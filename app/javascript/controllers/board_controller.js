import { Controller } from "@hotwired/stimulus"

// A board that scrolls sideways inside itself (E-21, and up to 1280 px) opens on its start column: the first one with
// cards when a KPI filters it, which may sit off to the right. It scrolls the board only, never the page, so the
// filter's note stays where the owner tapped. Where the keys are on, navigable_list selects the same column.
export default class extends Controller {
  static targets = [ "start" ]

  startTargetConnected(column) {
    const offset = column.getBoundingClientRect().left - this.element.getBoundingClientRect().left
    this.element.scrollTo({ left: this.element.scrollLeft + offset, behavior: "instant" })
  }
}
