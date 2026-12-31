// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
import { keepHisPlace } from "helpers/focus_helpers"
import { pressOnceWhileHeld, silenceLetterKeys } from "helpers/keyboard_helpers"
import { watchInstallation } from "helpers/install_prompt"
import { rememberTheWayBack } from "helpers/way_back_helper"
import { keepFocusWhereHeMoves, keepSubmissionsFromRefreshes, sayWhenHeTravels } from "helpers/turbo_helpers"

keepSubmissionsFromRefreshes()
keepFocusWhereHeMoves()
keepHisPlace()
pressOnceWhileHeld()
silenceLetterKeys()
sayWhenHeTravels()
rememberTheWayBack()
watchInstallation()

// The installable app (Q-12, spec/08 §3): the service worker shows "O Brain está parado" when the service is down. A page with
// no manifest is the demo's, which leaves nothing behind.
if ("serviceWorker" in navigator && document.querySelector("link[rel=manifest]")) navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
