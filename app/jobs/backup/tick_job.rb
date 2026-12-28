# The weekly copy's look, every 5 minutes (config/recurring.yml; Backup::Schedule). Brain's own step, never the owner's: it
# runs as the system. What a kept Brain he let go left on the disk is tried again after it, and so is a copy of his Brain 2 that no
# import keeps (Brain2::Import::Copy).
class Backup::TickJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") { Backup::Schedule.tick }
    Backup::Restore::LettingGo.erase
    Brain2::Import::Copy.sweep
  end
end
