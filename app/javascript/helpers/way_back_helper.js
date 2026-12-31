import { shownAt } from "helpers/turbo_helpers"

const KEPT = "brain-before-settings"

// The page he was on before Configurações, for the "<" of its menu (P-28). It is this tab's alone (sessionStorage), so two tabs never send
// him to each other's page, and a tab that opens on Configurações has none. A page that may be gone back to says so in its <head>
// (`brain-way-back`, layouts/_head): one of Brain's outside Configurações, that a GET drew. It is noted when it is drawn and again when he
// leaves it, since what opens in place moves the address with no visit (in_place_controller).
export function rememberTheWayBack() {
  const note = () => {
    if (!document.querySelector("meta[name=brain-way-back]")) return

    const { pathname, search, hash } = new URL(shownAt() ?? location.href)
    const name = (document.querySelector("h1")?.textContent || document.title).replace(/\s+/g, " ").trim()
    sessionStorage.setItem(KEPT, JSON.stringify({ address: pathname + search + hash, name }))
  }

  for (const moment of [ "turbo:load", "turbo:before-visit", "brain:travel", "pagehide" ]) addEventListener(moment, note, true)
}

// Its address and its title, or null. What the tab kept is read as a stranger's: an address that is not Brain's own is none. The path
// alone may still name another host (`//padaria.example`), and a page with no name cannot be said.
export function wayBack() {
  try {
    const { address, name } = JSON.parse(sessionStorage.getItem(KEPT)) ?? {}
    const { origin, pathname, search, hash } = new URL(address, location.origin)

    return address && name && origin === location.origin && !pathname.startsWith("//") ? { address: pathname + search + hash, name } : null
  } catch {
    return null
  }
}
