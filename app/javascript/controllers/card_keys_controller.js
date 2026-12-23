import { Controller } from "@hotwired/stimulus"

// The keys of the selected card's controls (keyboard.md §1, E-02): every card of the board carries its controls' keys in
// data attributes (row_hotkey_data), and only the card navigable_list selects takes them, as the hotkey controller's
// binding and aria-keyshortcuts, so `[`, `]`, d and o each press one visible control on the page. What a fold holds takes its
// keys while it is open (Backup's Salvar). A morph puts back the markup the server sent, which has no key bound, and leaves
// what is selected as it was, so each one binds again. No keys on a phone (E-21): nothing is selected there, and a hotkey does not load.
export default class extends Controller {
  connect() {
    this.observer = new MutationObserver(() => this.#refresh())
    this.observer.observe(this.element, { subtree: true, attributes: true, attributeFilter: [ "data-selected", "open" ] })
    document.addEventListener("turbo:morph", this.#refresh)
    this.#refresh()
  }

  disconnect() {
    this.observer.disconnect()
    document.removeEventListener("turbo:morph", this.#refresh)
  }

  #refresh = () => {
    this.element.querySelectorAll("[data-row-key]").forEach((control) => {
      this.#reachable(control) ? this.#bind(control) : this.#unbind(control)
    })
  }

  #reachable(control) {
    const holder = control.closest("[data-card], details")
    return holder?.matches("details") ? holder.open : holder?.hasAttribute("data-selected")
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
