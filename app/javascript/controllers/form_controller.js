import { Controller } from "@hotwired/stimulus"

// A command's form over its page (E-15, L-06, U11; forms/_dialog). It does two things and decides nothing: it asks the
// server what a typed date or duration means and shows the answer beside the field, and, in an edit, it sends only the
// fields the owner changed, so the server reads "the rest stays". A date is never read here: the browser has no parser,
// the text goes to the server's (Form::Preview) and what comes back is the label to show.
export default class extends Controller {
  static values = { changedOnly: Boolean, previewUrl: String }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  // Each keystroke asks again after a short pause; an answer that is no longer the latest question is dropped.
  preview(event) {
    clearTimeout(this.timer)
    const input = event.currentTarget
    this.timer = setTimeout(() => this.#ask(input), 150)
  }

  async #ask(input) {
    this.request?.abort()
    this.request = new AbortController()

    const query = new URLSearchParams({ kind: input.dataset.formPreviewKind, text: input.value })
    try {
      const response = await fetch(`${this.previewUrlValue}?${query}`, { headers: { Accept: "application/json" }, signal: this.request.signal })
      const { data } = await response.json()
      const note = this.element.querySelector(`[data-form-preview="${input.dataset.formField}"]`)
      if (!note || !data) return

      note.textContent = data.status === "ok" ? `→ ${data.label}` : data.label
      note.classList.toggle("text-error", data.status === "error")
      note.classList.toggle("text-muted", data.status !== "error")
      input.setAttribute("aria-invalid", data.status === "error")
    } catch (error) {
      if (error.name !== "AbortError") throw error
    }
  }

  // Another choice in a list may change the example another field shows while it is empty, and one with no example for it does
  // not ask for that field: hidden and disabled, it sends nothing. An example is never a value.
  example({ target }) {
    const { example, exampleFor } = target.selectedOptions[0]?.dataset ?? {}
    const field = exampleFor && this.element.querySelector(`[data-form-field="${exampleFor}"]`)
    if (!field) return

    const asked = field.closest("fieldset")
    asked.hidden = asked.disabled = !example
    field.placeholder = example ?? ""
  }

  // What is asked for only with some choices of this list comes and goes with them: hidden and disabled, a field sends nothing.
  ask({ target }) {
    this.element.querySelectorAll(`[data-asked-by="${target.dataset.formField}"]`).forEach((asked) => {
      asked.hidden = asked.disabled = !JSON.parse(asked.dataset.askedWhen).includes(target.value)
    })
  }

  // A live refresh keeps his choice and draws the fields as the server's own choice asks for them. It is told before the browser paints,
  // so the field he is in keeps the focus.
  askAgain() {
    this.element.querySelectorAll("select").forEach((target) => this.ask({ target }))
  }

  // The browser puts the first choices back after it says so.
  emptied() {
    requestAnimationFrame(() => this.askAgain())
  }

  // Before the form goes: in an edit, a field still as the page drew it is left out (a disabled control is not sent).
  send() {
    if (!this.changedOnlyValue) return

    this.element.querySelectorAll("fieldset[data-field]").forEach((field) => {
      if (!this.#changed(field)) field.querySelectorAll("[name]").forEach((control) => { control.disabled = true })
    })
  }

  // A box gives every line break back as one character, whatever the text had: that is no change of his.
  #changed(field) {
    const read = (values) => values.map((value) => value.replace(/\r\n?/g, "\n")).filter(Boolean)
    const now = read([ ...field.querySelectorAll("[name]") ].map((control) => control.value))
    const before = read([].concat(JSON.parse(field.dataset.formOriginal || "null") ?? []))

    return now.join("\u0000") !== before.join("\u0000")
  }
}
