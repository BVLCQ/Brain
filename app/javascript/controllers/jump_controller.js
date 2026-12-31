import { Controller } from "@hotwired/stimulus"
import { shellMenuOverlays } from "helpers/keyboard_helpers"

// The jump menu (⌘K, E-04; the owner's pick B of `jump`): one ranked list of screens and records. Typing asks the
// server again (a GET into the results frame), as Fizzy's bar does; ↑↓ and ↵ come from the navigable list around it.
export default class extends Controller {
  static targets = [ "dialog", "input", "form", "status" ]

  open() {
    this.#closeOverlayingMenu()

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

  // That nothing was found, for who does not see the list.
  say({ target }) {
    this.statusTarget.textContent = target.querySelector("[data-jump-nothing]")?.textContent ?? ""
  }

  disconnect() {
    clearTimeout(this.searchTimeout)
  }

  // Below 900 px Ir para… lives in the drawer. Leaving the drawer open would cover the jump dialog and the ask panel
  // that follows it (issue 333). Past 900 px the sidebar sits beside the page, so the menu stays as it is.
  #closeOverlayingMenu() {
    const checkbox = document.getElementById("shell-menu")
    if (!checkbox || !shellMenuOverlays(checkbox)) return

    const menu = document.querySelector("[data-controller~='shell-menu']")
    this.application.getControllerForElementAndIdentifier(menu, "shell-menu")?.close()
  }
}
