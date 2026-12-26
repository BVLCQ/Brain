import { Controller } from "@hotwired/stimulus"
import { install, installation, lookForInstalled } from "helpers/install_prompt"

// The panel "Instalar como app" (Q-12, P8-04g), in the setup and on Aparência. The page comes with the browser's own way in
// words, which is all there is in Safari and Firefox. Where the browser offers its window, the button that opens it is put
// in, and it is on the page only then, so its key never presses a control nobody sees. What the browser said is read
// again each time the panel is shown, whatever a cached page kept.
const DONE = [ "inside", "installed" ]

export default class extends Controller {
  static targets = [ "status", "message", "way", "slot", "offer" ]

  connect() {
    this.show()
    lookForInstalled()
  }

  show() {
    const { offered, state } = installation()

    this.messageTargets.forEach((message) => { message.hidden = message.dataset.state !== state })
    this.wayTarget.hidden = DONE.includes(state)
    if (!offered || !this.slotTarget.childElementCount) {
      this.slotTarget.replaceChildren(...(offered ? [ this.offerTarget.content.cloneNode(true) ] : []))
    }
  }

  // The button goes with its offer, so the focus it held goes to what there is to say.
  async open() {
    const opened = install()
    this.show()
    await opened
    if (this.element.isConnected && document.activeElement === document.body) this.statusTarget.focus()
  }
}
