# The daily look for a newer release (config/recurring.yml): it only checks, so it runs unattended; applying is the
# owner's.
class Update::CheckJob < ApplicationJob
  queue_as :background

  def perform
    Update::Check.run
  end
end
