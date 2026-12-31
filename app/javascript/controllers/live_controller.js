import { Controller } from "@hotwired/stimulus"
import { pageUnderWay } from "helpers/turbo_helpers"

// Live updates (E-13): a committed change refreshes the open page, which Turbo morphs into its fresh render (as it does
// when an action sends the owner back to the page he was on). What the owner opened on it stays as he left it:
// - a part marked data-live-keep (the activity drawer, the phone's menu, the dialogs) is left alone, unless it is marked
//   data-live-fresh-on-submit and the page is the answer to the owner's own submit of a form inside it (a form refused over
//   its dialog shows its refusal; the jump menu's search form, which submits as he types, is not one of these);
// - a part the server says once (data-live-until-asked, a drop's report) stays until the page is the answer to something he
//   did, a form he sent or a link he followed;
// - a toast (data-live-stay) may turn into the next one, but only the owner takes it away;
// - nothing opened on the page (a <details>, a dialog, an expanded control) closes, and the item j/k selected stays on
//   its record: every navigable row has an id, so the morph pairs it with its own fresh render, not its position;
// - what he is typing, or has changed, in a field stays, unless the page is the answer to his own submit of its form. Whether he has
//   is judged once, before the morph reaches the field: half way through, its marks are already the server's and its value is not
//   yet, or two options of a list are marked, and a field he never touched would look like one he changed.
//
// And the page catches up with what it missed. A broadcast sent before its stream confirms, while the socket is down or while the
// tab sleeps never reaches it, and Turbo drops a refresh that lands while a visit or his submit is under way. So the page, which
// carries the last event it was drawn with, names it on the socket once the stream confirms, a page is drawn, his submit is over,
// the tab is shown or this controller, loaded late, is here, and is told to refresh if there is a newer one (OwnerPagesChannel). That refresh is like any other: it is
// gathered with the ones that arrive beside it, and never drawn over his submit. It never polls.
const OPEN_STATE = [ "open", "aria-expanded", "aria-selected", "data-selected" ]
// What says a control's key and what it does (HotkeysHelper), its own and the ones card_keys binds.
const KEY_STATE = [ "data-controller", "data-action", "aria-keyshortcuts", "data-row-key", "data-row-key-action" ]
const FIELD_STATE = [ "value", "checked" ]

// The controls of a form, asked of the browser and not of the form, where a control named `elements` hides them.
const controlsOf = Object.getOwnPropertyDescriptor(HTMLFormElement.prototype, "elements").get

export default class extends Controller {
  static values = { seen: String }

  // The fields this morph leaves as he has them; of a list, what it showed and what was marked in it.
  his = new WeakMap()
  // What he sent in the fields he had changed, until a save takes it: a refusal draws it as if it were the server's.
  sent = new WeakMap()
  // The radios of the groups this morph has reached.
  grouped = new Set()

  connect() {
    this.confirmed = new MutationObserver((changes) => { if (changes.some(({ target }) => target === this.#stream)) this.#catchUp() })
    this.confirmed.observe(this.element, { subtree: true, attributes: true, attributeFilter: [ "connected" ] })
    this.#catchUp()
  }

  disconnect() {
    this.confirmed.disconnect()
  }

  shown() {
    if (document.visibilityState === "visible") this.#catchUp()
  }

  keep(event) {
    const { target, detail } = event
    if (!(target instanceof Element)) return

    if ((target.hasAttribute("data-live-keep") && !this.#answersSubmitIn(target)) || (target.hasAttribute("data-live-stay") && !detail.newElement) ||
      (target.hasAttribute("data-live-until-asked") && !this.sentForm && !this.followed)) {
      event.preventDefault()
      if (detail.newElement) this.#freshKeys(target, detail.newElement)
    } else if (target instanceof HTMLInputElement && target.type === "radio") {
      this.#holdGroup(target)
    } else if (this.#edited(target)) {
      this.his.set(target, target instanceof HTMLSelectElement ? this.#read(target) : {})
    } else {
      this.his.delete(target)
    }
  }

  keepOpen(event) {
    const { target, detail: { attributeName } } = event

    if (OPEN_STATE.includes(attributeName) || this.#keepsField(target, attributeName) || this.#saysTheSocket(target, attributeName)) {
      event.preventDefault()
    }
  }

  // The morph pairs a list's options by their place, so when one comes or leaves, what he chose is on another: it is put back by its
  // value. When it is his own choice that left, the list is the server's again.
  settle({ target, detail: { newElement } }) {
    const his = target instanceof HTMLSelectElement && this.his.get(target)
    if (!his) return

    const offers = (values) => [ ...target.options ].some((option) => values.includes(option.value))
    const fresh = this.#read(newElement), left = his.shown.length > 0 && !offers(his.shown)
    const marked = left || !offers(his.marked) ? fresh.marked : his.marked
    const shown = left ? fresh.shown : his.shown

    for (const option of target.options) option.defaultSelected = marked.includes(option.value)
    for (const option of target.options) option.selected = shown.includes(option.value)
  }

  // The owner's own submit sends him back to the page, morphed, and the form he sent takes its fresh render: the page a
  // save redirects to (turbo:load), or the same page with the refusal over it (a 422 renders without a load). The first
  // render after the answer is that page; from then on a live refresh leaves the dialog, the refusal and what he types
  // next alone. A refresh that lands while the save is still on its way is not the answer, and does not end it; a save
  // that got no page for an answer is over too (brain:unanswered, helpers/turbo_helpers.js).
  submitted({ target }) {
    for (const field of controlsOf.call(target)) {
      this.#changed(field) ? this.sent.set(field, this.#shown(field)) : this.sent.delete(field)
    }
    this.sentForm = target
    this.answered = false
  }

  // One that loads a frame brings no page.
  follow({ target }) {
    if ((target.dataset.turboFrame ?? "_top") === "_top") this.followed = true
  }

  answer({ target, detail: { success } }) {
    if (success) for (const field of controlsOf.call(target)) this.sent.delete(field)
    if (this.sentForm) this.answered = true
    this.#catchUp()
  }

  rendered() {
    if (this.answered) this.loaded()
  }

  loaded() {
    this.sentForm = null
    this.answered = false
    this.followed = false
    this.#catchUp()
  }

  // Private

  get #stream() {
    return document.getElementById("owner_pages")
  }

  // Asked once whatever called it is over, since Turbo forgets a visit only after `turbo:load`. A page or an answer still on its
  // way asks when it is here, and a stream not yet confirmed when it is.
  #catchUp() {
    queueMicrotask(() => {
      const stream = this.#stream
      if (this.element.isConnected && stream?.hasAttribute("connected") && !pageUnderWay()) stream.subscription?.perform("catch_up", { seen: this.seenValue })
    })
  }

  // The server's markup never says a stream is `connected`: a morph would take the mark off one that still is. Only the socket says it.
  #saysTheSocket(target, attributeName) {
    return attributeName === "connected" && target.localName === "turbo-cable-stream-source"
  }

  // The part stays, but its controls' keys are the server's: he may have turned those of one letter off or on (Atalhos).
  #freshKeys(part, fresh) {
    for (const control of fresh.querySelectorAll("[id], [data-command]")) {
      const same = control.id ? `#${CSS.escape(control.id)}` : `[data-command="${CSS.escape(control.dataset.command)}"]`
      const [ his, another ] = part.querySelectorAll(same)
      if (!his || another || !(this.#keyed(his) || this.#keyed(control))) continue

      for (const name of KEY_STATE) {
        control.hasAttribute(name) ? his.setAttribute(name, control.getAttribute(name)) : his.removeAttribute(name)
      }
    }
  }

  #keyed(control) {
    return control.hasAttribute("aria-keyshortcuts") || control.hasAttribute("data-row-key")
  }

  #answersSubmitIn(element) {
    return element.hasAttribute("data-live-fresh-on-submit") && Boolean(this.sentForm && element.contains(this.sentForm))
  }

  // A group of radios is one field in several elements, and the morph reaches them one at a time: it is judged at the first, for all.
  // One that is his takes the server's render whole, and what he picked is put back by its value as soon as the morph, which does not
  // pause, is over. When it is his own pick that left, the group is the server's again.
  #holdGroup(radio) {
    if (this.grouped.has(radio)) return

    const { form, name } = radio, group = this.#group(form, name, radio), his = group.some((it) => this.#edited(it))
    const picked = group.find((it) => it.checked)?.value, marked = group.find((it) => it.defaultChecked)?.value
    group.forEach((it) => this.grouped.add(it))

    queueMicrotask(() => {
      this.grouped.clear()
      if (his) this.#putBack(this.#group(form, name, radio), picked, marked)
    })
  }

  #putBack(group, picked, marked) {
    if (picked !== undefined && !group.some((it) => it.value === picked)) return

    for (const it of group) it.defaultChecked = it.value === marked
    for (const it of group) it.checked = it.value === picked
  }

  // One with no name is a group of its own.
  #group(form, name, radio) {
    if (!name) return [ radio ]
    return [ ...document.querySelectorAll("input[type=radio]") ].filter((it) => it.name === name && it.form === form)
  }

  // An option's value is not his: only which one is chosen.
  #keepsField(target, attributeName) {
    if (target instanceof HTMLOptionElement) return attributeName === "selected" && this.his.has(target.closest("select"))
    return FIELD_STATE.includes(attributeName) && this.his.has(target)
  }

  #edited(field) {
    if (!this.#isField(field)) return false
    if (this.sentForm && field.form === this.sentForm) return false

    return field === document.activeElement || this.#changed(field)
  }

  #isField(element) {
    return element instanceof HTMLInputElement || element instanceof HTMLTextAreaElement || element instanceof HTMLSelectElement
  }

  #changed(field) {
    if (!this.#isField(field)) return false
    if (this.sent.get(field) === this.#shown(field)) return true
    if (field instanceof HTMLSelectElement) return this.#chosen(field)
    if (field.type === "checkbox" || field.type === "radio") return field.checked !== field.defaultChecked
    return field.value !== field.defaultValue
  }

  // With no option marked, a list of one choice opens at its first that can be chosen.
  #chosen(select) {
    const options = [ ...select.options ]
    if (select.multiple) return options.some((option) => option.selected !== option.defaultSelected)

    const marked = options.filter((option) => option.defaultSelected).at(-1)
    return select.selectedOptions[0] !== (marked ?? options.find((option) => !option.matches(":disabled")))
  }

  // What a field has now, to be compared with what it had.
  #shown(field) {
    if (field instanceof HTMLSelectElement) return JSON.stringify(this.#read(field).shown)
    return field.type === "checkbox" || field.type === "radio" ? field.checked : field.value
  }

  #read(select) {
    const values = (state) => [ ...select.options ].filter((option) => option[state]).map((option) => option.value)
    return { shown: values("selected"), marked: values("defaultSelected") }
  }
}
