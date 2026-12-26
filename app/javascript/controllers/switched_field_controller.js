import { Controller } from "@hotwired/stimulus"

// A field asked only while its switch is on: off, it is hidden and sends nothing. Again after each render too, since a live
// refresh keeps the switch as he left it and draws the field as the server has it (live_controller.js).
export default class extends Controller {
  static targets = [ "switch", "field" ]

  connect() {
    this.sync()
  }

  sync() {
    this.fieldTarget.hidden = this.fieldTarget.disabled = !this.switchTarget.checked
  }
}
