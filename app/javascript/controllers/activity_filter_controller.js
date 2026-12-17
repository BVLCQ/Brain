import { Controller } from "@hotwired/stimulus"
import { keyboardOff } from "helpers/keyboard_helpers"

// The activity drawer's filter by who acted (the owner's pick D of `atividade`, with B's filter): Todos, then each actor
// with entries among those loaded (Você, Agente, Auto-sync, Extensões, Sistema), each with how many are theirs. The
// counts are read from the rows themselves, so an entry that loads with the drawer or arrives live (P2-14) is counted
// at once and takes the filter the owner picked. A row of tabs (WAI-ARIA): a click picks one, and ← and → from the
// filter press the previous and next one (keyboard.md §3; not on a phone, E-21).
export default class extends Controller {
  static targets = [ "bar", "filter", "count", "entry" ]
  static values = { actor: { type: String, default: "" } }

  entryTargetConnected(entry) {
    entry.hidden = !this.#shows(entry)
    this.#recountSoon()
  }

  entryTargetDisconnected() {
    this.#recountSoon()
  }

  pick({ currentTarget }) {
    this.actorValue = currentTarget.dataset.actor
  }

  move(event) {
    const step = { ArrowRight: 1, ArrowLeft: -1 }[event.key]
    if (!step || keyboardOff() || event.shiftKey || event.metaKey || event.ctrlKey || event.altKey) return

    const filters = this.#visibleFilters
    const next = filters[filters.indexOf(event.target.closest("[role=tab]")) + step]
    event.preventDefault()
    if (next) {
      next.click()
      next.focus()
    }
  }

  actorValueChanged() {
    this.entryTargets.forEach((entry) => entry.hidden = !this.#shows(entry))
    this.filterTargets.forEach((filter) => {
      const picked = filter.dataset.actor === this.actorValue
      filter.setAttribute("aria-selected", picked)
      filter.tabIndex = picked ? 0 : -1
      filter.classList.toggle("btn-neutral", picked)
      filter.classList.toggle("btn-ghost", !picked)
    })
  }

  // Private

  #shows(entry) {
    return !this.actorValue || entry.dataset.actor === this.actorValue
  }

  // A list of 300 rows connects one row at a time: the counts follow once, after the last.
  #recountSoon() {
    if (this.recounting) return

    this.recounting = true
    queueMicrotask(() => {
      this.recounting = false
      this.#recount()
    })
  }

  #recount() {
    const entries = this.entryTargets
    this.barTarget.hidden = entries.length === 0

    this.filterTargets.forEach((filter, index) => {
      const actor = filter.dataset.actor
      const count = actor ? entries.filter((entry) => entry.dataset.actor === actor).length : entries.length
      this.countTargets[index].textContent = count
      filter.hidden = Boolean(actor) && count === 0 && actor !== this.actorValue
    })
  }

  get #visibleFilters() {
    return this.filterTargets.filter((filter) => !filter.hidden)
  }
}
