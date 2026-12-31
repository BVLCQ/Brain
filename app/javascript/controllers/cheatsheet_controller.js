import { Controller } from "@hotwired/stimulus"
import { acts, keyLabel, controlLabel } from "helpers/keyboard_helpers"

// `?` opens the keys of this page (keyboard.md §2, E-03; the owner's pick A of `atalhos`): a dialog over the page,
// the global keys in one column and this page's in the other. It reads the visible controls' aria-keyshortcuts each
// time it opens, so it lists exactly the keys the page has, and can never disagree with them.
export default class extends Controller {
  static targets = [ "dialog", "global", "page", "pageTitle", "pageEmpty", "listKeys", "row" ]

  open() {
    const controls = this.#controls

    this.globalTarget.replaceChildren(...controls.filter((control) => this.#isGlobal(control)).map((control) => this.#rowFor(control)))
    this.pageTarget.replaceChildren(...controls.filter((control) => !this.#isGlobal(control)).map((control) => this.#rowFor(control)))
    this.pageEmptyTarget.hidden = this.pageTarget.childElementCount > 0
    this.pageTitleTarget.textContent = document.querySelector("main h1")?.textContent.trim() || ""
    this.listKeysTarget.hidden = !document.querySelector("main [data-controller~=navigable-list]")

    this.dialogTarget.showModal()
  }

  close() {
    if (this.dialogTarget.open) this.dialogTarget.close()
  }

  // The sidebar's first (the areas, then Ir para…), then the page's, each in the order they sit on the page.
  get #controls() {
    const controls = [ ...document.querySelectorAll("[aria-keyshortcuts]") ]
      .filter((control) => !control.closest("dialog") && acts(control.getAttribute("aria-keyshortcuts")) && control.checkVisibility())

    return controls.sort((a, b) => !!b.closest("aside") - !!a.closest("aside"))
  }

  // The shell's own controls (the sidebar, the page header's Atividade and Atalhos) sit in [data-hotkeys=global].
  #isGlobal(control) {
    return !!control.closest("[data-hotkeys=global]")
  }

  #rowFor(control) {
    const row = this.rowTarget.content.firstElementChild.cloneNode(true)
    const shortcuts = control.getAttribute("aria-keyshortcuts")

    row.dataset.keyshortcuts = shortcuts
    row.querySelector("kbd").textContent = keyLabel(shortcuts)
    row.querySelector("[data-cheatsheet-label]").textContent = controlLabel(control)
    return row
  }
}
