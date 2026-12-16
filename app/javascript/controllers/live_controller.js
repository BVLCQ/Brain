import { Controller } from "@hotwired/stimulus"

// Live updates (E-13): a committed change refreshes the open page, which Turbo morphs into its fresh render (as it does
// when an action sends the owner back to the page he was on). What the owner opened on it stays as he left it:
// - a part marked data-live-keep (the activity drawer, the phone's menu, the dialogs) is left alone;
// - a toast (data-live-stay) may turn into the next one, but only the owner takes it away;
// - nothing opened on the page (a <details>, a dialog, an expanded control) closes, and the item j/k selected stays on
//   its record: every navigable row has an id, so the morph pairs it with its own fresh render, not its position;
// - what he is typing, or has changed, in a field stays, unless the page is the answer to his own submit of its form.
const OPEN_STATE = [ "open", "aria-expanded", "aria-selected", "data-selected" ]
const FIELD_STATE = [ "value", "checked", "selected" ]

export default class extends Controller {
  keep(event) {
    const { target, detail } = event
    if (!(target instanceof Element)) return

    if (target.hasAttribute("data-live-keep") || (target.hasAttribute("data-live-stay") && !detail.newElement)) {
      event.preventDefault()
    }
  }

  keepOpen(event) {
    const { target, detail: { attributeName } } = event

    if (OPEN_STATE.includes(attributeName) || (FIELD_STATE.includes(attributeName) && this.#edited(target))) {
      event.preventDefault()
    }
  }

  // The owner's own submit sends him back to the page, morphed, and the form he sent takes its fresh render.
  submitted({ target }) {
    this.sentForm = target
  }

  loaded() {
    this.sentForm = null
  }

  // Private

  #edited(control) {
    const field = control instanceof HTMLOptionElement ? control.closest("select") : control
    if (!(field instanceof HTMLInputElement || field instanceof HTMLTextAreaElement || field instanceof HTMLSelectElement)) return false
    if (this.sentForm && field.form === this.sentForm) return false

    return field === document.activeElement || this.#changed(control)
  }

  #changed(control) {
    if (control instanceof HTMLOptionElement) return control.selected !== control.defaultSelected
    if (control.type === "checkbox" || control.type === "radio") return control.checked !== control.defaultChecked
    return control.value !== control.defaultValue
  }
}
