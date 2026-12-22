# The day's fold of the memory server's record into Brain's own usage table (P5-09b, spec/05 §7), registered
# once in config/recurring.yml. It runs as the system, and it is silent when memory is off or the server does
# not answer: the next run folds the days it missed, as far back as the server still holds them.
class Memory::UsageFoldJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") { Memory::UsageFold.fold }
  end
end
