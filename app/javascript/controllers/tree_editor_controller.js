import { Controller } from "@hotwired/stimulus"

// The setup's tree of goals, projects and deliverables (Objetivos e projetos): its buttons add a line and take one away, and the
// server alone reads what the lines say. What he typed stays in this tab until the tree is made, so leaving the step and
// coming back finds it; a page that comes back refused, or with a draft he accepted, already has it.
const KEPT = "brain-setup-tree"
// A new line of each level: a goal with a project and a deliverable, a project with a deliverable.
const BLANK = { goals: { projects: [ { deliverables: [ {} ] } ] }, projects: { deliverables: [ {} ] }, deliverables: {} }

export default class extends Controller {
  static targets = [ "goals", "template", "alert" ]
  static values = { refused: Boolean }

  connect() {
    if (this.refusedValue) {
      this.keep()
      this.element.querySelector("[aria-invalid], [role=alert], [role=status]")?.focus()
    } else {
      this.#restore()
    }
  }

  // Adds a line of the button's level to the list it stands under, and goes to it.
  add({ currentTarget }) {
    const list = currentTarget.dataset.level === "goals" ? this.goalsTarget : currentTarget.previousElementSibling
    this.#titleOf(this.#addTo(list, BLANK[list.dataset.lines])).focus()
    this.keep()
  }

  // Takes the line away with what is under it, and goes to the one before it, or to the button that adds another.
  remove({ currentTarget }) {
    const line = currentTarget.closest("[data-line]")
    const { previousElementSibling: before, parentElement: list } = line

    line.remove()
    before ? this.#titleOf(before).focus() : this.element.querySelector(`[data-name="${list.closest("[data-line]")?.dataset.name}"] > button, [data-level=goals]`)?.focus()
    this.keep()
  }

  // ↵ in a field presses the button that adds a line under it, and in a deliverable's, the one that adds its next.
  under(event) {
    if (event.isComposing || !event.target.matches("input[data-field]")) return

    event.preventDefault()
    const line = event.target.closest("[data-line]")
    const parent = line.dataset.line === "deliverables" ? line.parentElement.closest("[data-line]") : line
    parent.querySelector(":scope > button").click()
  }

  // ⌘↵ presses Continuar from a field too (keyboard.md §4).
  onward(event) {
    if (event.isComposing) return

    event.preventDefault()
    document.querySelector("[data-tree-onward]").click()
  }

  // He is changing a field, so what was wrong with it goes, with its message.
  right({ target: field }) {
    if (!field.hasAttribute("aria-invalid")) return

    const messages = document.getElementById(field.getAttribute("aria-describedby"))
    messages?.querySelector(`[data-error="${field.dataset.field}"]`)?.remove()
    if (messages && !messages.children.length) messages.remove()
    field.classList.remove("input-error")
    field.removeAttribute("aria-invalid")
    field.removeAttribute("aria-describedby")
  }

  keep() {
    const goals = this.#read(this.goalsTarget)
    goals.some((goal) => this.#filled(goal)) ? sessionStorage.setItem(KEPT, JSON.stringify(goals)) : sessionStorage.removeItem(KEPT)
  }

  // The lines a draft he accepts will join are on their way: what he typed now would be replaced with them.
  sending({ detail: { formSubmission: { submitter } } }) {
    if (submitter?.hasAttribute("formaction") && submitter.form === this.#form) this.element.inert = true
  }

  // The tree is made: the editor starts again. The form also carries his lines to a draft he accepts (its button's own
  // address), which makes nothing: his lines stay, a refusal included.
  sent({ target, detail: { success, fetchResponse, formSubmission } }) {
    this.element.inert = false
    if (formSubmission.submitter?.hasAttribute("formaction") || !success || !fetchResponse?.redirected || target.getAttribute("action") !== this.#form.getAttribute("action")) return

    this.refusedValue = false
    this.alertTargets.forEach((alert) => alert.remove())
    this.#draw([ BLANK.goals ])
    this.keep()
  }

  // Private

  #restore() {
    const kept = sessionStorage.getItem(KEPT)
    if (!kept) return

    this.#draw(JSON.parse(kept))
    // What he left here is in sight again, unless he is on another way.
    if (!document.querySelector("#setup-ways :checked")) document.getElementById("way-mao").checked = true
  }

  #draw(goals) {
    this.goalsTarget.replaceChildren()
    goals.forEach((goal) => this.#addTo(this.goalsTarget, goal))
  }

  #addTo(list, given) {
    const level = list.dataset.lines
    const parent = list.closest("[data-line]")?.dataset.name ?? "tree"
    this.added = (this.added ?? 0) + 1

    const line = this.templateTargets.find((template) => template.dataset.level === level).content.firstElementChild.cloneNode(true)
    this.#name(line, `${parent}[${level}][n${this.added}]`)
    list.append(line)

    this.#fieldsOf(line).forEach((field) => { field.value = given[field.dataset.field] ?? "" })
    const lines = line.querySelector(":scope > [data-lines]")
    if (lines) given[lines.dataset.lines].forEach((child) => this.#addTo(lines, child))
    return line
  }

  #name(line, name) {
    line.dataset.name = name
    line.querySelectorAll("[name]").forEach((field) => { field.name = field.name.replace("__LINE__", name) })
  }

  #read(list) {
    return [ ...list.children ].map((line) => {
      const read = Object.fromEntries(this.#fieldsOf(line).map((field) => [ field.dataset.field, field.value ]))
      const lines = line.querySelector(":scope > [data-lines]")
      return lines ? { ...read, [lines.dataset.lines]: this.#read(lines) } : read
    })
  }

  #filled(line) {
    return Object.values(line).some((value) => Array.isArray(value) ? value.some((child) => this.#filled(child)) : value.trim())
  }

  #fieldsOf(line) {
    return [ ...line.querySelectorAll("[data-field]") ].filter((field) => field.closest("[data-line]") === line)
  }

  #titleOf(line) {
    return line.querySelector("[data-field=title]")
  }

  get #form() {
    return this.goalsTarget.closest("form")
  }
}
