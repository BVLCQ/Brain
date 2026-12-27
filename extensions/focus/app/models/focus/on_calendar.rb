module Focus
  # What Brain put in his calendar, counted, for the page and for an agent: the blocks of the plan still ahead, how many are there as they
  # are here, how many he changed there, how many others of Brain's are, and when his agent last looked. What he did there since, nobody
  # knows. And what only he can settle, each named (Named): the blocks asked for that nobody knows whether went in, this plan's or an older
  # one's (`unsure`), those there that this Brain has no record of writing (`found`), and every other event with its mark that it has no
  # record of either (`strays`), those begun or over only counted (`begun`). Brain takes none of these out.
  class OnCalendar
    attr_reader :ahead, :there, :his, :others, :unsure, :found, :strays, :begun, :looked_at

    def initialize(plan, standing, now:)
      marks = plan&.proposed? ? Entry.ahead(plan, now).map { Standing.mark(it.to_h) } : []
      blocks, changed = marks.filter_map { standing.holding(it) }, marks & standing.his
      own = standing.own

      @ahead, @there, @his, @others = marks.size, blocks.size, changed.size, (own - blocks).size
      @unsure = named(standing.doubtful.reject { Standing.mark(it).in?(blocks.map { |block| Standing.mark(block) }) }, now)
      @found = named(blocks - own, now)
      @begun, @strays = named(standing.unrecorded.except(*blocks.pluck("id"), *changed.map { standing.changed(it) }).values, now).partition { it.begun?(now) }
      @doubtful = (marks & standing.unsure).any?
      @looked_at = standing.looked_at
    end

    # Of the plan's blocks still ahead: `none`, `all` or `part`, or `unknown` when none was read there and one was asked for.
    def state
      if there.zero? && his.zero? then @doubtful ? "unknown" : "none"
      elsif there + his == ahead then "all"
      else "part"
      end
    end

    def any? = [ there, his, others, unsure.size, strays.size, begun.size ].any?(&:positive?)

    def to_h
      { "state" => state, "ahead" => ahead, "there" => there, "changed_by_owner" => his, "others" => others, "unsure" => unsure.map(&:to_h), "found" => found.map(&:to_h),
        "strays" => strays.map(&:to_h), "strays_begun" => begun.size, "looked_at" => looked_at&.iso8601 }
    end

    private
      # In the order of the days, those with no time Brain can read at the end.
      def named(events, now) = events.map { Named.new(it, now.time_zone) }.sort_by { [ it.from ? 0 : 1, it.from.to_i ] }
  end
end
