module Focus
  # What stands in his calendar by Brain's hand and is still ahead. It is worked out from the sends he approved (the plans' own
  # events) and from what his agent read back in each run of the door, and kept nowhere else.
  #
  # An event is there once a run read it as Brain wrote it. It leaves when a run says it is gone, or reads it changed, its mark taken away
  # included: then it is his, and Brain neither writes that block again nor takes it out. One a run does not mention is still taken to be
  # there, so a reading that came short never makes Brain forget what it has to take out. What he deletes there by hand is known when a
  # look says so: `looked_at` is the last time a run did, and a send asks of every event here whether it still is.
  #
  # Two with one mark are the block, as Brain wrote it, and a copy of his that he changed: only a block with no event as Brain wrote it is
  # one he changed (`his`). And Brain takes out only what it recorded as it wrote it (`own`). Of the others with its mark (`unrecorded`: a file
  # he imported, a run cut before it said the id, a copy, another Brain's) it knows what the last look said, and he takes them out himself.
  class Standing
    DOOR = "focus"
    Calendar = Brain::Extensions::Calendar

    class << self
      def mark(event) = event["description"].lines.last.strip
      def task(event) = event["description"].lines.first.strip

      # The code of the plan whose block it is, while it is as Brain wrote it.
      def plan(event)
        Calendar.own?(title: event["title"], description: event["description"], from: Time.iso8601(event["start"]), to: Time.iso8601(event["end"]))
      end
    end

    def initialize(now: Brain::Extensions.now)
      @now = now
    end

    def events = @events ||= read.first.values.select { Time.iso8601(it["start"]) > @now }
    def own = events.select { own?(it) }

    # The event that is the block of this mark, one of Brain's own first: a second one is a copy.
    def holding(mark) = events.select { self.class.mark(it) == mark }.min_by { own?(it) ? 0 : 1 }

    # When his agent last said how the calendar was, or nil. A look that stopped short of the days another one reached, still ahead, is no such word.
    def looked_at
      said = turns.select(&:answered)
      far = said.filter_map(&:to).max
      said.reject { it.to && it.to < far }.last&.at&.in_time_zone(@now.time_zone)
    end

    # The marks of the blocks he changed in his calendar.
    def his = read.second.values - read.first.values.map { self.class.mark(it) }

    # The id of the event that is that block changed, one of Brain's own first: a second one is a copy.
    def changed(mark) = read.second.select { |_, it| it == mark }.keys.min_by { it.in?(recorded) ? 0 : 1 }

    # What has Brain's mark and this Brain has no record of writing, as the last look and the turns after it read it: `{ id => event }`.
    def unrecorded = read.third.except(*recorded)

    # The marks of the blocks an earlier send asked for, when nothing says whether they went in.
    def unsure = @unsure ||= Calendar.unsure(DOOR)

    # The blocks themselves, as he approved them.
    def doubtful = sends.flat_map { it["create"] }.index_by { self.class.mark(it) }.slice(*unsure).values.select { Time.iso8601(it["start"]) > @now }.sort_by { Time.iso8601(it["start"]) }

    # What Brain may take out of it.
    def of(plan) = own.select { self.class.plan(it) == plan.code }

    # The codes of the plans that have something Brain may take out, the oldest first.
    def plans = own.map { self.class.plan(it) }.uniq.sort

    # Of its own, the blocks of tasks that are closed (P-12), which Auto-sync takes out: but one he put back, by its undo or in the calendar
    # itself, is there because he wants it.
    def closed
      @closed ||= begin
        out, back = Plan.removals(since: @now).map { it.event["id"] }, Plan.put_back(since: @now)
        events = own.reject { it["id"].in?(out) || self.class.mark(it).in?(back) }
        tasks = Brain::Extensions::Tasks.find(events.map { self.class.task(it) })
        events.select { tasks[self.class.task(it)]&.open == false }
      end
    end

    def any_send? = sends.any?

    # The last moment any of those sends looked at.
    def last_day = sends.map { Time.iso8601(it["to"]) }.max

    private
      def turns = @turns ||= Calendar.turns(DOOR, sends.map { Calendar.digest(it) }.uniq)

      def sends = @sends ||= Plan.sends(since: @now)

      # Whether the days that look listed go as far as the event, so that not finding it says something. One whose time nobody can read is not kept.
      def reached?(turn, event) = turn.to.nil? || Named.new(event, @now.time_zone).from.then { it.nil? || it < turn.to }

      def own?(event) = event["id"].in?(recorded)
      def recorded = @recorded ||= Calendar.recorded(DOOR, turns.flat_map(&:events).pluck("id").uniq)

      def read
        @read ||= begin
          written = sends.flat_map { it["create"] + it["delete"] }.map { it.except("id", "unsure") }.index_by { Calendar.seal(it) }
          there, his, marked = {}, {}, {}

          turns.each do |turn|
            marked.delete_if { |_, event| reached?(turn, event) } if turn.look && turn.answered
            turn.gone.each { |id| [ there, his, marked ].each { it.delete(id) } }
            turn.events.each do |event|
              id, known = event["id"], written[event["seal"]]
              was = there.delete(id)&.then { self.class.mark(it) } || his.delete(id)
              event["mark"] ? marked[id] = event.merge(known.to_h, "id" => id) : marked.delete(id)
              if known then there[id] = known.merge("id" => id)
              elsif (mark = event["mark"] || was) then his[id] = mark
              end
            end
            # A send asks by its id for what it may have to take out. Of the others, those a look no longer finds are gone.
            there.keep_if { |id, event| own?(event) || turn.events.any? { it["id"] == id } || !reached?(turn, event) } if turn.look && turn.answered
          end
          [ there, his, marked ]
        end
      end
  end
end
