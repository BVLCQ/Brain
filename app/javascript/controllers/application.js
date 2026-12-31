import { Application, defaultSchema } from "@hotwired/stimulus"

// Stimulus knows letters, digits and named keys; Brain also binds `?` (the cheat sheet), `/` (a page's search), the backtick (the activity
// drawer) and `[` `]` (move the board's selected card), keyboard.md §3.
const keyMappings = { ...defaultSchema.keyMappings, question: "?", slash: "/", backtick: "`", bracketleft: "[", bracketright: "]" }
const application = Application.start(document.documentElement, { ...defaultSchema, keyMappings })

// Configure Stimulus development experience
application.debug = false
window.Stimulus   = application

export { application }
