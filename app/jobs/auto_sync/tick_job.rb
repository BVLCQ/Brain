# The schedule's look, every 5 minutes (config/recurring.yml; AutoSync::Schedule): a round starts at its time, or once
# after a sleep with catch-up on, and nothing while Auto-sync is off. Brain's own step, never the owner's: it runs as the
# system.
class AutoSync::TickJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") { AutoSync::Schedule.tick }
  end
end
