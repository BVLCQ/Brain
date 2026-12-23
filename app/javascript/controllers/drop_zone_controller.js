import { Controller } from "@hotwired/stimulus"

// The drop zone (E-16, P3-12, P3-12c): the paths of files and folders on this machine, one per line, and the owner's
// choice, Copiar or Mover, which is where the form posts. The form sends one field per line, each exactly as it was typed,
// spaces and all, because a space can be part of a name; only a blank line is dropped. The text and the choice stay (the
// zone is data-turbo-permanent), and each press sends what they say then.
export default class extends Controller {
  static targets = [ "mode", "paths" ]

  // ⌘↵ (Ctrl+↵) submits any form (keyboard.md); ↵ alone starts the next path's line.
  send(event) {
    if (event.isComposing) return

    event.preventDefault()
    this.pathsTarget.form.requestSubmit()
  }

  fill({ target: form }) {
    form.action = this.modeTargets.find((mode) => mode.checked).dataset.url
    form.querySelectorAll("input[data-path]").forEach((field) => field.remove())

    const lines = this.pathsTarget.value.split("\n").filter((line) => line.trim().length > 0)
    for (const path of lines.length > 0 ? lines : [ "" ]) {
      const field = document.createElement("input")
      field.type = "hidden"
      field.name = "document[paths][]"
      field.value = path
      field.dataset.path = ""
      form.appendChild(field)
    }
  }
}
