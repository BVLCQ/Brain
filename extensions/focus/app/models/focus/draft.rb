module Focus
  # What the plan is worked out from, as it is now: the owner's tasks, his shifts, his calendar and the clock. The plan keeps its
  # `basis`, so the page tells when one of them changed since (`Plan#changes`), and the plan it gives is Planner's.
  class Draft
    attr_reader :now

    def initialize(now: Brain::Extensions.now)
      @now = now
    end

    def agenda = @agenda ||= Agenda.new(now:)
    def days = @days ||= Planner.days(now)
    def shifts = @shifts ||= Brain::Extensions::Shifts.all
    def hours(days = self.days) = Hours.new(shifts:, days:, zone: now.time_zone)

    # His tasks that can be planned, and those that lack a due date or an effort.
    def tasks = to_do.first
    def incomplete = to_do.last

    def busy(days = self.days)
      agenda.busy(now, hours.at(days.last, "24:00"))
    end

    def result
      @result ||= Planner.new(tasks:, hours:, busy: (busy + agenda.under_way).map { [ it.starts_at, it.ends_at ] }, done:, now:).call
    end

    # Today's focus that is behind him, by the plan of now: pairs of moments.
    def done = @done ||= Plan.proposed&.done(now) || []

    def basis
      { "tasks" => tasks.to_h { [ it.code, [ it.due_on.iso8601, it.effort_minutes ] ] }, "shifts" => shifts.map { [ it.weekday, it.start_time, it.end_time ] },
        "busy" => taken(busy), "done" => done.map { |pair| pair.map { it.utc.iso8601 } }, "agenda" => agenda.trouble, "zone" => now.time_zone.tzinfo.identifier }
    end

    # What is busy and still ahead, as the basis keeps it.
    def taken(events) = events.map { [ it.starts_at.utc.iso8601, it.ends_at.utc.iso8601 ] }.uniq

    private
      def to_do
        @to_do ||= Brain::Extensions::Tasks.to_do.partition { it.due_on && it.effort_minutes.to_i.positive? }
      end
  end
end
