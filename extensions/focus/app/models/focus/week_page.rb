module Focus
  # `/foco` (spec/04 §4, the owner's pick A of `foco`): the week with its focus blocks, and beside it the plan, what it was
  # worked out from and what found no room. An older plan is at `/foco/FOCUS-0001`, as it was, with nothing to press.
  class WeekPage
    PATH = "/foco"
    ROUTINE = "/configuracoes/rotina"
    DOOR = "/configuracoes/portas?porta=focus"
    AGENTS = "/configuracoes/agentes"

    attr_reader :plan, :draft

    delegate :now, :agenda, :incomplete, to: :draft

    def self.call(id)
      plan = id ? Plan.find_by(code: Brain::Extensions.code(id)) : Plan.proposed
      new(plan) if plan || id.nil?
    end

    def initialize(plan)
      @plan = plan
      @draft = Draft.new
    end

    def zone = now.time_zone
    def days = plan ? (plan.starts_on..plan.ends_on).to_a : draft.days
    def shifts? = draft.shifts.any?
    def blocks = @blocks ||= plan ? plan.blocks : []
    def minutes = blocks.sum(&:minutes)
    def changes = @changes ||= plan&.proposed? ? plan.changes(draft) : []
    def editable? = plan&.proposed? && plan.ends_on >= now.to_date

    # The plan as a file for his calendar, while a block of it is ahead.
    def file = @file ||= CalendarFile.new(plan, now:)
    def file? = editable? && file.any?

    # What his yes would do in his calendar with the plan of now, and which plan's events he can take out of it: this one's, else those
    # that an older one left there.
    def putting = @putting ||= (Delivery.putting(plan, now:, standing:) if editable?)
    def taking = @taking ||= (Delivery.taking(leaving, now:, standing:) if leaving)
    def leaving = @leaving ||= (Plan.find_by(code: standing.plans.include?(plan&.code) ? plan.code : standing.plans.last) if standing.plans.any?)
    def calendar? = (plan.nil? || plan.proposed?) && (file? || on_calendar.any? || sending?)
    def on_calendar = @on_calendar ||= OnCalendar.new(plan, standing, now:)

    # What the send is called: the first one, one that changes what Brain put there, or a look that puts back what he deleted.
    def put_words
      if putting.settled? then "check"
      elsif on_calendar.state.in?(%w[ none unknown ]) && on_calendar.others.zero? then "put"
      else "renew"
      end
    end

    def sending? = @sending ||= Brain::Extensions::Calendar.at_work?
    def sync = @sync ||= Sync.new(standing, now:, sending: sending?)
    def last_sending = (Brain::Extensions::Calendar.last(Standing::DOOR) if standing.any_send?)

    def grid
      @grid ||= begin
        hours = draft.hours(days)
        Grid.new(days:, zone:, stretches: hours.stretches, blocks:, busy: agenda.busy(hours.at(days.first, "00:00"), hours.at(days.last, "24:00")))
      end
    end

    # The block he picked, else the next one.
    def selected(number)
      blocks.find { it.number == number.to_s.to_i } || blocks.find { it.ends_at > now } || blocks.first
    end

    def task(code) = tasks[code]
    def left_out(*reasons) = plan ? plan.left_out.select { it["reason"].in?(reasons) } : []

    # The day after which the calendar he has says nothing, when it is one of these.
    def known_until = agenda.last_day&.then { it if it < days.last }

    def local(time) = time.in_time_zone(zone)

    private
      def standing = @standing ||= Standing.new(now:)

      def tasks
        @tasks ||= Brain::Extensions::Tasks.find(blocks.map(&:task) + (plan ? plan.left_out.pluck("task") : []))
      end
  end
end
