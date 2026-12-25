# The weekly copy's look, every 5 minutes (config/recurring.yml; Backup::Schedule). Brain's own step, never the owner's: it
# runs as the system. What a kept Brain he let go left on the disk is tried again after it.
class Backup::TickJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") { Backup::Schedule.tick }
    Backup::Restore::LettingGo.erase
  end
end
