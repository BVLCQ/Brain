# The ISO week of a day.
class Extension::Snapshot::Week < Extension::Snapshot::Span
  OFFERED = 4

  def self.offered
    OFFERED.times.map { Current.today.beginning_of_week - it.weeks }.map { [ I18n.t("extension_snapshots.week", **words(it)), it.iso8601 ] }
  end

  def self.words(monday) = { week: monday.cweek, from: monday.strftime("%d/%m"), to: monday.end_of_week.strftime("%d/%m/%Y") }

  def initialize(day) = super(Date.iso8601(day).all_week)

  private
    def named_after = self.class.words(@days.first)
end
