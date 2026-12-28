# What a record keeps of what Brain read for it (Extension::Snapshot), as its page and its export draw it: with the package off, updated or
# gone it is all still there.
class Extension::Snapshot::Kept
  def initialize(record)
    @kept = record.snapshot
  end

  # Whose the numbers are, and of which day.
  def told = I18n.t("extension_snapshots.told", day: Date.iso8601(@kept["day"]).strftime("%d/%m/%Y"))

  def sections
    @kept["sections"].map { |section| Brain::Extensions::Exports.section(section["heading"], *section["blocks"].map { block(it) }) }
  end

  # As a file has it, after what is not Brain's: under a heading that says whose it is and of which day, before the first of them.
  def whole
    exports = Brain::Extensions::Exports
    [ exports.section(I18n.t("extension_snapshots.whose"), exports.paragraph(told)), *sections ]
  end

  def sources = @kept["sources"].map { |code, title| Brain::Extensions::Exports.source(code, title) }

  private
    def block(kept)
      if kept.key?("list") then Brain::Extensions::Exports.list(kept["list"])
      elsif kept.key?("table") then Brain::Extensions::Exports.table(*kept["table"].values_at("columns", "rows"))
      else Brain::Extensions::Exports.paragraph(kept["paragraph"])
      end
    end
end
