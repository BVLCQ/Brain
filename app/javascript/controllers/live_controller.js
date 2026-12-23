import { Controller } from "@hotwired/stimulus"

// Live updates (E-13): a committed change refreshes the open page, which Turbo morphs into its fresh render (as it does
// when an action sends the owner back to the page he was on). What the owner opened on it stays as he left it:
// - a part marked data-live-keep (the activity drawer, the phone's menu, the dialogs) is left alone, unless it is marked
//   data-live-fresh-on-submit and the page is the answer to the owner's own submit of a form inside it (a form refused over
//   its dialog shows its refusal; the jump menu's search form, which submits as he types, is not one of these);
// - a part the server says once (data-live-until-asked, a drop's report) stays until the page is the answer to something he
//   did, a form he sent or a link he followed;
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

    if ((target.hasAttribute("data-live-keep") && !this.#answersSubmitIn(target)) || (target.hasAttribute("data-live-stay") && !detail.newElement) ||
      (target.hasAttribute("data-live-until-asked") && !this.sentForm && !this.followed)) {
      event.preventDefault()
    }
  }

  keepOpen(event) {
    const { target, detail: { attributeName } } = event

    if (OPEN_STATE.includes(attributeName) || (FIELD_STATE.includes(attributeName) && this.#edited(target))) {
      event.preventDefault()
    }
  }

  // The owner's own submit sends him back to the page, morphed, and the form he sent takes its fresh render: the page a
  // save redirects to (turbo:load), or the same page with the refusal over it (a 422 renders without a load). The first
  // render after the answer is that page; from then on a live refresh leaves the dialog, the refusal and what he types
  // next alone. A refresh that lands while the save is still on its way is not the answer, and does not end it; a save
  // that got no page for an answer is over too (brain:unanswered, helpers/turbo_helpers.js).
  submitted({ target }) {
    this.sentForm = target
    this.answered = false
  }

  follow() {
    this.followed = true
  }

  answer() {
    if (this.sentForm) this.answered = true
  }

  rendered() {
    if (this.answered) this.loaded()
  }

  loaded() {
    this.sentForm = null
    this.answered = false
    this.followed = false
  }

  // Private

  #answersSubmitIn(element) {
    return element.hasAttribute("data-live-fresh-on-submit") && Boolean(this.sentForm && element.contains(this.sentForm))
  }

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
