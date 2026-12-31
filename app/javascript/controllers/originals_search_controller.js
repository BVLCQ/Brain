import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { isTyping } from "helpers/keyboard_helpers"

// "Todos os originais" (P3-17): what he types is asked of Brain as he stops, and only the frame of the filters and the list is drawn again,
// so the field keeps its words and the focus. One search is one step of the way back, however many times he stopped in the middle of it.
// `data-address` is the choice without the words, and `data-query` the words that the list was drawn with.
//
// A frame drawn again takes away what had the focus, and its new list would take it. So the control he was on has it again, by its id; a
// filter that opened gives it to its first option, and takes it back when it closes; Mostrar mais gives it to the first row it brought; and
// from the list, the list has it, as ever.
//
// A live refresh (E-13) is the page of the address, so its morph takes away what the frame was loading. Whatever he asked for and is not
// drawn yet, by typing, by a filter or by Mostrar mais, is then asked for again, as the same step of the way back.
const PAUSE = 250

const asksFor = (address) => {
  const { pathname, searchParams } = new URL(address, location.href)
  return `${pathname}?${searchParams}`
}

const wordsOf = (address) => new URL(address).searchParams.get("q") ?? ""

export default class extends Controller {
  static targets = [ "field", "said", "found", "unanswered" ]
  static values = { frame: String }

  // What he asked the frame for and is not drawn yet: its address, its kind of step, and for Mostrar mais how many rows there were.
  asking = null
  // Whether the list is without the words of the field because Brain did not answer.
  owes = false

  // The words went from the list by another way than the field: Limpar tudo.
  foundTargetConnected(found) {
    if (this.asking && asksFor(found.dataset.asked) === asksFor(this.asking.address)) {
      this.asking = null
      // The search is a step of the way back now, and what he goes on typing takes its place.
      if (document.activeElement === this.fieldTarget) this.searching = true
    }

    this.saidTarget.textContent = found.dataset.total
    if (document.activeElement !== this.fieldTarget) this.fieldTarget.value = found.dataset.query
    this.#carry()
  }

  disconnect() {
    clearTimeout(this.pause)
  }

  type(event) {
    if (event.isComposing) return

    this.#carry()
    clearTimeout(this.pause)
    this.pause = setTimeout(() => this.send(), PAUSE)
  }

  send() {
    clearTimeout(this.pause)
    if (!this.#differs) return

    // A filter still on its way goes along with the words. Another list starts again from its first rows.
    const address = this.#withWords(this.asking?.address ?? this.foundTarget.dataset.address)
    address.searchParams.delete("mostrar")
    this.#ask(address, this.searching || asksFor(address) === asksFor(location.href) ? "replace" : "advance")
  }

  // What the frame asks for has the words already, by a link or by send: nothing is left to wait for.
  asked({ target, currentTarget: frame, detail: { url } }) {
    if (target !== frame) return

    clearTimeout(this.pause)
    this.asking = { address: url.href, action: frame.delegate.action, shown: this.shown }
    this.shown = null
    this.owes = false
  }

  // Another page came (he has to sign in again): it is drawn as the page. From one that broke the list stays as it was.
  missing(event) {
    const { response, visit } = event.detail

    event.preventDefault()
    response.status < 500 ? visit(response) : this.#stay()
  }

  unanswered({ target, currentTarget: frame }) {
    if (target === frame) this.#stay()
  }

  rest() {
    this.send()
    this.searching = false
  }

  // Esc clears what was typed, and goes back from the page only with nothing left to clear.
  clear(event) {
    if (event.isComposing || !this.fieldTarget.value) return

    event.preventDefault()
    this.fieldTarget.value = ""
    this.send()
  }

  // A page was drawn, by a live refresh most often: with the links without the words that he is typing. What he asked for meanwhile is asked
  // again, and so is what Brain did not answer. The total is said again only if it is another. And should the list be of another address than
  // the page's, whatever drew it last, the address is right, with its words.
  refreshed() {
    this.#carry()
    if (this.saidTarget.textContent !== this.foundTarget.dataset.total) this.saidTarget.textContent = this.foundTarget.dataset.total

    if (asksFor(this.foundTarget.dataset.asked) !== asksFor(location.href)) {
      this.fieldTarget.value = wordsOf(location.href)
      Turbo.visit(location.href, { action: "replace" })
    } else if (this.asking && !this.#frame.src) {
      this.shown = this.asking.shown
      this.#ask(this.asking.address, this.asking.action)
    } else if (this.owes && !this.asking) {
      this.owes = false
      this.send()
    }
  }

  // The page he goes to, a document he pressed or Voltar, is newer than the list on its way or being drawn: Turbo tells the page of a frame's
  // step a moment after it is drawn, and that would end his visit. A live refresh is no such page ("replace"), nor is that step itself.
  // `data-asked` is the address that the list was drawn for. Voltar may be to that same one, while the next list is drawn.
  go({ detail: { action, url } }) {
    if (action === "replace" || (action === "advance" && asksFor(url) === asksFor(this.foundTarget.dataset.asked))) return

    // Without its address the frame gives up what it was loading.
    clearTimeout(this.pause)
    this.asking = null
    this.#frame.removeAttribute("src")
  }

  more() {
    this.shown = this.#rows(this.element).length
  }

  // Esc on the options closes them, and stays on the page.
  shut(event) {
    event.preventDefault()
    this.foundTarget.querySelector("a[aria-expanded=true]").click()
  }

  // From the field ↓ goes to the list, and from a filter j and k do too; inside it the keys are the list's own.
  walk(event) {
    if (event.defaultPrevented || event.isComposing || event.shiftKey || event.metaKey || event.ctrlKey || event.altKey) return
    if (event.target.closest("[data-originals]") || !(isTyping(event.target) ? [ "ArrowDown" ] : [ "ArrowDown", "ArrowUp", "j", "k" ]).includes(event.key)) return

    const rows = this.#rows(this.element), row = rows.find((it) => it.hasAttribute("data-selected")) ?? rows[0]
    if (!row) return

    event.preventDefault()
    row.focus()
  }

  hold({ detail: { newFrame } }) {
    const at = document.activeElement, rows = this.#rows(newFrame), next = rows[this.asking?.shown]
    const opened = newFrame.querySelector("[data-options]"), before = this.element.querySelector("[data-options]")
    this.place = null

    if (next) {
      next.setAttribute("data-navigable-list-target", "item start")
    } else if (opened && opened.dataset.options !== before?.dataset.options) {
      this.place = "[data-options] a"
    } else if (!opened && before?.contains(at)) {
      this.place = `#originals-filter-${before.dataset.options}`
    } else if (this.element.contains(at) && !at.closest("[data-originals]") && at.id) {
      this.place = `#${CSS.escape(at.id)}`
    }

    if (this.place) {
      const list = newFrame.querySelector("[data-originals]")
      for (const does of [ "focus-on-selection", "auto-scroll" ]) list?.setAttribute(`data-navigable-list-${does}-value`, "false")
    }
  }

  putBack() {
    if (!this.place || (document.activeElement && document.activeElement !== document.body)) return

    const place = this.element.querySelector(this.place) ?? this.element.querySelector("#originals-total")
    place?.focus({ preventScroll: true })
  }

  // Private

  // The words that the list does not have yet go along with the filter he presses.
  #carry() {
    for (const link of this.foundTarget.querySelectorAll("a[data-turbo-frame]:not([data-clears])")) link.href = this.#withWords(link.href).href
  }

  #ask(address, action) {
    Turbo.visit(address, { frame: this.frameValue, action })
  }

  #stay() {
    this.asking = null
    this.owes = true

    const toasts = document.getElementById("toasts")
    toasts.querySelector("[data-unanswered]")?.remove()
    toasts.append(this.unansweredTarget.content.cloneNode(true))
  }

  get #frame() {
    return document.getElementById(this.frameValue)
  }

  // From what he asked for last, drawn or not.
  get #differs() {
    return this.#typed !== (this.asking ? wordsOf(this.asking.address) : this.foundTarget.dataset.query)
  }

  get #typed() {
    return this.fieldTarget.value.trim().replace(/\s+/g, " ")
  }

  #withWords(address) {
    const url = new URL(address, location.href)
    this.#typed ? url.searchParams.set("q", this.#typed) : url.searchParams.delete("q")
    return url
  }

  #rows(scope) {
    return [ ...scope.querySelectorAll("[data-originals] [data-document]") ]
  }
}
