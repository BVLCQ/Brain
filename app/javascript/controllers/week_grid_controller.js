import { Controller } from "@hotwired/stimulus"

const QUARTER = 15
const ROWS_AN_HOUR = 60 / QUARTER
// Closer than this to where it was pressed, it is a click, which picks the block.
const SLACK = 4

// The focus week (P-12, as on Google Calendar): the mouse drags a block to another day or time, and its top or bottom edge
// makes it longer or shorter, a quarter of an hour at a time. A drop posts the grid's own form, the same command as Ajustar's,
// and decides nothing: the page that comes back is the plan, or the refusal beside the form with the block where it was. A
// finger scrolls the week, so on a phone Ajustar is the way.
//
// The page may be drawn again while he holds a block (another plan was worked out): the drop is still about the plan and the block
// he took hold of, so Brain refuses it as out of date instead of moving the block that has that number now.
export default class extends Controller {
  static targets = [ "block", "column", "form" ]
  static values = { hours: Array, days: Array }

  connect() {
    this.element.addEventListener("pointerdown", this.#press)
    this.element.addEventListener("click", this.#swallow, true)
  }

  disconnect() {
    this.element.removeEventListener("pointerdown", this.#press)
    this.element.removeEventListener("click", this.#swallow, true)
    this.#release()
  }

  // No answer came (Brain is down): the block goes back. Any answer is a page, which draws the week again.
  answered({ detail: { success, fetchResponse } }) {
    if (!success && !fetchResponse) this.#putBack()
  }

  #press = (event) => {
    const block = this.blockTargets.find((candidate) => candidate.contains(event.target))
    if (!block || event.button !== 0 || event.pointerType === "touch") return

    const { day, from, to } = block.dataset
    const at = { day: Number(day), from: Number(from), to: Number(to) }
    this.drag = { block, at, of: this.#held(block), days: this.daysValue, edge: event.target.closest("[data-edge]")?.dataset.edge, x: event.clientX, y: event.clientY,
      held: this.#rowsTo(event.clientY) - this.#rowOf(at.from) }
    addEventListener("pointermove", this.#move)
    addEventListener("pointerup", this.#drop)
    addEventListener("pointercancel", this.#cancel)
  }

  #move = (event) => {
    const { drag } = this
    if (!drag.to && Math.abs(event.clientX - drag.x) + Math.abs(event.clientY - drag.y) < SLACK) return

    event.preventDefault()
    drag.to = this.#placeAt(event)
    this.#show(drag.to)
  }

  #drop = () => {
    const { at, of, days, to } = this.drag
    this.#release()
    if (!to) return

    this.swallowing = true
    setTimeout(() => { this.swallowing = false })
    if (to.day === at.day && to.from === at.from && to.to === at.to) return this.#putBack()

    const fields = this.formTarget.elements
    Object.entries(of).forEach(([ name, value ]) => { fields[name].value = value })
    fields.day.value = days[to.day]
    fields.start.value = this.#time(to.from)
    fields.end.value = this.#time(to.to)
    this.formTarget.requestSubmit()
  }

  #cancel = () => {
    this.#release()
    this.#putBack()
  }

  // The click a browser sends after a drag would pick the block.
  #swallow = (event) => {
    if (!this.swallowing) return

    event.preventDefault()
    event.stopPropagation()
  }

  #release() {
    removeEventListener("pointermove", this.#move)
    removeEventListener("pointerup", this.#drop)
    removeEventListener("pointercancel", this.#cancel)
  }

  #placeAt({ clientX, clientY }) {
    const { at, edge, held } = this.drag
    const long = at.to - at.from

    if (edge === "start") {
      return { ...at, from: Math.min(this.#minuteOf(Math.round(this.#rowsTo(clientY))), at.to - QUARTER) }
    } else if (edge === "end") {
      return { ...at, to: Math.max(this.#minuteOf(Math.round(this.#rowsTo(clientY)) - 1) + QUARTER, at.from + QUARTER) }
    } else {
      const from = Math.min(this.#minuteOf(Math.round(this.#rowsTo(clientY) - held)), 24 * 60 - long)
      return { day: this.#dayAt(clientX), from, to: from + long }
    }
  }

  // The plan, as he saw it, and the block of it that he holds.
  #held(block) {
    const { plan, seal } = this.formTarget.elements
    return { plan: plan.value, seal: seal.value, block: block.dataset.focusBlock }
  }

  #show({ day, from, to }) {
    const { drag, drag: { block } } = this
    if (this.#redrawn) Object.assign(drag, { style: block.getAttribute("style"), clock: this.#clock(block).textContent })
    block.style.gridColumn = String(day + 2)
    block.style.gridRow = `${this.#rowOf(from) + 2} / ${this.#rowOf(to - QUARTER) + 3}`
    this.#clock(block).textContent = `${this.#time(from)}–${this.#time(to)}`
    block.toggleAttribute("data-dragging", true)
    drag.shown = block.getAttribute("style")
  }

  #putBack() {
    if (!this.drag || this.#redrawn) return

    const { block, style, clock } = this.drag
    block.setAttribute("style", style)
    this.#clock(block).textContent = clock
    block.removeAttribute("data-dragging")
  }

  // Whether the block is where the page drew it, not where he dragged it: before the first move, or drawn again since.
  get #redrawn() {
    return this.drag.block.getAttribute("style") !== this.drag.shown
  }

  // Rows count from the first hour drawn; an hour he never works is not drawn, so a row is asked which hour it is.
  #rowsTo(y) {
    const { top, height } = this.columnTargets[0].getBoundingClientRect()
    return (y - top) / height * this.hoursValue.length * ROWS_AN_HOUR
  }

  #minuteOf(row) {
    const inside = Math.min(Math.max(row, 0), this.hoursValue.length * ROWS_AN_HOUR - 1)
    return this.hoursValue[Math.floor(inside / ROWS_AN_HOUR)] * 60 + inside % ROWS_AN_HOUR * QUARTER
  }

  #rowOf(minute) {
    const hour = Math.floor(minute / 60)
    const before = this.hoursValue.filter((drawn) => drawn < hour).length * ROWS_AN_HOUR
    return this.hoursValue.includes(hour) ? before + Math.floor(minute % 60 / QUARTER) : before - 1
  }

  #dayAt(x) {
    const after = this.columnTargets.findIndex((column) => x < column.getBoundingClientRect().right)
    return after === -1 ? this.columnTargets.length - 1 : after
  }

  #clock(block) {
    return block.querySelector("[data-clock]")
  }

  #time(minute) {
    return [ Math.floor(minute / 60) % 24, minute % 60 ].map((part) => String(part).padStart(2, "0")).join(":")
  }
}
