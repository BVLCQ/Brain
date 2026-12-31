import { Controller } from "@hotwired/stimulus"

// A file let go beside the box that takes it (drop_zone) would open in the browser, in Brain's place. Here the page takes no file that
// nothing on it took.
export default class extends Controller {
  hold(event) {
    if (event.defaultPrevented || !event.dataTransfer?.types.includes("Files")) return

    event.preventDefault()
    event.dataTransfer.dropEffect = "none"
  }
}
