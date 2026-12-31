import { Controller } from "@hotwired/stimulus"
import { holdsUnsaved } from "helpers/field_helpers"
import { openDrawer, openModal } from "helpers/keyboard_helpers"
import { wayBack } from "helpers/way_back_helper"

// How far down the menu was, from one section to the next: each is a page of its own, and brings the menu anew.
let scrolled = 0
addEventListener("turbo:load", () => { if (!document.getElementById("settings-menu")) scrolled = 0 })

// Configurações' menu, in the place of the areas (P-28). "<" goes to the page he was on before (way_back_helper), and says which; the
// server, which cannot know it, sends it to Início. The menu stays where he had it as he walks the sections, with the current one in sight.
export default class extends Controller {
  static targets = [ "bar", "back", "unsaved" ]
  static values = { back: String }

  connect() {
    this.menu = this.element.closest(".drawer-side")
    this.menu.scrollTop = scrolled
    this.#showCurrent()
    this.menu.addEventListener("scroll", this.#noteScroll)
  }

  disconnect() {
    this.menu.removeEventListener("scroll", this.#noteScroll)
  }

  backTargetConnected() {
    this.pointBack()
  }

  // Again after a morph, which gives the link what the server says of it.
  pointBack() {
    const page = wayBack()
    if (!page) return

    const words = this.backValue.replace("{page}", () => page.name)
    this.backTarget.setAttribute("href", page.address)
    this.backTarget.setAttribute("aria-label", words)
    this.backTarget.setAttribute("title", words)
  }

  // A box opened from a button of the page (Memória's Trocar) is nearer than "<": Esc closes it, and the next one goes back.
  closeBox(event) {
    const box = !openModal() && !openDrawer() && document.querySelector("main details.dropdown[open]")
    if (!box) return

    event.preventDefault()
    box.open = false
    box.querySelector("summary").focus()
  }

  // Esc is near many other presses, and what is not saved has no copy: the key does not leave it, and says so. "<" by the mouse does. What it says
  // is of this moment, so the next page drawn takes it away.
  holdBack(event) {
    if (!holdsUnsaved(document.querySelector("main"))) return

    event.preventDefault()
    const toasts = document.getElementById("toasts")
    toasts.querySelector("[data-held-back]")?.remove()
    toasts.append(this.unsavedTarget.content.cloneNode(true))
  }

  // Private

  #noteScroll = () => { scrolled = this.menu.scrollTop }

  // By hand: scrollIntoView would move the page too. "<" and its title stay at the top, over what scrolls under them.
  #showCurrent() {
    const current = this.element.querySelector("[aria-current=page]")?.getBoundingClientRect()
    if (!current) return

    const { top: edge, bottom } = this.menu.getBoundingClientRect(), top = edge + this.barTarget.offsetHeight
    if (current.top < top) this.menu.scrollTop -= top - current.top
    if (current.bottom > bottom) this.menu.scrollTop += current.bottom - bottom
  }
}
