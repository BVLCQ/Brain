import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { moveTo, pageAnswerUnderWay, shownAt, stayAt } from "helpers/turbo_helpers"

// A list whose items open in their own place (P7-01g), in a Turbo frame: an item's link loads the frame at the item's address, and the page's
// address follows. The answer is morphed into the frame, so the item he pressed keeps the focus and its place in the window, whatever closed
// above it, and the rest of the page is not touched. A press that is no item's (the pager's) brings other items: the frame is drawn anew,
// from its top. Voltar and Avançar between these addresses load the frame too.
//
// What he half wrote in the form beside the list stays, whatever draws the page: an answer that was under way when the address moved is about
// the address before, so it is drawn around the list, which is asked for again; any other page takes the form along (unanswered_form).
// `page` is what tells this place from every other, and `answer` the address a frame is the answer to: the one he asked for next may be on
// the frame already when an answer is drawn.
const RECORD = /^\/[^/]+-\d+$/

// What an address asks Brain for: with no anchor, which Brain never hears of, and in one spelling, since Turbo writes a query its own way.
const asksFor = (address) => {
  const { origin, pathname, searchParams } = new URL(address)
  return `${origin}${pathname}?${searchParams}`
}

export default class extends Controller {
  static targets = [ "unanswered" ]
  static values = { page: String, answer: String }

  // What he asked the frame for and is not drawn yet: its address, the item to hold in place, and in Voltar where he was. `next` is the same
  // of the load about to start, but for the address, which the load says.
  asked = null
  next = null
  // Whether the address moved while an answer for the page was under way.
  ahead = false

  // An address opens an item directly, and it may be far down the list.
  connect() {
    this.#openItem?.scrollIntoView({ block: "nearest" })
  }

  press({ target }) {
    this.next = { item: target.closest("[data-card]")?.id }
  }

  // He asked for it once the frame loads it, and not at the click: one that opens a tab, or that something took, asks nothing of this page.
  load({ target, detail }) {
    if (target === this.element) this.asked = { ...this.next, address: detail.url }
  }

  draw({ target, detail }) {
    if (target !== this.element) return

    const { render } = detail
    detail.render = (frame, fresh) => {
      if (!this.#awaits(new URL(fresh.dataset.inPlaceAnswerValue, location.href))) return

      const { address, item: id } = this.asked, item = id && document.getElementById(id)
      this.asked = null
      item ? this.#morph(frame, fresh, item) : this.#renew(frame, fresh, render)
      // With the drawing, and not at turbo:frame-render, two repaints later: a press of what opened says where he made it by the address.
      this.#arrive(address)
    }
  }

  // The answer is another page (the area went off, or he has to sign in again): it is drawn as the page. One that broke is not.
  leave(event) {
    if (event.target !== this.element) return

    const { response, visit } = event.detail
    event.preventDefault()
    if (response.redirected ? !this.asked : !this.#awaits(response.url)) return

    response.status < 500 ? visit(response) : this.#stay()
  }

  unanswered({ target, detail: { request } }) {
    if (target === this.element && this.#awaits(request.url)) this.#stay()
  }

  // Turbo would visit the address, and draw the page whole.
  travel(event) {
    const { address } = event.detail, from = shownAt()

    if (this.#isHere(from) && this.#isHere(address) && this.#template(from) === this.#template(address)) {
      event.preventDefault()
      this.ahead ||= pageAnswerUnderWay()
      this.#ask({ address, item: this.#openItem?.id ?? `record-${address.pathname.split("/").at(-1)}`, from: this.asked?.from ?? from })
    }
  }

  // The page is about to be drawn.
  redraw({ detail }) {
    const fresh = detail.newBody.querySelector("[data-in-place-page-value]"), { render } = detail
    if (fresh?.dataset.inPlacePageValue !== this.pageValue) return

    if (this.ahead) {
      detail.renderMethod = "morph"
      detail.render = (body, newBody) => this.#drawAround(body, newBody, fresh)
    } else if (detail.renderMethod === "morph") {
      detail.render = async (body, newBody) => {
        await render(body, newBody)
        // The morph takes the frame's address away, and with it what was loading.
        if (this.asked) this.#ask(this.asked)
      }
    }
  }

  // A page he goes to is newer than where this one is, and what the frame was loading is no longer asked for: it would put its address on
  // that page, and the copy the browser keeps of this one would load it again, or say for ever that it is loading. A live refresh, and the
  // answer of a press, take the place of this one ("replace").
  go({ detail: { action } }) {
    if (action === "replace") return

    this.ahead = false
    this.asked = null
    for (const loading of [ "src", "busy", "aria-busy" ]) this.element.removeAttribute(loading)
  }

  // Private

  // Whether an answer is to the last thing he asked. Turbo asks for a link as the pointer comes over it, and a load that took that answer goes
  // on to its end when another takes its place, or when he leaves.
  #awaits(address) {
    return Boolean(this.asked) && asksFor(this.asked.address) === asksFor(address)
  }

  #ask({ address, ...next }) {
    this.next = next
    this.element.src = address.href
  }

  #arrive(address) {
    if (asksFor(address) === asksFor(shownAt())) return

    this.ahead ||= pageAnswerUnderWay()
    moveTo(address)
  }

  #stay() {
    if (this.asked?.from) stayAt(this.asked.from)
    this.asked = null

    const toasts = document.getElementById("toasts")
    toasts.querySelector("[data-unanswered]")?.remove()
    toasts.append(this.unansweredTarget.content.cloneNode(true))
  }

  #drawAround(body, newBody, fresh) {
    const address = shownAt()

    this.ahead = false
    fresh.replaceWith(this.element.cloneNode(true))
    Turbo.morphBodyElements(body, newBody)
    stayAt(address)
    this.#ask(this.asked ?? { address, item: this.#openItem?.id })
  }

  #morph(frame, fresh, item) {
    const { top } = item.getBoundingClientRect()

    Turbo.morphTurboFrameElements(frame, fresh)
    // The lists of the page bind again at the end of a morph, which Turbo tells of the page's alone.
    document.dispatchEvent(new Event("turbo:morph"))

    if (item.isConnected) {
      window.scrollBy({ top: item.getBoundingClientRect().top - top, behavior: "instant" })
      this.#select(item)
    }
  }

  #renew(frame, fresh, render) {
    render(frame, fresh)
    frame.scrollIntoView({ block: "start", behavior: "instant" })
    this.#openItem?.scrollIntoView({ block: "nearest", behavior: "instant" })
    if (document.activeElement === document.body) frame.focus({ preventScroll: true })
  }

  // The item he pressed takes the keys too, and a control of it that has the focus keeps it.
  #select(item) {
    const focused = document.activeElement

    this.dispatch("opened", { target: item })
    if (item.contains(focused)) focused.focus({ preventScroll: true })
  }

  // An address of this place: the list, a page of it, or an item. A command's form is at another.
  #isHere(address) {
    const here = new URL(this.pageValue, location.href), rest = address.pathname.slice(here.pathname.length)

    return address.pathname.startsWith(here.pathname) && (rest === "" || RECORD.test(rest)) &&
      address.searchParams.get("coluna") === here.searchParams.get("coluna")
  }

  // The template to export is chosen beside the list, and no frame draws it.
  #template(address) {
    return address.searchParams.get("modelo") ?? "0"
  }

  get #openItem() {
    return this.element.querySelector("[data-card][aria-current=true]")
  }
}
