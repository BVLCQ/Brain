# The schedule's look, every 5 minutes (config/recurring.yml; AutoSync::Schedule): a round starts at its time, or once
# after a sleep with catch-up on, and nothing while Auto-sync is off. Brain's own step, never the owner's: it runs as the
# system. It also writes down that his standing yes to the opportunities' folders ended, when what it was to changed (J-05).
class AutoSync::TickJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") do
      Doors::Folder::StandingYes.record_ends
      AutoSync::Schedule.tick
    end
  end
end
