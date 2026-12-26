# A work shift on Rotina (B-14): an ISO weekday, a start and an end, as wall-clock "HH:MM" in the machine's zone.
# A day may have several, and a shift that ends before it starts runs past midnight. The owner adds shifts, for one day
# or a run of days at once (`seg-sex`), and takes one away; shifts never overlap, a night shift's hours after midnight
# included. The routine is the owner's: an agent relays him, and alone it is sent to him (ADR-0003).
class Shift < ApplicationRecord
  include Eventable, Refusable

  WEEKDAYS = (1..7)
  TIME = /\A(?:[01][0-9]|2[0-3]):[0-5][0-9]\z/
  DAY = 24 * 60
  WEEK = 7 * DAY

  # The days the owner picks at once: one weekday, or a run of them.
  DAYS = { "seg-sex" => (1..5).to_a, "seg-sab" => (1..6).to_a, "todos" => (1..7).to_a }.merge(WEEKDAYS.to_h { [ it.to_s, [ it ] ] }).freeze

  acts :added, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { remove(prov:, source:) }
  acts :removed, as: :owner_act, brings_back: true, undo: ->(event, prov: nil, source: nil, **) { restore(event, prov:, source:) }

  validates :weekday, inclusion: { in: WEEKDAYS }
  validates :start_time, :end_time, format: { with: TIME }
  validate :ends_after_it_starts

  scope :ordered, -> { order(:weekday, :start_time) }

  class << self
    # Adds a shift on each of the days (`DAYS`' key), all or none: a time that is not one, or a shift that would overlap
    # another (or one of the others added with it), refuses them all. Returns the shifts.
    def add(days:, start_time:, end_time:, prov: nil, source: nil)
      require_owner_gate(:added, :owner_only)
      weekdays = DAYS[days.to_s] or raise refusal(:added, :days_invalid, field: :days, value: days.to_s.first(20))
      start_time, end_time = [ start_time, end_time ].map { it.to_s.squish }
      { start_time:, end_time: }.each { |field, time| raise refusal(:added, :time_invalid, field:, value: time.first(20)) unless TIME.match?(time) }
      raise refusal(:added, :same_as_start, field: :end_time) if start_time == end_time

      shifts = weekdays.map { new(weekday: it, start_time:, end_time:) }
      refuse_overlaps(shifts)

      transaction do
        shifts.each do |shift|
          shift.save!
          shift.track_event :added, prov:, source:, particulars: { shift: shift.state }
        end
      end
    end

    private
      def refuse_overlaps(shifts)
        taken = ordered.to_a

        shifts.each do |shift|
          if (other = taken.find { shift.overlaps?(it) })
            raise refusal(:added, :overlaps, field: :start_time, day: I18n.t("configurations.routines.show.weekdays")[other.weekday - 1], start: other.start_time, end: other.end_time)
          end
          taken << shift
        end
      end

      # A removed shift, undone: the same shift again, if nothing has taken its hours since, on its own row (ids are never
      # reused, AUTOINCREMENT), so its earlier events still reach it.
      def restore(event, prov: nil, source: nil)
        shift = new(event.particulars.fetch("shift").slice("weekday", "start_time", "end_time").merge("id" => event.eventable_id))
        refuse_overlaps([ shift ])

        transaction do
          shift.save!
          shift.track_event :added, prov:, source:, particulars: { shift: shift.state }
        end
      end
  end

  def overnight?
    end_time < start_time
  end

  # The owner takes the shift away. Its undo adds it back.
  def remove(prov: nil, source: nil)
    require_owner_gate(:removed, :owner_only)

    transaction do
      track_event :removed, prov:, source:, particulars: { shift: state }
      destroy!
    end
  end

  # Whether it shares a minute with another shift, a week being a circle (Sunday night runs into Monday morning).
  def overlaps?(other)
    a, la, b, lb = week_minute, length, other.week_minute, other.length
    ((b - a) % WEEK) < la || ((a - b) % WEEK) < lb
  end

  # Which of the day's 48 half hours it covers, for Rotina's line of the day: the evening part on its own day, and the
  # hours after midnight of a night shift on the next one (`after_midnight`).
  def half_hours(after_midnight: false)
    from, to = minutes(start_time), minutes(end_time)
    first, last = if after_midnight then [ 0, overnight? ? to : 0 ] else [ from, overnight? ? DAY : to ] end
    (0...48).select { |slot| first < (slot + 1) * 30 && last > slot * 30 }
  end

  # Where it sits on the week, a day at a time, for the week the setup draws: [ weekday, from, to ] in minutes, and a night
  # shift's hours after midnight on the next day.
  def stretches
    from, to = minutes(start_time), minutes(end_time)
    overnight? ? [ [ weekday, from, DAY ], [ weekday % 7 + 1, 0, to ] ].reject { |_, first, last| first == last } : [ [ weekday, from, to ] ]
  end

  def length
    overnight? ? DAY - minutes(start_time) + minutes(end_time) : minutes(end_time) - minutes(start_time)
  end

  def week_minute
    (weekday - 1) * DAY + minutes(start_time)
  end

  # What the events record as its state.
  def state
    { weekday:, start_time:, end_time: }
  end

  private
    def minutes(time)
      hours, mins = time.split(":").map(&:to_i)
      hours * 60 + mins
    end

    def ends_after_it_starts
      errors.add(:end_time, :same_as_start) if start_time.present? && start_time == end_time
    end
end
