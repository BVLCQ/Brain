import { Controller } from "@hotwired/stimulus"
import { keyboardOff, isTyping } from "helpers/keyboard_helpers"

// A list the keys walk (keyboard.md §3, Fizzy's navigable_list): j/k and ↓/↑ go to the next and previous item,
// ←/→ to the previous and next column of a board (a list of lists), ↵ opens the item and Space selects it. From
// a text field (the jump menu's), only the arrows and ↵ move it, so letters still type. Not on mobile (E-21).
export default class extends Controller {
  static targets = [ "item", "input", "start" ]
  static values = {
    selectionAttribute: { type: String, default: "aria-selected" },
    focusOnSelection: { type: Boolean, default: true },
    actionableItems: { type: Boolean, default: false },
    supportsHorizontalNavigation: { type: Boolean, default: true },
    supportsVerticalNavigation: { type: Boolean, default: true },
    hasNestedNavigation: { type: Boolean, default: false },
    preventHandledKeys: { type: Boolean, default: false },
    autoSelect: { type: Boolean, default: true },
    autoScroll: { type: Boolean, default: true }
  }

  static get shouldLoad() {
    return !keyboardOff()
  }

  // A board (a list of lists) listens for its keys itself: Stimulus hands a controller no event from inside a nested
  // controller of the same name, and the keys come from the focused card, inside its column's list. Its columns select
  // their first card, so they wait for the columns' own lists to connect, which Stimulus does after their parent's.
  connect() {
    if (this.hasNestedNavigationValue) this.element.addEventListener("keydown", this.#navigateBoard)
    document.addEventListener("turbo:morph", this.#reselect)

    if (this.autoSelectValue) this.hasNestedNavigationValue ? queueMicrotask(() => this.reset()) : this.reset()
  }

  disconnect() {
    this.element.removeEventListener("keydown", this.#navigateBoard)
    document.removeEventListener("turbo:morph", this.#reselect)
  }

  // Actions

  // A list starts on its first item, or on the one its page marks as the start: a filtered board's first column with
  // cards (the strip controller's start target), which the board has already scrolled to, or the item the page shows as
  // picked (a start target of the list's own).
  reset() {
    this.#setCurrentFrom(this.#startItem ?? this.#visibleItems[0])
  }

  navigate(event) {
    if (event.isComposing) return

    // The item that has the focus is the one he is on, however the focus came to it.
    if (event.target !== this.currentItem && this.itemTargets.includes(event.target)) {
      this.selectItem(event.target, true)
      this.reached = true
    }
    const handler = isTyping(event.target) ? this.#fieldKeyHandlers[event.key] : this.#keyHandlers[event.key]
    handler?.call(this, event)
  }

  select({ target }) {
    this.selectItem(target)
  }

  hoverSelect({ currentTarget }) {
    this.selectItem(currentTarget, true)
  }

  selectFirst() {
    this.#setCurrentFrom(this.#visibleItems[0])
  }

  // On a board, leaving a column clears its card, and the column's first card then takes the focus from the column.
  selectItem(item, skipFocus = false) {
    if (this.hasNestedNavigationValue && item !== this.currentItem) this.#nestedController?.clear()
    this.#clearSelection()
    item.setAttribute(this.selectionAttributeValue, "true")
    this.currentItem = item
    this.currentIndex = this.#visibleItems.indexOf(item)
    this.#refreshActiveDescendant()

    if (!skipFocus && this.focusOnSelectionValue) this.currentItem.focus({ preventScroll: true })
    if (this.hasNestedNavigationValue) this.#nestedController?.selectFirst()
  }

  clear() {
    this.#clearSelection()
    this.currentItem = null
  }

  // Private

  #navigateBoard = (event) => this.navigate(event)

  // A live refresh (E-13) keeps the selected item on its record, and may take it away (resolved from another session).
  // Then the item now in its place, or the last one, takes the selection, and the focus it left behind, without a scroll.
  #reselect = () => {
    if (!this.currentItem || this.currentItem.isConnected) return

    const items = this.#visibleItems
    const item = items[Math.min(this.currentIndex, items.length - 1)]
    const focusLost = !document.activeElement || document.activeElement === document.body

    this.reached = false
    item ? this.selectItem(item, !focusLost) : this.clear()
  }

  #setCurrentFrom(element) {
    const item = this.#visibleItems.find((candidate) => candidate.contains(element))

    if (item) {
      this.selectItem(item)
      if (this.autoScrollValue) item.scrollIntoView({ block: "nearest", inline: "nearest" })
    } else {
      this.#clearSelection()
      this.currentItem = null
    }
  }

  #clearSelection() {
    this.itemTargets.forEach((item) => item.removeAttribute(this.selectionAttributeValue))
  }

  #refreshActiveDescendant() {
    const id = this.currentItem?.id
    if (this.hasInputTarget && id) this.inputTarget.setAttribute("aria-activedescendant", id)
  }

  get #nestedController() {
    const nested = this.currentItem?.querySelector("[data-controller~=navigable-list]")
    return nested && this.application.getControllerForElementAndIdentifier(nested, "navigable-list")
  }

  #selectPrevious() {
    const index = this.#visibleItems.indexOf(this.currentItem)
    if (index > 0) this.#setCurrentFrom(this.#visibleItems[index - 1])
  }

  #selectNext() {
    const index = this.#visibleItems.indexOf(this.currentItem)
    if (index >= 0 && index < this.#visibleItems.length - 1) this.#setCurrentFrom(this.#visibleItems[index + 1])
  }

  #move(event, direction, axis) {
    if (event.shiftKey || event.metaKey || event.ctrlKey || event.altKey) return
    if (!(axis === "vertical" ? this.supportsVerticalNavigationValue : this.supportsHorizontalNavigationValue)) return

    direction === "next" ? this.#selectNext() : this.#selectPrevious()
    this.reached = true
    if (this.preventHandledKeysValue || isTyping(event.target)) event.preventDefault()
  }

  // An item whose first control acts (an extension's card: its switch) is pressed only once he has walked to it. The one that the page
  // selected by itself, as it was drawn or as another left the list, he did not choose.
  // A control that Tab reached, of an item or beside them, is pressed itself, as the browser does it.
  #open(event) {
    const control = event.target.closest("a, button, summary")
    if (control && this.element.contains(control) && !this.itemTargets.includes(control)) return

    if (this.actionableItemsValue && this.currentItem && !event.shiftKey) {
      const first = this.currentItem.matches("a, button") ? this.currentItem : this.currentItem.querySelector("a, button")
      event.preventDefault()
      if (first?.type !== "submit" || this.reached) first?.click()
    }
  }

  #toggle(event) {
    const toggle = this.actionableItemsValue && this.currentItem?.querySelector("input[type=checkbox]")

    if (toggle) {
      event.preventDefault()
      if (!toggle.disabled) {
        toggle.checked = !toggle.checked
        toggle.dispatchEvent(new Event("change", { bubbles: true }))
      }
    }
  }

  get #startItem() {
    return this.#visibleItems.find((item) => item.matches("[data-strip-target~=start]") || this.startTargets.includes(item))
  }

  get #visibleItems() {
    return this.itemTargets.filter((item) => item.checkVisibility() && !item.hidden)
  }

  #fieldKeyHandlers = {
    ArrowDown(event) { this.#move(event, "next", "vertical") },
    ArrowUp(event) { this.#move(event, "previous", "vertical") },
    Enter(event) { this.#open(event) }
  }

  #keyHandlers = {
    ...this.#fieldKeyHandlers,
    j(event) { this.#move(event, "next", "vertical") },
    k(event) { this.#move(event, "previous", "vertical") },
    ArrowRight(event) { this.#move(event, "next", "horizontal") },
    ArrowLeft(event) { this.#move(event, "previous", "horizontal") },
    " "(event) { this.#toggle(event) }
  }
}
