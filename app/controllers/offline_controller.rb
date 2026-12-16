# The page the service worker keeps for when the service is down, "O Brain está parado" (Q-12, spec/08 §3). It is open
# without a session because the worker fetches it with no cookies while it installs, and an installed window with a
# cookie store of its own (Safari's) may have no session yet; it shows nothing of the owner's, and no shell.
class OfflineController < ApplicationController
  allow_unauthenticated_access

  layout "public"

  def show
  end
end
