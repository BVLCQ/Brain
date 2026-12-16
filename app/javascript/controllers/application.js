import { Application, defaultSchema } from "@hotwired/stimulus"

// Stimulus knows letters, digits and named keys; Brain also binds `?` (the cheat sheet) and the backtick (the activity
// drawer), keyboard.md §3.
const keyMappings = { ...defaultSchema.keyMappings, question: "?", backtick: "`" }
const application = Application.start(document.documentElement, { ...defaultSchema, keyMappings })

// Configure Stimulus development experience
application.debug = false
window.Stimulus   = application

export { application }
