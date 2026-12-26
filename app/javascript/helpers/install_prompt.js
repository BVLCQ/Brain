// Installing Brain as an app (Q-12, spec/08 §3): what this browser said about it since the page was loaded. The browser
// offers its own window once, soon after a full load, and the owner may reach the panel (install_app_controller) many Turbo
// visits later, so the offer is kept here, for as long as the document lives, and never on the page or on disk: only
// the browser knows whether the app is there. `brain:install` says that something changed.
const standalone = window.matchMedia("(display-mode: standalone)")
const fullscreen = window.matchMedia("(display-mode: fullscreen)")

let offer = null
let outcome = null
let inside = standalone.matches

export function watchInstallation() {
  // A browser offers only an app it does not have: an offer takes back "instalado", and leaves "nada foi instalado" as said.
  addEventListener("beforeinstallprompt", (event) => {
    event.preventDefault()
    offer = event
    if (outcome !== "dismissed") outcome = null
    changed()
  })

  // Whichever way he installed it: this button, the address bar or the menu.
  addEventListener("appinstalled", () => settle("installed"))

  // Chrome moves the tab that installed Brain into the new window. A window in full screen is still the one it was.
  for (const mode of [ standalone, fullscreen ]) {
    mode.addEventListener("change", () => {
      if (!fullscreen.matches) inside = standalone.matches
      changed()
    })
  }
}

// `offered` is whether the browser's window can be opened now; `state` is what there is to say, or null.
export function installation() {
  return { offered: Boolean(offer) && !inside, state: inside ? "inside" : outcome }
}

// Opens the browser's window. An offer opens it once; the browser makes another one if he changes his mind,
// and what he answered before is not said while he decides again.
export async function install() {
  const taken = offer
  if (!taken) return

  offer = null
  outcome = null
  const result = await answer(taken).catch(() => "unopened")
  if (outcome !== "installed") settle(result, offer)
}

// Asks the browser whether Brain is installed already, where it answers that (Chrome and Edge, by the manifest's
// related_applications). An offer that is there says it is not.
export async function lookForInstalled() {
  const apps = await navigator.getInstalledRelatedApps?.().catch(() => [])
  if (apps?.length && !offer) settle("installed")
}

// Private

async function answer(taken) {
  await taken.prompt()
  const { outcome: choice } = await taken.userChoice
  return choice === "accepted" ? "installing" : "dismissed"
}

function settle(result, next = null) {
  outcome = result
  offer = next
  changed()
}

function changed() {
  dispatchEvent(new Event("brain:install"))
}
