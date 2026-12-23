# After each start of the server (config/initializers/extensions.rb): the native extensions' rows follow what loaded, and
# those an update saved are turned back on one by one once that update has ended and the Core is sound
# (Extension::Natives), one check per job. While the update still runs it looks again a little later, for as long as
# RESTORE_PATIENCE; after that the next start tries again.
class Extension::NativesJob < ApplicationJob
  queue_as :default
  # One at a time: each start enqueues one and a waiting one enqueues itself again, and two restores at once would run
  # the same checks and migrations twice. A job runs at most one check, so the hold outlasts the check's deadline with
  # room to spare should a worker die holding it.
  limits_concurrency to: 1, key: "native_extensions", duration: (Brain::NativeExtensions::Check::TIMEOUT * 5).seconds

  # Until a restore of the owner's data is told, neither the rows nor the boot file is known to be the one that stays.
  def perform(first_try = Time.current.iso8601)
    return if Brain::NativeExtensions.leaving # the start that comes looks by itself
    return look_again(first_try) if Backup::Restore.unsettled?

    Extension::Natives.sync_now
    case Extension::Natives.restore_now
    when :more then self.class.perform_later(first_try)
    when :waiting then look_again(first_try)
    end
  end

  private
    def look_again(first_try)
      self.class.set(wait: 30.seconds).perform_later(first_try) if Time.iso8601(first_try) > Extension::Natives::RESTORE_PATIENCE.ago
    end
end
