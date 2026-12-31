import { Controller } from "@hotwired/stimulus"
import { addressUnderWay } from "helpers/turbo_helpers"

// Tarefas' number cards add up (P-29), and each has the address of one more, or one less, than its page shows. Pressed before the page of the
// last press is drawn, a card counts from that page's address, or the press before it would be lost.
let held = null

export default class extends Controller {
  static targets = [ "card" ]

  // Turbo reads the address after this. The card then has its own again, for ⌘ and for the page kept for Voltar.
  press(event) {
    const card = event.currentTarget, written = card.getAttribute("href"), ahead = addressUnderWay()
    if (!isPlain(event) || ahead?.pathname !== location.pathname) return

    card.href = this.#pressedOn(ahead, card.dataset.kpi)
    setTimeout(() => card.setAttribute("href", written))
  }

  // A page drawn while his mouse is down takes the card away, and the browser makes no click of a press that began on another element. A
  // finger's tap needs none of this: its click goes to what is there when it lifts.
  hold(event) {
    held = event.pointerType === "mouse" && isPlain(event) ? cardAt(event) : null
  }

  letGo(event) {
    const card = cardAt(event)
    if (held && !held.isConnected && held.id === card?.id) card.click()
    held = null
  }

  // As TasksHelper#tasks_kpi_path writes it: the strip's order, and the comma readable.
  #pressedOn(ahead, key) {
    const address = new URL(ahead), chosen = new Set(address.searchParams.get("filtro")?.split(","))
    if (!chosen.delete(key)) chosen.add(key)

    const filters = this.cardTargets.map((card) => card.dataset.kpi).filter((kpi) => chosen.has(kpi))
    address.searchParams.delete("filtro")
    if (filters.length) address.searchParams.set("filtro", filters.join(","))
    address.searchParams.sort()
    address.search = address.search.replaceAll("%2C", ",")
    return address.href
  }
}

function cardAt({ target }) {
  return target.closest?.("[data-kpi]")
}

function isPlain({ button, metaKey, ctrlKey, shiftKey, altKey }) {
  return button === 0 && !metaKey && !ctrlKey && !shiftKey && !altKey
}
