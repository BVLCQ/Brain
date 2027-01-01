# The watch over the services Brain's extensions need, every 5 minutes (config/recurring.yml, Services::Watch). It is
# Brain's own step, never the owner's: it runs as the system.
class Services::WatchJob < ApplicationJob
  queue_as :background

  def perform(mend: true)
    Current.set(presence: "system") { Services::Watch.run(mend:) }
  end
end
