# The first start after a restore's switch (Backup::Restore.settle_later): what it came to is told, and what follows it done.
# The program that switched may still be judging the Brain it started, so this looks again until it has answered. It also erases
# the kept Brain he let go (Backup::Restore::LettingGo), with no lock held, so nothing waits for that.
class Backup::SettleRestoreJob < ApplicationJob
  AGAIN = 5.seconds

  queue_as :default

  def perform
    Current.set(presence: "system") { Run::Lock.hold_kind(Backup::KIND) { Backup::Restore::Outcome.settle } }
    Backup::Restore.settle_later(wait: AGAIN) if Backup::Restore.under_way?
    Backup::Restore::LettingGo.erase
  end
end
