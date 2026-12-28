// What the page went through, for a system test that fails (FailureTrace). The browser's driver puts it in each page before
// the page's own scripts; the app never serves it. It only listens, keeps the last events in memory, and hands them on
// when a full load leaves the page.
(() => {
  if (window.failureTrace || window.top !== window) return

  const KEPT = 80, KEY = "failureTrace"
  let events = []
  try {
    events = JSON.parse(sessionStorage.getItem(KEY) || "[]")
    sessionStorage.removeItem(KEY)
  } catch { /* about:blank has no storage */ }

  const now = () => performance.timeOrigin + performance.now()
  const say = (what, about = "", url = "") => {
    events.push([ now(), what, String(about).slice(0, 160), String(url) ])
    if (events.length > KEPT) events.shift()
  }
  const on = (name, heard) => addEventListener(name, (event) => { try { heard(event, event.detail || {}) } catch { /* never the page's problem */ } }, true)
  const words = (element) => (element?.getAttribute?.("aria-label") || element?.textContent || "").replace(/\s+/g, " ").trim().slice(0, 60)
  const field = (element) => element?.name || element?.id || element?.localName || "nothing"

  on("pagehide", () => { say("page left"); sessionStorage.setItem(KEY, JSON.stringify(events)) })
  on("click", ({ target }) => say("click", words(target.closest?.("button, a, [role=option], label") || target)))
  on("keydown", ({ key, target }) => { if (key.length > 1 || !target.matches?.("input, textarea")) say("key", key) })
  on("focusin", ({ target }) => say("focus", field(target)))
  on("input", ({ target }) => {
    const last = events.at(-1)
    if (last?.[1] === "typed" && last[2] === field(target)) last[0] = now()
    else say("typed", field(target))
  })
  on("error", ({ message }) => { if (message) say("script error", message) })
  on("unhandledrejection", ({ reason }) => say("script error", reason))

  on("turbo:submit-start", (_, { formSubmission }) => say("submit-start", formSubmission.method, formSubmission.action))
  on("turbo:submit-end", (_, { success, error }) => say("submit-end", error || (success === undefined ? "stopped before its answer" : success ? "accepted" : "refused")))
  on("turbo:before-fetch-request", (_, { fetchOptions, url }) => say("asks", fetchOptions.method, url))
  on("turbo:before-fetch-response", (_, { fetchResponse }) => say("answered", fetchResponse.statusCode, fetchResponse.response.url))
  on("turbo:fetch-request-error", (_, { error }) => say("no answer", error))
  on("turbo:visit", (_, { action, url }) => say("visit", action, url))
  on("turbo:before-render", (_, { renderMethod }) => { heading = document.querySelector("h1"); say("before-render", renderMethod) })
  on("turbo:morph", () => say("morph"))
  on("turbo:render", () => {
    const drawn = document.querySelector("h1")
    say("render", drawn === heading ? "the h1 is the same node" : `the h1 is a new node: ${words(drawn)}`)
  })
  on("turbo:load", (_, { url }) => say("load", "", url))
  on("turbo:reload", (_, { reason }) => say("full reload", reason))
  // <html data-refresh-due>: a refresh was heard and its page is not drawn yet. Turbo asks for it 150 ms after it hears it, and
  // drops another that is asked for meanwhile, so a test that writes in between waits for a page that never comes.
  let heard = false
  const refreshDue = (due) => document.documentElement?.toggleAttribute("data-refresh-due", due)
  for (const over of [ "turbo:load", "turbo:fetch-request-error" ]) on(over, () => refreshDue(heard))
  on("turbo:before-stream-render", ({ target }) => {
    const action = target.getAttribute("action")
    if (action === "refresh") refreshDue(heard = true)
    say(action === "refresh" ? "refresh heard" : "stream", action === "refresh" ? "" : `${action} ${target.getAttribute("target") || ""}`)
  })
  let heading = null

  // Why a refresh was left out: Turbo's own reasons first, and what is left is the app's (keepSubmissionsFromRefreshes).
  on("DOMContentLoaded", () => {
    say("page loaded", "", location.href)
    const session = window.Turbo?.session, refresh = session?.debouncedRefresh
    if (!refresh) return

    session.debouncedRefresh = function (url, options = {}) {
      const id = typeof options === "string" ? options : options?.requestId
      const why = id && session.recentRequests.has(id) ? "it is this page's own write" : session.navigator.currentVisit ? "a visit is under way" :
        url !== document.baseURI ? "the page has changed" : null
      const answer = refresh.apply(this, arguments)
      heard = false
      // Left out, it brings nothing; asked for, it is due until its page is here.
      if (!session.navigator.currentVisit) refreshDue(false)
      if (why || !session.navigator.currentVisit) say("refresh left out", why || "a submit is under way")
      return answer
    }
    session.pageRefreshDebouncePeriod = session.pageRefreshDebouncePeriod
  })

  try {
    new PerformanceObserver((list) => list.getEntries().forEach(({ duration, startTime }) => {
      if (duration >= 200) say("page busy", `for ${Math.round(duration)} ms, since ${Math.round(performance.now() - startTime)} ms ago`)
    })).observe({ type: "longtask", buffered: true })
  } catch { /* a browser without it */ }

  window.failureTrace = () => {
    const navigator = window.Turbo?.session?.navigator
    const fields = (dialog) => [ ...dialog.querySelectorAll("input[name], textarea[name], select[name]") ]
      .filter(({ type, checked }) => ![ "password", "file" ].includes(type) && (![ "checkbox", "radio" ].includes(type) || checked))
      .map(({ name, value, disabled }) => [ name, String(value).slice(0, 120), disabled ])

    return {
      events, address: location.href, focus: field(document.activeElement), busy: document.documentElement.hasAttribute("aria-busy"),
      headings: [ ...document.querySelectorAll("h1") ].map(words), submit: navigator?.formSubmission?.state, visit: navigator?.currentVisit?.state,
      toasts: [ ...document.querySelectorAll("#toasts .alert") ].map(words),
      dialogs: [ ...document.querySelectorAll("dialog[open]") ].map((dialog) => ({ title: words(dialog.querySelector("h2")), fields: fields(dialog),
        errors: [ ...dialog.querySelectorAll("[data-field-error], [data-form-error]") ].map(words) }))
    }
  }
})()
