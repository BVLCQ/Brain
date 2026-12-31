import { Controller } from "@hotwired/stimulus"

// What he gives his agent on Objetivos e projetos, until he sends it: his words and the card he was on stay in this tab, as his
// tree does (tree_editor), so no way out of the step loses them. A browser keeps no file for a page, so only its name stays, to say
// it was not sent. Continuar stops once and says there is something not sent; pressed again, it goes on without it.
const KEPT = "brain-setup-plan-request"

export default class extends Controller {
  static targets = [ "description", "file", "unsent", "lost" ]
  static values = { given: Array, refused: Boolean }

  connect() {
    this.refusedValue ? this.keep() : this.#restore()
  }

  keep(event) {
    if (event && event.target.form !== this.#form) return

    this.unsentTarget.hidden = true
    if (event) this.#right(event.target)
    if (event?.target === this.fileTarget) this.lostTarget.hidden = true
    this.#store(this.#given)
  }

  // Continuar, by its button or its key: what is not sent is shown to him first.
  hold(event) {
    if (!event.submitter?.matches("[data-tree-onward]") || !this.#unsent || !this.unsentTarget.hidden) return

    event.preventDefault()
    this.#show(this.descriptionTarget.value.trim() ? "descrever" : "arquivo")
    this.#store(this.#given)
    this.unsentTarget.hidden = false
    this.unsentTarget.focus()
  }

  // It was sent, or he went on without it. One request takes one card's: what the other holds is kept, and is there again once
  // the page that answers has emptied the form.
  sent({ target, detail: { success, fetchResponse, formSubmission: { body } } }) {
    if (!success || !fetchResponse?.redirected) return

    if (target === this.#form) {
      const way = body.get("plan_request[way]") === "arquivo" ? "descrever" : "arquivo"
      const { description, file } = this.#given
      this.#store(way === "descrever" ? { way, description, file: "" } : { way, description: "", file })
      this.left = true
    } else if (body.get("tree[onward]")) {
      sessionStorage.removeItem(KEPT)
    }
  }

  loaded() {
    if (this.left) this.#restore()
    this.left = false
  }

  // Private

  // He is changing it, so what was wrong with it goes, with its message.
  #right(field) {
    if (!field.hasAttribute("aria-invalid")) return

    document.getElementById(field.getAttribute("aria-describedby"))?.remove()
    field.removeAttribute("aria-describedby")
    field.removeAttribute("aria-invalid")
  }

  #show(way) {
    document.getElementById(`way-${way}`).checked = true
  }

  #store(given) {
    given.description.trim() || given.file ? sessionStorage.setItem(KEPT, JSON.stringify(given)) : sessionStorage.removeItem(KEPT)
  }

  async #restore() {
    const kept = JSON.parse(sessionStorage.getItem(KEPT))
    if (!kept) return

    if (await this.#sentAlready(kept.description)) kept.description = ""
    this.descriptionTarget.value ||= kept.description
    if (kept.way && kept.description) this.#show(kept.way)
    if (kept.file && !this.fileTarget.files.length) {
      this.#show("arquivo")
      this.lostTarget.textContent = this.lostTarget.dataset.text.replace("%{name}", () => kept.file)
      this.lostTarget.hidden = false
    }
    this.#store(this.#given)
  }

  // The page went away before the answer, or another tab sent it: it is among what he gave this step already. It is kept
  // as a note, whose last line ends (Original::Noteable).
  async #sentAlready(description) {
    if (!description.trim() || !crypto.subtle) return false

    const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`${description.trim()}\n`))
    return this.givenValue.includes([ ...new Uint8Array(digest) ].map((byte) => byte.toString(16).padStart(2, "0")).join(""))
  }

  get #unsent() {
    return Boolean(this.#given.description.trim() || this.#given.file)
  }

  get #given() {
    return { way: this.#form.elements["plan_request[way]"].value, description: this.descriptionTarget.value, file: this.fileTarget.files[0]?.name ?? "" }
  }

  get #form() {
    return this.descriptionTarget.form
  }
}
