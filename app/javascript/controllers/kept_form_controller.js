import { Controller } from "@hotwired/stimulus"

// What he typed or ticked in a form stays in this tab until it is sent, so no way out of the page loses it: Voltar, a link,
// Sair. Coming back puts it where he left it. `key` names the form; `refused` says the page shows what he sent, which stands.
export default class extends Controller {
  static values = { key: String, refused: Boolean }

  connect() {
    this.rendered()
  }

  // Each render of the page. A refused one takes him to what is wrong, which may be far from the button he pressed. A live
  // refresh after it writes the server's own fields over what he sent, so that is put back.
  rendered() {
    if (this.refusedValue) {
      this.keep()
      const wrong = this.element.querySelector("[aria-invalid=true]") ?? this.element.querySelector("[role=alert]")
      wrong?.focus()
    } else {
      this.#restore()
    }
  }

  // What a field that is gone from the page held stays too, since it may be back (an extension he turns on again).
  keep() {
    const now = Object.fromEntries(this.#fields.map((field) => [ field.name, this.#read(field) ]))
    const given = Object.fromEntries(Object.entries({ ...this.#kept, ...now }).filter(([ , value ]) => value))
    Object.keys(given).length ? sessionStorage.setItem(this.#name, JSON.stringify(given)) : sessionStorage.removeItem(this.#name)
  }

  // The answer to a form that was taken is another page; a refused one draws this one again.
  sent({ target, detail: { success, fetchResponse } }) {
    if (target === this.element && success && fetchResponse?.redirected) sessionStorage.removeItem(this.#name)
  }

  // Private

  #restore() {
    const given = this.#kept

    this.#fields.filter((field) => given[field.name]).forEach((field) => {
      field.type === "checkbox" ? field.checked = true : field.value = given[field.name]
      field.dispatchEvent(new Event("change", { bubbles: true }))
    })
  }

  #read(field) {
    return field.type === "checkbox" ? field.checked : field.value
  }

  get #kept() {
    return JSON.parse(sessionStorage.getItem(this.#name) ?? "{}")
  }

  get #fields() {
    return [ ...this.element.elements ].filter(({ type }) => type === "checkbox" || type === "text")
  }

  get #name() {
    return `brain-form-${this.keyValue}`
  }
}
