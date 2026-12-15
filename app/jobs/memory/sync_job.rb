# Runs Memory::Sync once its debounce window closes (spec/05 §2). Sync is the system's own step, never the owner's: it
# writes no domain record, and the presence it runs under is the system's.
class Memory::SyncJob < ApplicationJob
  queue_as :default

  def perform(token)
    Current.set(presence: "system") { Memory::Sync.run_requested(token) }
  end
end
