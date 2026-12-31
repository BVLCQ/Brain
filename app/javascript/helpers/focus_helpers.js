import { keyboardOff, openModal } from "helpers/keyboard_helpers"

const NAMED_BY = [ "data-command", "href", "aria-label", "name", "value" ]

const lost = () => !document.activeElement || document.activeElement === document.body

// The page his own press brings takes away what he pressed, and the browser leaves the focus at the top of the page. So once it is drawn the
// focus goes back to the control he left by: the button that opened a form he gave up, or the card he moved (WCAG 2.4.3). In a save that was
// refused it goes to the first field that is wrong, whose error is read with it. It moves only a focus that was lost, once for each press, so
// a live refresh takes it nowhere.
export function keepHisPlace() {
  let pressed = null, sent = false

  addEventListener("click", ({ target }) => {
    const control = target.closest?.("a[href], button")
    if (control?.closest("dialog")) return

    pressed = control && !control.closest("#toasts") ? { page: location.pathname, places: placesOf(control) } : null
  }, true)
  addEventListener("turbo:submit-start", () => { sent = true })

  for (const drawn of [ "turbo:load", "turbo:render" ]) addEventListener(drawn, () => {
    // Turbo shows the page as he left it until the answer comes, and then draws it anew.
    if (document.documentElement.hasAttribute("data-turbo-preview")) return

    // Past the controllers of the new page: a list, or a dialog, that takes the focus itself has it.
    setTimeout(() => {
      const modal = openModal(), refused = sent && lost() && !keyboardOff() && (modal ? startingField(modal) : wrongField(document))
      sent = false
      if (refused) return refused.focus()
      if (modal) return

      if (lost() && pressed?.page === location.pathname) placeIn(pressed.places)?.focus()
      pressed = null
    })
  })
}

// Where a dialog begins: the first field that a refusal marks, or else the first of its form. Never a combobox, whose list would open with
// it, over the words of the refusal.
export function startingField(dialog) {
  return wrongField(dialog) ?? firstOf(dialog, "[data-form-field]:not([type=hidden], [role=combobox])")
}

function wrongField(scope) {
  return firstOf(scope, "[aria-invalid=true]:not([role=combobox])")
}

function firstOf(scope, fields) {
  return [ ...scope.querySelectorAll(fields) ].find((field) => field.checkVisibility())
}

// Where to look for the control in the new page: by its own id, by what it is inside the nearest thing with an id, and that thing itself.
function placesOf(control) {
  const attributes = NAMED_BY.filter((name) => control.hasAttribute(name)).map((name) => `[${name}="${CSS.escape(control.getAttribute(name))}"]`)
  const itself = control.localName + attributes.join("")
  const around = control.parentElement.closest("[id]"), inside = around && `#${CSS.escape(around.id)}`

  return [ control.id && `#${CSS.escape(control.id)}`, attributes.length && inside && `${inside} ${itself}`, inside ].filter(Boolean)
}

function placeIn(places) {
  return places.map((place) => document.querySelector(place)).find((found) => found?.checkVisibility() && found.matches("a[href], button:enabled, [tabindex]"))
}
