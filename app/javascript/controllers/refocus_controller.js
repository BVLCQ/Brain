import { Controller } from "@hotwired/stimulus"

// A part of the page whose button goes once pressed (Conectar, while its job runs): the focus, which would fall to the top of
// the page, lands on the part's heading. Only after a press of his inside it, so a live refresh never moves the focus. The
// press outlives the element, since the answer may draw the page anew.
let pressed = false

export default class extends Controller {
  static targets = [ "landing" ]

  connect() {
    this.land()
  }

  expect() {
    pressed = true
  }

  land() {
    if (!pressed) return

    pressed = false
    if (document.activeElement === document.body) this.landingTarget.focus()
  }
}
