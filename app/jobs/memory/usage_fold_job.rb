# The day's fold of the memory server's record into Brain's own usage table (P5-09b, spec/05 §7), registered
# once in config/recurring.yml. It runs as the system, and it is silent when memory is off or the server does
# not answer: Memory::UsageCatchUpJob tries again until it does.
class Memory::UsageFoldJob < ApplicationJob
  queue_as :background

  def perform
    Current.set(presence: "system") { Memory::UsageFold.fold_today }
  end
end
