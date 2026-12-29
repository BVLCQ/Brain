# What a record keeps of what Brain read for it (Extension::Snapshot), as its page and its export draw it: with the package off, updated or
# gone it is all still there.
class Extension::Snapshot::Kept
  def initialize(record)
    @kept = record.snapshot
  end

  # Whose the numbers are, and of which day.
  def told = I18n.t("extension_snapshots.told", day: Date.iso8601(@kept["day"]).strftime("%d/%m/%Y"))

  # What was written of the same days, which is not Brain's (AgentText); nil when nothing was, or the reading takes none. A code of it opens its
  # record, with the title that one had when the report was made and nothing of how it stands now: the report is of its own day. One with no
  # title kept, of what he only watches or in a report made before they were kept, is the code alone.
  def text
    return if @kept["text"].nil?

    @text ||= begin
      body = @kept["text"]["body"]
      AgentText.new(body, tags: AgentText::Tags.new(AgentText.new(body, tags: {}).codes).to_h.transform_values { it.with(title: titles[it.code], status: nil, tone: nil) })
    end
  end

  # Who wrote it and when, and that Brain did not work it out. An older text may not say who.
  def text_told
    by, name = @kept["text"].values_at("by", "name")
    who = by == "owner" ? "person" : name.present? ? "agent" : "unnamed"
    told = I18n.t(who, scope: "extension_snapshots.text", name: AgentText::Cleaning.line(name.to_s), day: Date.iso8601(@kept["text"]["day"]).strftime("%d/%m/%Y"))
    [ told, (I18n.t("extension_snapshots.text.cut") if @kept["text"]["cut"]) ].compact.join(" ")
  end

  def sections
    @kept["sections"].map { |section| Brain::Extensions::Exports.section(section["heading"], *section["blocks"].map { block(it) }) }
  end

  # As a file has it, after what is not Brain's, the text of these days last of that: under a heading that says whose it is and of which day,
  # before the first of them.
  def whole
    exports = Brain::Extensions::Exports
    [ *written, exports.section(I18n.t("extension_snapshots.whose"), exports.paragraph(told)), *sections ]
  end

  def sources = @kept["sources"].map { |code, title| Brain::Extensions::Exports.source(code, title) }

  private
    def titles = @kept["text"].fetch("titles", {})

    # The text as one section of a file, under Brain's heading: a heading of the text's own is a line of it, since the headings of a file say
    # whose each part is. A code of it is the title kept with it, and with none is a code like any other (Export::Prose); no record is looked up.
    def written
      return if @kept["text"].nil?

      exports = Brain::Extensions::Exports
      tags = titles.to_h { |code, title| [ code, AgentText::Text.new(text: title) ] }
      blocks = AgentText.new(@kept["text"]["body"], tags:).sections.flat_map do |section|
        [ (exports.paragraph(line(section.title)) if section.title), *section.blocks.map { written_block(it) } ].compact
      end
      exports.section(I18n.t("extension_snapshots.text.heading"), exports.paragraph(text_told), *blocks)
    end

    def written_block(block)
      case block
      when AgentText::List then Brain::Extensions::Exports.list(block.items.map { |lines| lines.map { line(it) }.join(" ") })
      when AgentText::Label then Brain::Extensions::Exports.paragraph(line(block.line))
      else Brain::Extensions::Exports.paragraph(block.lines.map { line(it) }.join("\n"))
      end
    end

    def line(pieces) = pieces.map(&:text).join

    def block(kept)
      if kept.key?("list") then Brain::Extensions::Exports.list(kept["list"])
      elsif kept.key?("table") then Brain::Extensions::Exports.table(*kept["table"].values_at("columns", "rows"))
      else Brain::Extensions::Exports.paragraph(kept["paragraph"])
      end
    end
end
