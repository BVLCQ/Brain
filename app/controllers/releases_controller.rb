# The SHA this build was made from, as plain text, outside any session (ADR-0009 §7). The platform's deployer judges
# a preview deploy by this page and never by /up alone, because /up says the app booted, not which release it is.
# Inherits nothing: no browser check, no session, no layout, so the body is the SHA and nothing else.
class ReleasesController < ActionController::API
  def show
    render plain: ENV.fetch("RELEASE_SHA", "dev")
  end
end
