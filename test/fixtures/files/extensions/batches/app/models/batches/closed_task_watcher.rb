module Batches
  # Hears the Core's task_closed events (spec/11 §5.3). The Core delivers them; the Core never knows Batches.
  class ClosedTaskWatcher
    def self.heard
      @heard ||= []
    end

    def self.call(event)
      heard << event.code
    end
  end
end
