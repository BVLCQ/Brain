import { Controller } from "@hotwired/stimulus"

// The keys of the selected card's controls (keyboard.md §1, E-02): every card of the board carries its controls' keys in
// data attributes (row_hotkey_data), and only the card navigable_list selects takes them, as the hotkey controller's
// binding and aria-keyshortcuts, so `[`, `]`, d and o each press one visible control on the page. No keys on a phone
// (E-21): nothing is selected there.
export default class extends Controller {
  connect() {
    this.observer = new MutationObserver(() => this.#refresh())
    this.observer.observe(this.element, { subtree: true, attributes: true, attributeFilter: [ "data-selected" ] })
    this.#refresh()
  }

  disconnect() {
    this.observer.disconnect()
  }

  #refresh() {
    this.element.querySelectorAll("[data-row-key]").forEach((control) => {
      control.closest("[data-card]")?.hasAttribute("data-selected") ? this.#bind(control) : this.#unbind(control)
    })
  }

  #bind(control) {
    if (control.hasAttribute("aria-keyshortcuts")) return

    control.setAttribute("aria-keyshortcuts", control.dataset.rowKey)
    control.dataset.action = control.dataset.rowKeyAction
    control.dataset.controller = "hotkey"
  }

  #unbind(control) {
    if (!control.hasAttribute("aria-keyshortcuts")) return

    control.removeAttribute("aria-keyshortcuts")
    delete control.dataset.action
    delete control.dataset.controller
  }
}
