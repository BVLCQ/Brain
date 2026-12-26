import { Controller } from "@hotwired/stimulus"

// The demo's band stays at the top of the window, as tall as its words need at this width. Its height goes to the page
// (--demo-band, brain.css), so what he jumps to, or what stays beside the page as it scrolls, stops below it.
export default class extends Controller {
  connect() {
    this.observer = new ResizeObserver(() => document.documentElement.style.setProperty("--demo-band", `${this.element.offsetHeight}px`))
    this.observer.observe(this.element)
  }

  disconnect() {
    this.observer.disconnect()
  }
}
