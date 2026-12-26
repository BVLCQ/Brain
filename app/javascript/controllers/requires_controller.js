import { Controller } from "@hotwired/stimulus"

// The choices of O que você quer usar: ticking one ticks what it needs, unticking one unticks what needs it, and the count
// follows. `data-requires-names` holds the whole chain of each, so one pass is enough. The server works the chain out again.
export default class extends Controller {
  static targets = [ "choice", "count" ]

  // Ticks that another controller put back before this one was there count too (kept_form_controller.js).
  connect() {
    this.count()
  }

  follow({ target }) {
    this.choiceTargets.forEach((choice) => {
      if (!choice.disabled && this.#follows(choice, target)) choice.checked = target.checked
    })
    this.count()
  }

  // Again after a live refresh too, which writes the server's own count and keeps his ticks (live_controller.js).
  count() {
    if (!this.hasCountTarget) return

    this.countTarget.textContent = Number(this.countTarget.dataset.on) + this.choiceTargets.filter((choice) => choice.checked).length
  }

  #follows(choice, target) {
    return target.checked ? this.#needs(target).includes(choice.value) : this.#needs(choice).includes(target.value)
  }

  #needs(choice) {
    return choice.dataset.requiresNames.split(" ")
  }
}
