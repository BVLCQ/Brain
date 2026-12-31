import { Controller } from "@hotwired/stimulus"
import { openDrawer, openModal } from "helpers/keyboard_helpers"

// Limites dos agentes: the search and "Mudadas por você" (P4-16b). Every row is on the page with the words it is found by, folded by the server
// (Folding), so what he types is folded the same way and nothing is asked of Brain. A part (a subject, or what has no switch) opens while
// something is looked for, and goes back to how he had it; one with no row left goes, and with no row anywhere the page says so.
// What he typed and the filter outlive a morph (a switch pressed, a refusal that arrives), which draws every row again. The switch of a
// whole subject waits while one of its rows is out of sight: it would turn what he does not see. It keeps its place in the walk of j and k, and
// says why.
export default class extends Controller {
  static targets = [ "search", "changed", "row", "part", "card", "empty", "message", "whole", "waits" ]
  static values = { nothing: String, unchanged: String }

  onlyChanged = false
  wasOpen = null

  // Back on the page, what he had typed is there, with the parts it opened: `remember` marked the ones that he had closed.
  connect() {
    const closed = this.#parts.filter((part) => part.hasAttribute("data-was-closed"))
    if (closed.length) this.wasOpen = this.#parts.filter((part) => !closed.includes(part))
    this.filter()
  }

  // The page as he leaves it, for when he comes back. Marked and not closed: Turbo keeps a copy before a refresh too, with him still here.
  remember() {
    this.#parts.forEach((part) => part.toggleAttribute("data-was-closed", Boolean(this.wasOpen && !this.wasOpen.includes(part))))
  }

  filter() {
    this.apply()
    this.#unfold()
  }

  // Esc clears what was typed, wherever on the page the focus is, and goes back from the page only with nothing left to clear (P2-17). What
  // lies over the page takes it first.
  clear(event) {
    if (event.isComposing || !this.searchTarget.value || openModal() || openDrawer()) return

    event.preventDefault()
    this.searchTarget.value = ""
    this.filter()
  }

  toggleChanged() {
    this.onlyChanged = !this.onlyChanged
    this.filter()
  }

  // Once all is as it started, there is nothing to show of what he changed.
  showUnchanged() {
    this.onlyChanged = false
    this.filter()
  }

  holdWhole(event) {
    if (event.currentTarget.getAttribute("aria-disabled") !== "true") return

    event.preventDefault()
    event.stopImmediatePropagation()
  }

  showAll() {
    this.searchTarget.value = ""
    this.showUnchanged()
    this.searchTarget.focus()
  }

  apply() {
    const terms = this.#terms

    for (const row of this.rowTargets) {
      row.hidden = (this.onlyChanged && !row.hasAttribute("data-changed")) || !terms.every((term) => row.dataset.words.includes(term))
    }
    for (const part of [ ...this.partTargets, ...this.cardTargets ]) part.hidden = !part.querySelector("[data-words]:not([hidden])")

    this.wholeTargets.forEach((whole) => this.#hold(whole))
    this.waitsTarget.hidden = !this.wholeTargets.some((whole) => whole.ariaDisabled && whole.checkVisibility())

    this.emptyTarget.hidden = this.rowTargets.some((row) => !row.hidden)
    this.messageTarget.textContent = this.emptyTarget.hidden ? "" : this.#nothing
    this.changedTarget.setAttribute("aria-pressed", this.onlyChanged)
    this.changedTarget.classList.toggle("btn-primary", this.onlyChanged)
    this.changedTarget.disabled = !this.onlyChanged && !this.rowTargets.some((row) => row.hasAttribute("data-changed"))
  }

  // Private

  #hold(whole) {
    const waits = Boolean(whole.closest("[data-limits-subject]").querySelector("[data-words][hidden]"))
    const says = { "aria-disabled": "true", "aria-describedby": this.waitsTarget.id, "title": this.waitsTarget.textContent }

    for (const [ name, value ] of Object.entries(says)) waits ? whole.setAttribute(name, value) : whole.removeAttribute(name)
  }

  get #parts() {
    return this.partTargets.map((part) => part.querySelector("details"))
  }

  #unfold() {
    const parts = this.#parts

    if (this.onlyChanged || this.#terms.length) {
      this.wasOpen ??= parts.filter((part) => part.open)
      parts.forEach((part) => part.open = true)
    } else if (this.wasOpen) {
      parts.forEach((part) => part.open = this.wasOpen.includes(part))
      this.wasOpen = null
    }
  }

  get #terms() {
    return this.searchTarget.value.normalize("NFKD").replace(/\p{Mn}/gu, "").toLowerCase().split(/\s+/).filter(Boolean)
  }

  get #nothing() {
    const typed = this.searchTarget.value.trim()
    return typed ? this.nothingValue.replace("{query}", () => typed) : this.unchangedValue
  }
}
