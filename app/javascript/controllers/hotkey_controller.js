import { Controller } from "@hotwired/stimulus"
import { keyboardOff, leavesEmptySearch, openActivity, openModal, openDrawer, isTyping } from "helpers/keyboard_helpers"

const WALKED = "[data-navigable-list-target~=item]", ITEM = `${WALKED}, [data-hotkey-item]:not(:has(> [aria-current]))`

// A key presses a visible control (keyboard.md §1, E-02): Fizzy's hotkey controller. Brain also ignores IME
// composition, selects and contenteditable, and a control behind an open dialog (the dialog owns the keys while it is
// open). Esc closes an open drawer, when no dialog is over it, and does nothing else, so a control that Esc presses
// (Voltar) waits for the next one. Under the activity drawer the page's controls take no key either: he does not see what they are about.
// A held key presses once (keyboard.md §1): the repeats the keyboard sends are swallowed, so nothing acts on what the owner has
// not read yet. What only moves the selection (j/k, navigable_list) goes on repeating.
// `hotkey:press` comes before the press, and who listens may prevent it: the key is held back, and the mouse is not.
// No keys on mobile (E-21): the control stays, the key goes.
export default class extends Controller {
  static get shouldLoad() {
    return !keyboardOff()
  }

  click(event) {
    if (this.#isClickable && !this.#shouldIgnore(event)) {
      event.preventDefault()
      if (!event.repeat && !this.dispatch("press").defaultPrevented) this.element.click()
    }
  }

  focus(event) {
    if (this.#isClickable && !this.#shouldIgnore(event)) {
      event.preventDefault()
      this.element.focus()
    }
  }

  #shouldIgnore(event) {
    return event.defaultPrevented || event.isComposing || (isTyping(event.target) && !leavesEmptySearch(event)) || this.#covered || this.#closesDrawer(event) ||
      this.#outsideSelection || this.#onAnotherItem(event.target)
  }

  // A control inside an item of a list the keys walk answers only while that item is the selected one: j/k move the
  // selection, and a key never acts on an item the owner moved away from (Revisão's open item, P3-08). So does a control beside the list
  // that is about one of its items, which it names (`hotkey_about`: Foco's picked block, the open decision).
  get #outsideSelection() {
    const item = this.#item
    return item?.matches(WALKED) && item.getAttribute("aria-selected") !== "true" && item.getAttribute("data-selected") !== "true"
  }

  // Nor does it answer a key that comes from inside another item: Tab or the mouse took him to that one's box, link or button, and the
  // selection stayed behind. A card inside its column is not another item. A list that no key walks marks its rows (`data-hotkey-item`:
  // the projects of Planejamento, the agents, the doors), the controls of the open one name it, and the row shown as open is no other: from
  // the open project, the open deliverable's keys act.
  #onAnotherItem(target) {
    const item = this.#item, at = target.closest?.(ITEM)
    return item && at && !item.contains(at) && !at.contains(item)
  }

  get #item() {
    return this.element.closest(ITEM) ?? document.getElementById(this.element.dataset.hotkeyAbout)
  }

  #closesDrawer(event) {
    return event.key === "Escape" && !openModal() && openDrawer()
  }

  // The toasts lie over the drawer, so ⌘Z goes on pressing what he sees, and ⌘K opens the jump menu over it, which is about no part of the page.
  get #covered() {
    const dialog = openModal(), over = dialog ?? openActivity()
    return over && !over.contains(this.element) && (dialog || !this.element.closest("#toasts, [data-action~='jump#open']"))
  }

  // Nor does a control folded away in a closed <details>: only its summary is on the page.
  get #isClickable() {
    // A disabled control is no control (the Sondar press while a probe run is unfinished): the key does nothing.
    return !this.element.disabled && this.element.getAttribute("aria-disabled") !== "true" &&
      getComputedStyle(this.element).pointerEvents !== "none" && !this.element.closest("details:not([open]) > :not(summary)")
  }
}
