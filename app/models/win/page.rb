# Conquistas, one week at a time (K-03; the owner's pick D of `conquistas`, "Uma semana por vez"): the week of the
# newest win unless the owner asks for another (never one after this week), its wins with their projects, and the
# deliverables done, the owner's closed tasks and the decisions of that week, from Win::Weeks.
class Win::Page
  KEY = /\A(\d{4})-W(\d{2})\z/

  attr_reader :monday, :marked

  # `week` is an ISO week's key (2026-W50); `win`, a win whose week opens with it marked.
  def initialize(week: nil, win: nil)
    @marked = win&.code
    @newest = Win.maximum(:delivered_on)
    @monday = [ requested(week) || win&.delivered_on || @newest || Current.today, Current.today ].min.beginning_of_week
  end

  # Whether Brain holds any win at all, in any week.
  def any?
    @newest.present?
  end

  def key
    week.key
  end

  def wins
    records.wins
  end

  def deliverables
    records.deliverables
  end

  def closed
    records.closed
  end

  def decisions
    records.decisions
  end

  def current?
    monday == Current.today.beginning_of_week
  end

  def last_week?
    monday == Current.today.beginning_of_week - 1.week
  end

  def previous_key
    key_of(monday - 1.week)
  end

  def next_key
    key_of(monday + 1.week) unless current?
  end

  delegate :last_30d, :closed_30d, to: :weeks

  private
    def requested(key)
      if (year, number = KEY.match(key.to_s)&.captures)
        Date.commercial(year.to_i, number.to_i, 1)
      end
    rescue Date::Error
      nil
    end

    def weeks
      @weeks ||= Win::Weeks.new(through: monday, count: 1)
    end

    def week
      @week ||= weeks.weeks.first
    end

    def records
      @records ||= weeks.records(week)
    end

    def key_of(day)
      format("%d-W%02d", day.cwyear, day.cweek)
    end
end
