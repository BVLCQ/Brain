import { Turbo } from "@hotwired/turbo-rails"

// The submit whose answer is here and not yet on the page. Turbo calls a submit "stopped" at its answer's headers, and
// only then reads the page they bring: a refresh drawn in between ends the submit for the page (live_controller), so a
// refusal that comes after it is left out, with everything the owner typed (issue 104).
let answering = null

// Whether the owner's own form (Turbo Drive's) is on its way: sent, and its answer not yet on the page.
export function formSubmissionUnderWay() {
  const submission = Turbo.session?.navigator?.formSubmission
  return Boolean(submission) && (submission === answering || [ "requesting", "waiting", "receiving" ].includes(submission.state))
}

// Whether a visit or his own submit is on its way: a refresh is left out meanwhile.
export function pageUnderWay() {
  return Boolean(Turbo.session?.navigator?.currentVisit) || formSubmissionUnderWay()
}

// The address of the page on its way, by a link or by Voltar, until it is drawn or fails.
export function addressUnderWay() {
  return Turbo.session?.navigator?.currentVisit?.location
}

// The answer is on the page once Turbo draws it (a refusal) or starts the visit that will (a redirect). When none will be
// drawn (Brain did not answer, or the page came empty or cut), the submit ends here, and `brain:unanswered` says so: the
// form stays as he left it (live_controller), and the next refresh is not taken for its answer. A stream (a gate's dialog)
// is on the page already, and Turbo calls its type HTML too, so it is told apart by name.
function followAnswers() {
  const unanswered = ({ formElement: form }) => {
    answering = null
    document.dispatchEvent(new CustomEvent("brain:unanswered", { detail: { form } }))
  }

  addEventListener("turbo:submit-end", async ({ detail: { formSubmission, fetchResponse, error } }) => {
    if (error) return unanswered(formSubmission)
    if (!fetchResponse?.isHTML || fetchResponse.contentType.startsWith("text/vnd.turbo-stream.html")) return

    answering = formSubmission
    const page = await fetchResponse.responseHTML.catch(() => null)
    if (!page && answering === formSubmission) unanswered(formSubmission)
  })
  for (const drawn of [ "turbo:visit", "turbo:render" ]) addEventListener(drawn, () => { answering = null })
}

// Live updates (E-13) never move the owner's focus. For every stream, Turbo notes the focused field, waits a frame, and
// puts the focus back on it (withPreservedFocus): right when the stream took the focus away, wrong when he moved on in
// that frame, since what he types next goes to the field before (issue 104). Once he is in another field, the one he left
// takes no focus until Turbo's frame has passed.
export function keepFocusWhereHeMoves() {
  const renderer = Turbo.session?.streamMessageRenderer
  if (!renderer || renderer.keepsFocus) return

  const render = renderer.render
  renderer.render = function (...args) {
    const left = document.activeElement
    const moved = ({ target }) => { if (target !== left) left.focus = () => {} }

    render.apply(this, args)
    addEventListener("focusin", moved)
    // Past the frame, since the next message of the same write puts the focus back in it too.
    requestAnimationFrame(() => setTimeout(() => {
      removeEventListener("focusin", moved)
      delete left?.focus
    }))
  }
  renderer.keepsFocus = true
}

// Draws the page as a live refresh does: a moment from now, never over his own submit, and with the dialog he has open left open, which a
// visit to the same address would close.
export function refreshPage() {
  Turbo.session.refresh(document.baseURI)
}

// The name of the last request the page made. A live refresh that one of its own caused is not drawn, since the answer brings the page.
export function lastRequest() {
  return [ ...Turbo.session.recentRequests ].at(-1)
}

// The answer of that request will not come, so the refresh it causes is one to draw.
export function hearOwnChange(request) {
  Turbo.session.recentRequests.delete(request)
}

// What a page whose parts open in place (in_place_controller) needs of Turbo, which knows of no address that moves without a visit. Turbo's
// own way (data-turbo-action on the frame) starts a visit once the frame is drawn, which ends a press he made meanwhile. If a Turbo upgrade
// renames any of these, the tests of what opens in place, and of the drafts, go red.

// The address of what the page shows. In Voltar the browser is at the next one already.
export function shownAt() {
  return Turbo.session.view.lastRenderedLocation
}

// Whether an answer for the whole page is on its way or being drawn: a live refresh, a link, or his own press.
export function pageAnswerUnderWay() {
  return formSubmissionUnderWay() || Boolean(Turbo.session.navigator.currentVisit)
}

// The page is at the address of what opened on it, with a step of his history to come back by. Turbo is told, or it would draw the next
// refresh, or the answer of a press, as another page and not as a morph of this one: what he typed would go.
export function moveTo(address) {
  Turbo.session.history.push(address)
  Turbo.session.view.lastRenderedLocation = address
}

// The page stays at an address that something else moved: a late answer, or a Voltar that Brain did not answer.
export function stayAt(address) {
  const { history, view, navigator } = Turbo.session

  history.replace(address)
  view.lastRenderedLocation = address
  if (navigator.currentVisit) navigator.currentVisit.scrolled = true
}

// Voltar and Avançar are said before Turbo visits the address (`brain:travel`), and a page that draws it on its own prevents the visit. The
// browser calls the listeners of its window in the order they came, so no listener of the page's own gets there before Turbo's.
export function sayWhenHeTravels() {
  const session = Turbo.session, name = "historyPoppedToLocationWithRestorationIdentifierAndDirection"
  if (!session || session.saysTravel || typeof session[name] !== "function") return

  const visit = session[name]
  session[name] = function (address, ...args) {
    const event = new CustomEvent("brain:travel", { detail: { address }, cancelable: true })
    if (document.dispatchEvent(event)) return visit.call(this, address, ...args)

    session.view.lastRenderedLocation = address
  }
  session.saysTravel = true
}

// Live updates (E-13) never drop the owner's own submit. Turbo starts a page refresh's visit whenever no visit is under
// way (Session#refresh), and a visit that starts stops the form submission on its way (Navigator#startVisit), so a
// refresh another writer sent while the owner's press or save travelled would lose it: the press never reaches the
// server. His submit's answer is fetched after that change anyway, so while it is on its way a refresh is left out.
// (That holds for an answer Turbo turns into a visit, HTML or a redirect; after a 204 or turbo_stream answer the page asks
// what it missed, live_controller.) Turbo debounces the refresh and calls `debouncedRefresh` once the wait
// ends, which is where this asks. If a Turbo upgrade renames it, this hooks nothing and refreshes work as Turbo's own:
// the two "keeps the owner's Tentar de novo" system tests then go red.
export function keepSubmissionsFromRefreshes() {
  const session = Turbo.session
  if (!session || session.keepsSubmissions || typeof session.debouncedRefresh !== "function") return

  const refresh = session.debouncedRefresh
  session.debouncedRefresh = function (...args) {
    if (!formSubmissionUnderWay()) return refresh.apply(this, args)
  }
  session.pageRefreshDebouncePeriod = session.pageRefreshDebouncePeriod
  session.keepsSubmissions = true
  followAnswers()
}
