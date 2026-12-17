import { Turbo } from "@hotwired/turbo-rails"

// Whether the owner's own form (Turbo Drive's) is on its way: sent and not yet answered.
export function formSubmissionUnderWay() {
  return [ "requesting", "waiting", "receiving" ].includes(Turbo.session?.navigator?.formSubmission?.state)
}

// Live updates (E-13) never drop the owner's own submit. Turbo starts a page refresh's visit whenever no visit is under
// way (Session#refresh), and a visit that starts stops the form submission on its way (Navigator#startVisit), so a
// refresh another writer sent while the owner's press or save travelled would lose it: the press never reaches the
// server. His submit's answer is fetched after that change anyway, so while it is on its way a refresh is left out.
// (That holds for an answer Turbo turns into a visit, HTML or a redirect; a 204 or turbo_stream answer leaves the page
// as it was until the next broadcast; see issue 292.) Turbo debounces the refresh and calls `debouncedRefresh` once the wait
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
}
