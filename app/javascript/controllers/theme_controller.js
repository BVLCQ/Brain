import { Controller } from "@hotwired/stimulus"

// Light or dark (ui-style.md §2): with no data-theme the page follows the system, until the owner picks one with the
// sidebar's switch; the pick stays in this browser. Fizzy's theme controller, reduced to Brain's two themes.
const STORAGE_KEY = "brain:theme"
const THEMES = { light: "brain", dark: "brain-dark" }

export default class extends Controller {
  static targets = [ "button" ]
  static values = { lightLabel: String, darkLabel: String }

  initialize() {
    this.systemDark = window.matchMedia("(prefers-color-scheme: dark)")
    this.refresh = this.refresh.bind(this)
  }

  connect() {
    const stored = localStorage.getItem(STORAGE_KEY)
    if (stored in THEMES) this.element.dataset.theme = THEMES[stored]

    this.systemDark.addEventListener("change", this.refresh)
    this.refresh()
  }

  disconnect() {
    this.systemDark.removeEventListener("change", this.refresh)
  }

  buttonTargetConnected() {
    this.refresh()
  }

  toggle() {
    const next = this.#dark ? "light" : "dark"

    localStorage.setItem(STORAGE_KEY, next)
    this.element.dataset.theme = THEMES[next]
    this.refresh()
  }

  // The switch names the theme it turns on, and shows its icon.
  refresh() {
    const dark = this.#dark

    this.buttonTargets.forEach((button) => {
      button.setAttribute("aria-label", dark ? this.lightLabelValue : this.darkLabelValue)
      button.querySelector("[data-theme-icon=light]")?.classList.toggle("hidden", !dark)
      button.querySelector("[data-theme-icon=dark]")?.classList.toggle("hidden", dark)
    })
  }

  get #dark() {
    const theme = this.element.dataset.theme
    return theme ? theme === THEMES.dark : this.systemDark.matches
  }
}
