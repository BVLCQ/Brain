import { Controller } from "@hotwired/stimulus"

// A toast goes when the owner dismisses it (E-11).
export default class extends Controller {
  dismiss() {
    this.element.remove()
  }
}
