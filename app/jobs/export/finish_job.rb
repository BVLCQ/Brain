# The exports' look, every 5 minutes (config/recurring.yml): it ends what was asked for and cut, as the system, and starts none.
class Export::FinishJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") { Export.finish_owed }
  end
end
