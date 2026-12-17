import { Controller } from "@hotwired/stimulus"

// Light or dark (ui-style.md §2): with no data-theme the page follows the system, until the owner picks one on
// Aparência › Tema or with the sidebar's switch, which Brain keeps for him (settings.theme_set, P3-13) and the server
// writes on <html>. Fizzy's theme controller, reduced to Brain's two themes.
const THEMES = { light: "brain", dark: "brain-dark" }

export default class extends Controller {
  static targets = [ "button", "choice" ]
  static values = { lightLabel: String, darkLabel: String }

  initialize() {
    this.systemDark = window.matchMedia("(prefers-color-scheme: dark)")
    this.refresh = this.refresh.bind(this)
  }

  connect() {
    this.systemDark.addEventListener("change", this.refresh)
    this.refresh()
  }

  disconnect() {
    this.systemDark.removeEventListener("change", this.refresh)
  }

  buttonTargetConnected() {
    this.refresh()
  }

  // The switch sends its form with the other theme, and the page shows it at once while the server keeps it.
  toggle(event) {
    const next = THEMES[this.#dark ? "light" : "dark"]
    const choice = event.currentTarget.form?.querySelector("[data-theme-target~=choice]")

    this.element.dataset.theme = next
    this.refresh()
    if (choice) {
      choice.value = next
      choice.form.requestSubmit()
    }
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
