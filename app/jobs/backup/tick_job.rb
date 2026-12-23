# The weekly copy's look, every 5 minutes (config/recurring.yml; Backup::Schedule). Brain's own step, never the owner's: it
# runs as the system.
class Backup::TickJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") { Backup::Schedule.tick }
  end
end
