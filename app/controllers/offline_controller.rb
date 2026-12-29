# The page the service worker keeps for when the service is down, "O Brain está parado" (Q-12, spec/08 §3). It is open
# without a session because the worker fetches it with no cookies while it installs, and an installed window with a
# cookie store of its own (Safari's) may have no session yet; it shows nothing of the owner's, and no shell. "Ligar o Brain"
# is there only when this computer knows the address it presses (B-19, Brain::Launcher::StartLink).
class OfflineController < ApplicationController
  allow_unauthenticated_access

  layout "public"

  # The policy lets no page frame another address; this one frames its press, and that address alone.
  content_security_policy only: :show do |policy|
    policy.frame_src(-> { start_address ? "#{start_address}:" : "'none'" })
  end

  def show
    @start_address = start_address
  end

  private
    # At the phone's door there is nothing to press: the address starts a program of the computer, and names its Brain.
    def start_address
      @start_address ||= Health::Checks.machine.start_address unless request.env.key?(PhonePortGuard::VISIT)
    end
end
