module Focus
  # A block as an event of his calendar (spec/06 §3), the same in the file he imports and in what his agent writes: a title he
  # reads, the task's code, and Brain's mark, which says whose it is and when it was put there.
  class Entry
    TITLE_MAX = 200

    # The entries of a plan's blocks that are still ahead: what has begun is not put in a calendar any more, nor is the block of a task that
    # closed (P-12), but for one he put back there.
    def self.ahead(plan, now)
      blocks = plan.blocks.select { it.starts_at > now }
      tasks = Brain::Extensions::Tasks.find(blocks.map(&:task))

      entries = blocks.map { new(plan.code, it, tasks[it.task]&.title, now.time_zone) }
      closed = entries.select { tasks[it.block.task]&.open == false }
      closed.any? ? entries - closed.reject { it.mark.in?(Plan.put_back(since: now)) } : entries
    end

    attr_reader :block

    def initialize(plan, block, title, zone)
      @plan, @block, @title, @zone = plan, block, title, zone
    end

    def to_h
      { "title" => title, "start" => at(block.starts_at), "end" => at(block.ends_at), "description" => description }
    end

    # Somebody else may have written the task's title: one line, with nothing that hides or turns the text.
    def title = I18n.t("focus.entry.title", task: @title.to_s.gsub(/\p{C}/, " ").squish.truncate(TITLE_MAX).presence || block.task)

    def description = "#{block.task}\n#{mark}"
    def mark = Brain::Extensions::Calendar.mark(@plan, title:, from: block.starts_at, to: block.ends_at)

    private
      def at(time) = time.in_time_zone(@zone).iso8601
  end
end
