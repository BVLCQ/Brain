# The first half of a restore (Backup::Restore::Preparation), beside the Brain that goes on working; the detached program takes
# the job over from there. The job itself is the file Backup::Restore.job reads, so it outlives the switch.
class Backup::RestoreJob < ApplicationJob
  queue_as :default

  def perform
    Backup::Restore::Preparation.new.perform
  end
end
