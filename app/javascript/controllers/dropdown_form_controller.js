import { Controller } from "@hotwired/stimulus"

// A form inside a details dropdown (Memória's Trocar provedor, and the full mode's): when its submission ends —
// applied, or refused on the page — the dropdown closes, so what the owner reads next is the page with the outcome
// in its toast, not his own stale select. The dropdown is no dialog: nothing typed is kept on purpose (a pasted key
// is never kept anywhere), and Esc or the summary close it while he decides.
export default class extends Controller {
  close() {
    this.element.closest("details")?.removeAttribute("open")
  }
}
