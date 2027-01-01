import { Controller } from "@hotwired/stimulus"
import { cameFrom, startingField } from "helpers/focus_helpers"
import { keyboardOff } from "helpers/keyboard_helpers"
import { onceRead, pressedByKey } from "helpers/reading_helpers"

// A dialog the server opens over its page (Configurações › Extensões: what turning an extension on or off does). It is
// modal as soon as it is on the page, so only its own controls take keys (keyboard.md §4). Esc presses its visible
// Cancelar, which goes back to the page underneath, and ⌘↵ (Ctrl+↵) its visible submit button even from one of its
// fields, where keys otherwise stay with the field (keyboard.md §4's exceptions). It closes before Turbo caches the
// page, so a visit back opens it again from the server's answer. A form's opens on its first field, and never on a combobox,
// whose list would open with it. Left alone, the browser picks the ✕, where ↵ throws the form away. The ↵ that opened it, held or
// pressed again, sends nothing: in a field it counts once he has done anything else there. A gate opens on the reason it asks for, when all
// of it is in view, else on no field, and never on the button that approves. One that comes back refused opens on what is wrong.
// Given up, a form leads to the page he opened it from, as he had it (a filtered board, another tab), and not to the one the server drew under it.
//
// Every dialog but a form's is a gate: it asks for a yes to what it shows. No key gives that yes until the dialog has been drawn for a
// second (reading_helpers), whatever the key: ⌘↵, a gate's `a`, ↵ or Space on the button, ↵ in its field. ⌘↵ sends the form that opened it, so the
// second of two quick presses would approve what nobody read (keyboard.md §1). One too early does nothing, and he presses again; one still held never counts (pressOnceWhileHeld). The
// mouse, which has to find the button, does not wait.
export default class extends Controller {
  static targets = [ "dismiss", "leave", "submit" ]
  static values = { form: Boolean }

  connect() {
    this.drawn()
    if (this.element.open) return

    this.element.showModal()
    if (!keyboardOff()) this.#begin(startingField(this.element))
  }

  disconnect() {
    this.#stopReading()
  }

  // Drawn now, or again with something else in it: a save that was refused puts back the links the server sent. The second counts from the
  // paint, which waits until the page is in sight.
  drawn() {
    this.#stopReading()
    if (this.formValue) {
      this.#leadBack()
      return this.#showRefusal()
    }

    this.element.removeAttribute("data-dialog-read")
    this.giveUp = onceRead(() => this.element.setAttribute("data-dialog-read", ""))
  }

  hold(event) {
    if (this.formValue || !pressedByKey(event) || this.element.hasAttribute("data-dialog-read")) return
    if (event.target.closest("button, input")?.type !== "submit") return

    event.preventDefault()
    event.stopImmediatePropagation()
  }

  cancel(event) {
    event.preventDefault()
    this.dismissTarget.click()
  }

  // Any key, press or text (dictated or pasted, it comes with no key) but a bare ↵ is his; ⌘↵ and the button always send.
  settle(event) {
    if (event.key !== "Enter") this.settled = true
    else if (!this.settled && !event.metaKey && !event.ctrlKey && event.target.matches("input, select")) event.preventDefault()
  }

  submit(event) {
    if (this.hasSubmitTarget && !event.defaultPrevented) {
      event.preventDefault()
      this.submitTarget.click()
    }
  }

  close() {
    this.element.close()
  }

  #stopReading() {
    this.giveUp?.()
  }

  #leadBack() {
    const from = cameFrom()
    if (from) [ ...this.dismissTargets, ...this.leaveTargets ].forEach((link) => { link.href = from })
  }

  // The press of a button at the foot of a tall form leaves it scrolled down, and the refusal of the whole form is written at its top.
  #showRefusal() {
    this.element.querySelector("[data-form-error]")?.scrollIntoView({ block: "center" })
  }

  // After what is written there, where he goes on: the browser puts the caret before it.
  #begin(field) {
    field?.focus()
    if (field?.matches("input[type=text], textarea")) field.setSelectionRange(field.value.length, field.value.length)
  }
}
