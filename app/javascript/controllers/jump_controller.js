import { Controller } from "@hotwired/stimulus"

// The jump menu (⌘K, E-04; the owner's pick B of `jump`): one ranked list of screens and records. Typing asks the
// server again (a GET into the results frame), as Fizzy's bar does; ↑↓ and ↵ come from the navigable list around it.
export default class extends Controller {
  static targets = [ "dialog", "input", "form" ]

  open() {
    if (this.inputTarget.value) {
      this.inputTarget.value = ""
      this.formTarget.requestSubmit()
    }

    this.dialogTarget.showModal()
    this.inputTarget.focus()
  }

  close() {
    if (this.dialogTarget.open) this.dialogTarget.close()
  }

  search() {
    clearTimeout(this.searchTimeout)
    this.searchTimeout = setTimeout(() => this.formTarget.requestSubmit(), 150)
  }

  disconnect() {
    clearTimeout(this.searchTimeout)
  }
}
