# A work shift on Rotina (B-14): an ISO weekday, a start and an end, as wall-clock "HH:MM" in the machine's zone.
# A day may have several, and a shift that ends before it starts runs past midnight.
class Shift < ApplicationRecord
  WEEKDAYS = (1..7)
  TIME = /\A(?:[01][0-9]|2[0-3]):[0-5][0-9]\z/

  validates :weekday, inclusion: { in: WEEKDAYS }
  validates :start_time, :end_time, format: { with: TIME }
  validate :ends_after_it_starts

  scope :ordered, -> { order(:weekday, :start_time) }

  def overnight?
    end_time < start_time
  end

  private
    def ends_after_it_starts
      errors.add(:end_time, :same_as_start) if start_time.present? && start_time == end_time
    end
end
