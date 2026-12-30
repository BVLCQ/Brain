# The minute's look at the way his phones come by (config/recurring.yml; Phone::Way.watch), as the system.
class Phone::WatchJob < ApplicationJob
  queue_as :background

  def perform
    Phone::Way.watch
  end
end
