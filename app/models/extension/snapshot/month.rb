# The month of a day: Brain 2's recap.
class Extension::Snapshot::Month < Extension::Snapshot::Span
  def self.offered
    [ Current.today, Current.today.prev_month ].map(&:beginning_of_month).map { [ words(it), it.iso8601 ] }
  end

  def self.words(first) = "#{I18n.t("extension_snapshots.months")[first.month - 1]} de #{first.year}"

  def initialize(day) = super(Date.iso8601(day).all_month)

  private
    def named_after = { month: self.class.words(@days.first) }
end
