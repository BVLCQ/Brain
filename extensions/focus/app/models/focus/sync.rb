module Focus
  # What Auto-sync does in his calendar by itself (P-11), for the page: whether he left it on, the blocks of closed tasks that are there still,
  # those a round took out and are ahead, each with its undo or what became of it, and those one asked for when nobody knows what became of them.
  class Sync
    # A block out of the calendar: when (Named), its task, the event that keeps it, and `state`: `out`, with its undo, or, once he asked for it
    # back, `returning`, `back`, or `not_back` while no run read it there.
    Out = Data.define(:named, :task, :record, :state)

    def initialize(standing, now:, sending:)
      @standing, @now, @sending = standing, now, sending
    end

    def on? = Brain::Extensions::Calendar.unattended?(Standing::DOOR, :remove_closed)

    def waiting = @standing.closed.size

    # Why no round takes them out for now, in words, or nil.
    def hidden = on? && waiting.positive? ? Brain::Extensions::Calendar.hidden(Standing::DOOR) : nil

    # What the card says of those: the last look may have found none of them there, and no round may be able to take them out yet.
    def waiting_words
      if waiting.positive? && Brain::Extensions::Calendar.lost?(Standing::DOOR) then "lost"
      elsif !on? then "staying"
      else waiting.zero? || Brain::Extensions::Calendar.in_rounds? ? "waiting" : "not_yet"
      end
    end

    def removed
      @removed ||= Plan.removals(since: @now).map do |removal|
        Out.new(named: Named.new(removal.event, @now.time_zone), task: Standing.task(removal.event), record: removal.record, state: state_of(removal))
      end
    end

    # Of those asked for, the ones still ahead that no run since said anything of: `unknown`, which a round will look for, and `unfollowed`,
    # which none will as things are.
    def unknown
      @unknown ||= begin
        events = Brain::Extensions::Calendar.asked_out(Standing::DOOR).select { it.state == "unknown" && Time.iso8601(it.event["start"]) > @now }.map(&:event)
        followed = events.any? ? Brain::Extensions::Calendar.followed(Standing::DOOR, :remove_closed) : []
        events.group_by { it["id"].in?(followed) ? "unknown" : "unfollowed" }.transform_values { |list| list.map { Named.new(it, @now.time_zone) } }
      end
    end

    private
      def state_of(removal)
        if !removal.record.undone? then "out"
        elsif @standing.holding(Standing.mark(removal.event)) then "back"
        elsif @sending then "returning"
        else "not_back"
        end
      end
  end
end
