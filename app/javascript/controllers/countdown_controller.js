import { Controller } from "@hotwired/stimulus"

// The minutes and seconds left until `ends`, counted down on the page (Configurações › Celular: a pairing's code). It stops at 0:00 and
// decides nothing: that a code is over is the server's to say, and the page asks it.
export default class extends Controller {
  static values = { ends: Number }

  connect() {
    this.timer = setInterval(() => this.#show(), 1000)
    this.#show()
  }

  disconnect() {
    clearInterval(this.timer)
  }

  endsValueChanged() {
    this.#show()
  }

  #show() {
    const left = Math.max(0, Math.ceil((this.endsValue - Date.now()) / 1000))
    this.element.textContent = `${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")}`
  }
}
