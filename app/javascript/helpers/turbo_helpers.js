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

// The answer is on the page once Turbo draws it (a refusal) or starts the visit that will (a redirect). When none will be
// drawn (Brain did not answer, or the page came empty or cut), the submit ends here, and `brain:unanswered` says so: the
// form stays as he left it (live_controller), and the next refresh is not taken for its answer. A stream (a gate's dialog)
// is on the page already, and Turbo calls its type HTML too, so it is told apart by name.
function followAnswers() {
  const unanswered = () => {
    answering = null
    document.dispatchEvent(new Event("brain:unanswered"))
  }

  addEventListener("turbo:submit-end", async ({ detail: { formSubmission, fetchResponse, error } }) => {
    if (error) return unanswered()
    if (!fetchResponse?.isHTML || fetchResponse.contentType.startsWith("text/vnd.turbo-stream.html")) return

    answering = formSubmission
    const page = await fetchResponse.responseHTML.catch(() => null)
    if (!page && answering === formSubmission) unanswered()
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
