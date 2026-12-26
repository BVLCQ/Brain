import { Controller } from "@hotwired/stimulus"

// The box of a token just made, the only place it exists (issue 385). A live refresh leaves the box alone (data-live-keep), so
// it goes when he closes it or leaves the page, and here once the token is revoked: its row is gone from the page's list,
// and what the box offers to copy is refused. The setup has no such list.
export default class extends Controller {
  static values = { row: String }

  drawn() {
    if (document.getElementById("access_tokens_list") && !document.getElementById(this.rowValue)) this.close()
  }

  close() {
    this.element.remove()
  }
}
