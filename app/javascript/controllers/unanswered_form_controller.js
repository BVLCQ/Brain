import { Controller } from "@hotwired/stimulus"
import { hearOwnChange, lastRequest, refreshPage } from "helpers/turbo_helpers"

// A form he sent whose answer never came: he went on before it, which gives the submit up, or Brain did not answer. Whether it was written
// is not known here, so the form stays as he wrote it, and a note in it says so until an answer comes, or until he empties the form.
//
// The note tells him to look at the records, so they are asked for again once the page is there: a copy the browser kept is from before the
// form was sent, and the page that was on its way may be too.
export default class extends Controller {
  static targets = [ "status", "note" ]

  // Whether the records are from before the note. A copy the browser kept has a controller of its own; a form that went on to the page
  // drawn next has the one it had.
  initialize() {
    this.behind = this.#noted
  }

  // The page was drawn anew with the note on it. A screen reader reads what enters a status, and not what came with it.
  connect() {
    if (this.behind) requestAnimationFrame(() => { if (this.#noted) this.#draw() })
  }

  // Turbo gives the request its name right after it says it starts.
  started() {
    queueMicrotask(() => { this.request = lastRequest() })
  }

  // Turbo ends a submit it gave up with no word of how it went.
  ended({ detail: { success, fetchResponse } }) {
    if (success === undefined) this.#note()
    else if (fetchResponse) this.clear()
  }

  // Brain did not answer, or the page of its answer did not arrive whole.
  unanswered({ detail: { form } }) {
    if (this.element.contains(form)) this.#note()
  }

  // Another page with this form is about to be drawn, and takes it along as he has it: the copy the browser keeps shows first when he comes by
  // the menu, and the page that follows it brings an empty one. A morph (which is how a refresh, or a page drawn around an open record, is
  // drawn) leaves it where it is. Turbo copies the page he leaves for its cache a moment from now, with the form still in it.
  carry(event) {
    const { detail } = event, address = this.#address(this.element)
    const fresh = [ ...detail.newBody.querySelectorAll("[data-package-form]") ].find((it) => this.#address(it) === address)
    if (!fresh || detail.renderMethod === "morph") return

    event.preventDefault()
    setTimeout(() => {
      if (detail.renderMethod !== "morph") fresh.replaceWith(this.element)
      detail.resume()
    })
  }

  loaded() {
    if (this.behind) refreshPage()
    this.behind = false
  }

  // He emptied it by hand.
  edited() {
    if (this.#noted && this.#blank) this.clear()
  }

  // The button that empties the form goes with the note, so the focus goes to the first field.
  emptied() {
    this.clear()
    this.element.querySelector("[data-form-field]:not([type=hidden])")?.focus()
  }

  clear() {
    this.behind = false
    this.statusTarget.replaceChildren()
  }

  // Private

  #note() {
    this.behind = true
    this.#draw()
    hearOwnChange(this.request)
  }

  #draw() {
    this.statusTarget.replaceChildren(this.noteTarget.content.cloneNode(true))
  }

  // A field may be named `action`.
  #address(section) {
    return section.querySelector("form").getAttribute("action")
  }

  get #noted() {
    return this.statusTarget.childElementCount > 0
  }

  // A field may be named `reset`.
  get #blank() {
    const form = this.element.querySelector("form"), blank = form.cloneNode(true)
    const said = (it) => new URLSearchParams(new FormData(it)).toString()

    HTMLFormElement.prototype.reset.call(blank)
    return said(form) === said(blank)
  }
}
