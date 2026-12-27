module Focus
  # What Auto-sync's round does in his calendar by itself (P-11, spec/07 §5 step 4): the blocks still ahead whose task is done, dropped or
  # merged come out. The Core runs it, asking here again before each turn what may still come out, and each block that left is
  # recorded on its plan, with its undo (Plan::Sendable).
  class RemoveClosed
    def self.call
      Brain::Extensions::Calendar.take_out(Standing::DOOR, :remove_closed, listed: -> { Delivery.closing.payload }, told: -> { Plan.record_removed })
    end
  end
end
