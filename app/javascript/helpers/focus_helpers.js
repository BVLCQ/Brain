import { keyboardOff, openModal } from "helpers/keyboard_helpers"

const lost = () => !document.activeElement || document.activeElement === document.body

// The page that a press with the keys brings takes away what was pressed, and the browser leaves the focus at the top of the page. Once it is
// drawn, the focus goes back to that same control, and only when it is certain that it is the same (`proofOf`). Else it goes to a place where
// Enter does nothing: what the control was in, or the page's title (WCAG 2.4.3). A save that was refused takes it to the first field that is
// wrong, whose error is read with it. It moves only a focus that was lost, on the same address, in the page his own press asked for: a press of
// the mouse, a live refresh, and an answer that comes as a stream or in a frame move nothing.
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
  addEventListener("turbo:click", ({ target }) => staysInAFrame(target) ? answered() : asked = "page")
  addEventListener("turbo:submit-start", ({ target, detail: { formSubmission: { submitter } } }) => {
    staysInAFrame(submitter?.hasAttribute("data-turbo-frame") ? submitter : target) ? answered() : asked = "answer"
  })
  addEventListener("turbo:submit-end", ({ detail: { fetchResponse } }) => {
    if (!fetchResponse?.isHTML || fetchResponse.contentType.startsWith("text/vnd.turbo-stream.html")) answered()
  })
  document.addEventListener("brain:unanswered", answered)

  addEventListener("turbo:render", () => {
    // Turbo shows the page as he left it until the answer comes, and then draws it anew.
    if (!asked || document.documentElement.hasAttribute("data-turbo-preview")) return

    // Past the controllers of the new page: a list, or a dialog, that takes the focus itself has it.
    setTimeout(() => {
      const refusable = asked === "answer", place = pressed, modal = openModal()
      answered()
      if (!byKeys || keyboardOff() || !lost()) return

      const wrong = refusable && (modal ? startingField(modal) : wrongField(document))
      if (wrong) wrong.focus()
      else if (!modal && place?.page === location.pathname) goBackTo(place)
    })
  })
}

// Where a dialog begins: the first field that a refusal marks, or else the first of its form. Never a combobox, whose list would open with
// it, over the words of the refusal.
export function startingField(dialog) {
  return wrongField(dialog) ?? firstOf(dialog, "[data-form-field]:not([type=hidden], [role=combobox])")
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

  return { page: location.pathname, proof: sameAs(proof).length === 1 && proof, around: control.parentElement.closest("main [id]")?.id }
}

function goBackTo({ proof, around }) {
  const [ same, another ] = proof ? sameAs(proof) : []
  if (same && !another) return same.focus()

  const near = around && document.getElementById(around)
  if (near?.checkVisibility() && isQuiet(near)) return standOn(near)

  const title = document.querySelector("main h1")
  if (title) standOn(title, { preventScroll: true })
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
