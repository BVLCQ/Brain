import { Controller } from "@hotwired/stimulus"
import { formSubmissionUnderWay } from "helpers/turbo_helpers"

// The drop zone (E-16, P3-12, P3-12c, P3-12d), which has two forms.
//
// The files: he chooses them in the system's window, or drops them on the box, and they go at once, as copies. A browser gives what is in
// a file, its name and its day, never its place. What cannot go is said here before anything is sent: too many, too much, or a folder,
// which comes as a file nobody can read.
//
// The paths of files and folders on this machine, one per line, and the owner's choice, Copiar or Mover, which is where the form posts. It
// sends one field per line, each exactly as it was typed, spaces and all, because a space can be part of a name; only a blank line is
// dropped. The text and the choice stay (the zone is data-turbo-permanent), and each press sends what they say then.
export default class extends Controller {
  static targets = [ "mode", "paths", "files", "sending", "refusal" ]
  static classes = [ "over" ]
  static values = { maxFiles: Number, maxBytes: Number, noFiles: String, sending: String, tooManyFiles: String, tooManyBytes: String, folders: String, wait: String, unanswered: String }

  // The files

  choose() {
    this.filesTarget.value = ""
    this.filesTarget.click()
  }

  chosen() {
    this.#bring([ ...this.filesTarget.files ])
  }

  over(event) {
    if (!this.#hasFiles(event)) return

    event.preventDefault()
    event.dataTransfer.dropEffect = "copy"
    this.element.classList.add(...this.overClasses)
  }

  // Going from one part of the box to another leaves nothing.
  leave({ relatedTarget }) {
    if (!this.element.contains(relatedTarget)) this.#rest()
  }

  drop(event) {
    if (!this.#hasFiles(event)) return

    event.preventDefault()
    this.#rest()
    const items = [ ...event.dataTransfer.items ].filter(({ kind }) => kind === "file")
      .map((item) => ({ file: item.getAsFile(), folder: item.webkitGetAsEntry()?.isDirectory })).filter(({ file }) => file)

    this.#bring(items.filter(({ folder }) => !folder).map(({ file }) => file), items.filter(({ folder }) => folder).map(({ file }) => file.name))
  }

  // Turbo ends a submit that got no page with no redirect. Whether the files came in is not known here.
  sent({ detail: { success } }) {
    this.sendingTarget.textContent = ""
    this.filesTarget.value = ""
    if (!success) this.#refuse(this.unansweredValue)
  }

  // What was said of one send is no part of the page he comes back to.
  forget() {
    this.sendingTarget.textContent = ""
    this.refusalTarget.hidden = true
  }

  // The paths

  // ⌘↵ (Ctrl+↵) submits any form (keyboard.md); ↵ alone starts the next path's line.
  send(event) {
    if (event.isComposing) return

    event.preventDefault()
    this.pathsTarget.form.requestSubmit()
  }

  // A second submit would end the files' on its way.
  fill(event) {
    if (this.sendingTarget.textContent) {
      event.preventDefault()
      return this.#refuse(this.waitValue)
    }

    const form = event.target
    this.refusalTarget.hidden = true
    form.action = this.modeTargets.find((mode) => mode.checked).dataset.url
    form.querySelectorAll("input[data-path]").forEach((field) => field.remove())

    const lines = this.pathsTarget.value.split("\n").filter((line) => line.trim().length > 0)
    for (const path of lines.length > 0 ? lines : [ "" ]) this.#addField(form, "document[paths][]", path).dataset.path = ""
  }

  // Private

  #bring(files, folders = []) {
    this.refusalTarget.hidden = true

    if (formSubmissionUnderWay()) return this.#refuse(this.waitValue)
    if (files.length + folders.length === 0) return this.#refuse(this.noFilesValue)
    if (files.length > this.maxFilesValue) return this.#refuse(this.tooManyFilesValue)
    if (files.reduce((sum, { size }) => sum + size, 0) > this.maxBytesValue) return this.#refuse(this.tooManyBytesValue)

    if (folders.length > 0) this.#refuse(this.foldersValue.replace("%{names}", () => folders.join(", ")))
    if (files.length > 0) this.#submit(files)
  }

  #submit(files) {
    const form = this.filesTarget.form, given = new DataTransfer()
    files.forEach((file) => given.items.add(file))
    this.filesTarget.files = given.files

    form.querySelectorAll("input[data-modified]").forEach((field) => field.remove())
    files.forEach(({ lastModified }) => { this.#addField(form, "document[modified][]", lastModified).dataset.modified = "" })
    this.sendingTarget.textContent = this.sendingValue
    form.requestSubmit()
  }

  #addField(form, name, value) {
    const field = Object.assign(document.createElement("input"), { type: "hidden", name, value })
    form.append(field)
    return field
  }

  #refuse(words) {
    this.refusalTarget.textContent = words
    this.refusalTarget.hidden = false
  }

  #rest() {
    this.element.classList.remove(...this.overClasses)
  }

  #hasFiles({ dataTransfer }) {
    return dataTransfer?.types.includes("Files")
  }
}
