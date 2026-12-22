# The look for a fold the day missed, every 5 minutes (config/recurring.yml) and whenever Solid Queue starts
# (config/initializers/memory_usage.rb): Memory::UsageFold.catch_up says when there is one to run. It runs as the system.
class Memory::UsageCatchUpJob < ApplicationJob
  queue_as :background

  # The next look comes in 5 minutes, so a failed one is reported and not kept: a server that answers wrong all day would
  # leave 288 failed jobs.
  discard_on StandardError, report: true

  def perform
    Current.set(presence: "system") { Memory::UsageFold.catch_up }
  end
end
