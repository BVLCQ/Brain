// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
import { watchInstallation } from "helpers/install_prompt"
import { keepFocusWhereHeMoves, keepSubmissionsFromRefreshes } from "helpers/turbo_helpers"

keepSubmissionsFromRefreshes()
keepFocusWhereHeMoves()
watchInstallation()

// The installable app (Q-12, spec/08 §3): the service worker shows "O Brain está parado" when the service is down.
if ("serviceWorker" in navigator) navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
