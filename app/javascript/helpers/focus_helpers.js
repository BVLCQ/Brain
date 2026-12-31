import { keyboardOff, openModal } from "helpers/keyboard_helpers"

// The last link he pressed to another page: where he was, and where it led. None from a form or a gate, whose page is no place to go back to.
let trip = null

const lost = () => !document.activeElement || document.activeElement === document.body

// The page that a press with the keys brings takes away what was pressed, and the browser leaves the focus at the top of the page. Once it is
// drawn, the focus goes back to that same control, and only when it is certain that it is the same (`proofOf`). Else it goes to a place where
// Enter does nothing: what the control was in, or the page's title (WCAG 2.4.3). A save that was refused takes it to the first field that is
// wrong, whose error is read with it. A link that the new page shows as the picked one (a project of Planejamento, a page of Configurações)
// keeps it too, so the next one is a Tab away. It moves only a focus that was lost, in the page his own press asked for: a press of the mouse,
// a live refresh, and an answer that comes as a stream or in a frame move nothing.
export function keepHisPlace() {
  let pressed = null, asked = null, pointer = false, byKeys = false

  addEventListener("pointerdown", () => { pointer = true }, true)
  addEventListener("keydown", () => { pointer = false }, true)
  // A key's click counts no press of a button, and neither does a script's: a card dropped presses its own Concluir, so the pointer is asked too.
  addEventListener("click", ({ target, detail }) => {
    const control = target.closest?.("a[href], button")

    byKeys = detail === 0 && !pointer
    if (!control?.closest("dialog")) pressed = control && !control.closest("#toasts") ? placeOf(control) : null
  }, true)

  // Nothing more is drawn for this press. What opened the dialog that is still open is kept: he goes back to it.
  const answered = () => {
    asked = null
    if (!openModal()) pressed = null
  }
  addEventListener("turbo:click", ({ target, detail: { url } }) => {
    if (staysInAFrame(target)) return answered()

    asked = "page"
    trip = document.querySelector("#form-dialog, #gate-dialog") ? null : { from: location.href, to: url }
  })
  addEventListener("turbo:submit-start", ({ target, detail: { formSubmission: { submitter } } }) => {
    staysInAFrame(submitter?.hasAttribute("data-turbo-frame") ? submitter : target) ? answered() : asked = "answer"
  })
  addEventListener("turbo:submit-end", ({ detail: { fetchResponse } }) => {
    if (!fetchResponse?.isHTML || fetchResponse.contentType.startsWith("text/vnd.turbo-stream.html")) answered()
  })
  document.addEventListener("brain:unanswered", answered)

  // Between two controls that hold his place, the one he has gone on to while the answer came is where he is.
  addEventListener("turbo:before-render", () => {
    const { activeElement } = document
    if (asked && pressed?.id && activeElement?.hasAttribute("data-keeps-focus")) pressed = placeOf(activeElement)
  })

  addEventListener("turbo:render", () => {
    if (!asked) return

    // Only a control that holds his place by its id takes the focus back from a list: he chooses one of Tarefas' number cards after another,
    // over a board that starts with the focus. It has it before his next key, in the page as he left it too, or that key would act on the board.
    const held = byKeys && !keyboardOff() && !openModal() && holdsHisPlace(pressed)
    if (held) goBackTo(pressed)

    // Turbo shows the page as he left it until the answer comes, and then draws it anew.
    if (document.documentElement.hasAttribute("data-turbo-preview")) return
    if (held && !(asked === "answer" && wrongField(document))) return answered()

    // Past the controllers of the new page: a list, or a dialog, that takes the focus itself has it.
    setTimeout(() => {
      const refusable = asked === "answer", place = pressed, modal = openModal(), section = !modal && sectionCameTo(place)
      answered()
      if (!byKeys || keyboardOff()) return
      if (section) return section.focus()
      if (!(lost() || !modal && holdsHisPlace(place))) return

      const wrong = refusable && (modal ? startingField(modal) : wrongField(document))
      if (wrong) wrong.focus()
      else if (!modal && place) place.page === location.pathname ? goBackTo(place) : pickedOf(place)?.focus()
    })
  })
}

// The page he opened this one from, by a link.
export function cameFrom() {
  return trip?.to === location.href ? trip.from : null
}

// Where a dialog begins: the first field that a refusal marks, or else the first of its form. Never a combobox, whose list would open with
// it, over the words of the refusal. A gate's is the reason, unless the dialog scrolls: it would take him past what he has to read.
export function startingField(dialog) {
  return wrongField(dialog) ?? firstOf(dialog, "[data-form-field]:not([type=hidden], [role=combobox])") ?? (scrolls(dialog) ? null : firstOf(dialog, "[data-gate-reason]"))
}

function scrolls(dialog) {
  const box = dialog.querySelector(".modal-box")
  return box.scrollHeight > box.clientHeight
}

// Whether what a link or a form brings is drawn in a frame of the page, and not as the page.
function staysInAFrame(element) {
  const around = element.closest("turbo-frame")
  const frame = element.getAttribute("data-turbo-frame") ?? around?.getAttribute("target") ?? around?.id

  return Boolean(frame) && frame !== "_top"
}

function wrongField(scope) {
  return firstOf(scope, "[aria-invalid=true]:not([role=combobox])")
}

function firstOf(scope, fields) {
  return [ ...scope.querySelectorAll(fields) ].find((field) => field.checkVisibility())
}

function placeOf(control) {
  const proof = proofOf(control)
  // A switch that says so is the same one whichever way it now stands: it holds his place by its id. A control that its own press takes away
  // names the one beside it that stays.
  if (control.hasAttribute("data-keeps-focus")) return { page: location.pathname, id: control.dataset.keepsFocus || control.id }

  return { page: location.pathname, proof: sameAs(proof).length === 1 && proof, menu: Boolean(control.closest("#shell-sidebar")), around: control.parentElement.closest("main [id]")?.id }
}

function holdsHisPlace(place) {
  return Boolean(place?.id) && place.page === location.pathname && Boolean(document.getElementById(place.id)?.checkVisibility())
}

function goBackTo({ id, proof, around }) {
  const kept = id && document.getElementById(id)
  if (kept?.checkVisibility()) return kept.focus()

  const [ same, another ] = proof ? sameAs(proof) : []
  if (same && !another) return same.focus()

  const near = around && document.getElementById(around)
  if (near?.checkVisibility() && isQuiet(near)) return standOn(near)

  const title = document.querySelector("main h1")
  if (title) standOn(title, { preventScroll: true })
}

function pickedOf({ proof }) {
  const [ same, another ] = sameAs(proof)
  return !another && same?.closest("main, #settings-menu") && same.ariaCurrent ? same : null
}

// Into Configurações from the sidebar, and from one of its sections to the next: the section he came to, in the menu (P-28). Its sections have
// no keys of their own and the menu comes after the page, so it is held there past a list that takes the focus as it is drawn (the switches of
// Limites dos agentes), or the next section would be a Tab for each of its rows away.
function sectionCameTo(place) {
  return place?.menu && place.page !== location.pathname ? document.querySelector("#settings-menu [aria-current=page]") : null
}

// What a control does, and by what name: its link's address, or all that its form would send. Two rows' Desfazer differ in it, and so do a
// switch before and after. A button that only a script answers has none.
function proofOf(control) {
  const to = control.form ? control.getAttribute("formaction") ?? control.form.getAttribute("action") : control.getAttribute("href")
  if (!to) return null

  const sent = [ ...control.form?.querySelectorAll("input[type=hidden]:not([name=authenticity_token])") ?? [] ].map(({ name, value }) => [ name, value ])
  return JSON.stringify([ to, sent, control.name, control.value, control.getAttribute("aria-label"), control.textContent.trim() ])
}

function sameAs(proof) {
  return proof ? [ ...document.querySelectorAll("a[href], button:enabled") ].filter((control) => proofOf(control) === proof && control.checkVisibility()) : []
}

// Whether Enter there acts on nothing. In a list that the keys walk it presses the first control of an item (navigable_list), so only an
// item that begins with a link, which opens it, will do.
function isQuiet(place) {
  return !place.closest("[data-controller~=navigable-list]") ||
    (place.matches("[data-navigable-list-target~=item]") && place.querySelector("a, button")?.type !== "submit")
}

function standOn(place, options) {
  if (!place.hasAttribute("tabindex")) place.tabIndex = -1
  place.focus(options)
}
