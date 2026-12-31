import { Controller } from "@hotwired/stimulus"

// The keys of the selected card's controls (keyboard.md §1, E-02): every card of the board carries its controls' keys in
// data attributes (row_hotkey_data), and only the card navigable_list selects takes them, as the hotkey controller's
// binding and aria-keyshortcuts, so `[`, `]`, d and o each press one visible control on the page. What a fold holds takes its
// keys while it is open (Backup's Salvar), and what neither holds takes its keys while it is in sight: the part this
// controller is on, hidden or shown by CSS alone (Objetivos e projetos' ways), changes size as it comes and goes. A morph puts back
// the markup the server sent, which has no key bound, and leaves what is selected as it was, so each one binds again. No keys on a phone (E-21): nothing is selected there, and a hotkey does not load.
export default class extends Controller {
  connect() {
    this.observer = new MutationObserver(() => this.#refresh())
    this.observer.observe(this.element, { subtree: true, attributes: true, attributeFilter: [ "data-selected", "open" ], childList: true })
    this.sizes = new ResizeObserver(() => this.#refresh())
    this.sizes.observe(this.element)
    document.addEventListener("turbo:morph", this.#refresh)
    this.#refresh()
  }

  disconnect() {
    this.observer.disconnect()
    this.sizes.disconnect()
    document.removeEventListener("turbo:morph", this.#refresh)
  }

  #refresh = () => {
    this.element.querySelectorAll("[data-row-key]").forEach((control) => {
      this.#reachable(control) ? this.#bind(control) : this.#unbind(control)
    })
  }

  #reachable(control) {
    const holder = control.closest("[data-card], details")
    if (!holder) return control.checkVisibility()

    return holder.matches("details") ? holder.open : holder.hasAttribute("data-selected")
  }

  #bind(control) {
    if (control.hasAttribute("aria-keyshortcuts")) return

    control.setAttribute("aria-keyshortcuts", control.dataset.rowKey)
    control.dataset.action = `${control.dataset.rowKeyAction} ${control.dataset.action ?? ""}`.trim()
    control.dataset.controller = "hotkey"
  }

  #unbind(control) {
    if (!control.hasAttribute("aria-keyshortcuts")) return

    control.removeAttribute("aria-keyshortcuts")
    control.dataset.action = control.dataset.action.replace(control.dataset.rowKeyAction, "").trim()
    delete control.dataset.controller
  }
}
