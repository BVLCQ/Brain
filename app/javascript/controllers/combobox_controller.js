import { Controller } from "@hotwired/stimulus"

// A field that picks records by typing (people, projects, deliverables, areas; ui-style.md §6, from Fizzy's combobox,
// never a <datalist>): the server finds them as the owner types, aliases and accents handled by the model, and the
// chosen ones sit as chips beside the box, each with the hidden field the form sends. The people's list ends with
// "Nova pessoa", which creates them through the one command that does (people.add) and picks them.
//
// ↓ ↑ move through the list, ↵ picks the highlighted option, Esc closes the list (and only the list), and Backspace in
// an empty box takes back the last chip. Every one of them is also a click.
export default class extends Controller {
  static targets = [ "input", "list", "status", "chip" ]
  static values = { url: String, multiple: Boolean, name: String, createUrl: String, createScope: String, depends: String }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  search() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.#load(), 120)
  }

  async #load() {
    this.request?.abort()
    this.request = new AbortController()

    const query = new URLSearchParams({ q: this.inputTarget.value })
    const depends = this.#dependsOn
    if (depends) query.set("project", depends)

    try {
      const response = await fetch(`${this.urlValue}?${query}`, { headers: { Accept: "text/html" }, signal: this.request.signal })
      // An answer that is not the list (his session ended, Brain is stopping) is a whole page: never drawn inside the field, and he is told.
      this.listTarget.innerHTML = response.ok ? await response.text() : ""
      if (!response.ok) this.#refuse(this.inputTarget.dataset.refused)
      else if (this.refused) this.#say("")
      this.options.forEach((option, position) => { option.id = `${this.inputTarget.id}_option_${position}` })
      this.#dropChosen()
      this.#open(this.options.length > 0)
      this.#highlight(0)
    } catch (error) {
      if (error.name !== "AbortError") throw error
    }
  }

  keydown(event) {
    if (event.isComposing) return

    switch (event.key) {
      case "ArrowDown": event.preventDefault(); this.listTarget.hidden ? this.search() : this.#highlight(this.index + 1); break
      case "ArrowUp": event.preventDefault(); this.#highlight(this.index - 1); break
      case "Enter": if (this.#isOpen && this.current) { event.preventDefault(); this.#pick(this.current) } break
      case "Escape": if (this.#isOpen) { event.preventDefault(); event.stopPropagation(); this.#open(false) } break
      case "Backspace": if (!this.inputTarget.value) this.#removeLast(); break
      case "Tab": this.#open(false); break
    }
  }

  // The list is not focusable, so a click on an option must not take the focus off the box before it picks.
  hold(event) {
    event.preventDefault()
  }

  pick(event) {
    const option = event.target.closest("[role=option]")
    if (option) this.#pick(option)
  }

  remove(event) {
    event.currentTarget.closest("[data-combobox-target=chip]").remove()
    this.#changed()
    this.inputTarget.focus()
  }

  leave(event) {
    if (!this.element.contains(event.relatedTarget)) this.#open(false)
  }

  get options() {
    return [ ...this.listTarget.querySelectorAll("[role=option]") ]
  }

  get current() {
    return this.options[this.index]
  }

  get #isOpen() {
    return !this.listTarget.hidden
  }

  // The value of the field this one depends on (the deliverables, on the project): the last one the form would send. A
  // combobox's field is its empty hidden input plus a chip's, so the form's elements by that name are a list whose own
  // value is "".
  get #dependsOn() {
    const form = this.dependsValue && this.element.closest("form")
    if (!form) return null

    const values = [ ...form.querySelectorAll(`[name="${CSS.escape(this.dependsValue)}"]`) ].map((field) => field.value).filter(Boolean)
    return values.at(-1)
  }

  async #pick(option) {
    if (option.dataset.create !== undefined) return this.#create(option.dataset.create)

    this.#choose(option.dataset.value, option.dataset.label)
  }

  // A new person goes through the same command as the Pessoas page, so there is one writer and its event (spec/03). It
  // goes by Turbo's own fetch, which names the request, so the refresh the new person's event brings to this very page
  // is the one Turbo knows to skip: it would otherwise land on a form the owner is submitting.
  async #create(name) {
    this.#say(this.inputTarget.dataset.creating)

    const response = await window.Turbo.fetch(this.createUrlValue, {
      method: "POST", body: JSON.stringify({ [this.createScopeValue]: { name } }),
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content }
    })
    const payload = await response.json()

    if (response.ok) {
      this.#choose(payload.data.person.slug, payload.data.person.name)
      this.#say(this.inputTarget.dataset.created.replace("{name}", payload.data.person.name))
    } else {
      this.#refuse(payload.error?.message ?? payload.message)
    }
  }

  #choose(value, label) {
    if (!this.multipleValue) this.chipTargets.forEach((chip) => chip.remove())
    if (!this.chipTargets.some((chip) => chip.dataset.value === value)) this.#chip(value, label)

    this.inputTarget.value = ""
    this.listTarget.replaceChildren()
    this.#open(false)
    this.#changed()
    this.inputTarget.focus()
  }

  #chip(value, label) {
    const template = this.element.querySelector("template")
    const chip = template.content.firstElementChild.cloneNode(true)

    chip.dataset.value = value
    chip.querySelector("[data-chip-label]").textContent = label
    chip.querySelector("input").value = value
    chip.querySelector("button").setAttribute("aria-label", template.dataset.removeLabel.replace("{label}", label))
    this.inputTarget.before(chip)
  }

  #removeLast() {
    this.chipTargets.at(-1)?.remove()
    this.#changed()
  }

  // The chosen are not offered again.
  #dropChosen() {
    const chosen = new Set(this.chipTargets.map((chip) => chip.dataset.value))
    this.options.forEach((option) => { if (chosen.has(option.dataset.value)) option.remove() })
  }

  #highlight(index) {
    const options = this.options
    if (!options.length) return

    this.index = (index + options.length) % options.length
    options.forEach((option, position) => option.setAttribute("aria-selected", position === this.index))
    this.inputTarget.setAttribute("aria-activedescendant", this.current.id)
    this.current.scrollIntoView({ block: "nearest" })
  }

  #open(open) {
    this.listTarget.hidden = !open
    this.inputTarget.setAttribute("aria-expanded", open)
    if (!open) this.inputTarget.removeAttribute("aria-activedescendant")
  }

  // For who cannot see the list change; a refusal, which nothing else on the field shows, for everybody.
  #say(text, refused = false) {
    if (!this.hasStatusTarget) return

    this.refused = refused
    this.statusTarget.textContent = text ?? ""
    this.statusTarget.classList.toggle("sr-only", !refused)
  }

  #refuse(text) {
    this.#say(text, true)
    if (this.hasStatusTarget) this.statusTarget.scrollIntoView({ block: "nearest" })
  }

  // A form's "was it changed" reads the hidden fields; telling it keeps a chip added by a click as good as one typed.
  #changed() {
    this.element.dispatchEvent(new Event("change", { bubbles: true }))
  }
}
