# An export as Markdown (J-03): headings, lists and GitHub's tables, and nothing else. Every text of the document stays
# text: what Markdown or HTML would read as markup is escaped, so a title is never a heading, a link or a tag.
class Export::Markdown
  # `&` only where it would start an entity: "P&D" stays as he wrote it.
  MARKUP = /[\\`*_\[\]<>|~]|&(?=#?\w+;)/
  # What starts a heading, a list, a rule or an underlined title at the head of a line.
  LINE_START = /\A(?:[-+=#]|\d+(?=[.)]))/

  def initialize(document)
    @document = document
  end

  def to_s
    [ "# #{escape(@document.title)}", I18n.t("exports.document.exported_on", date: @document.exported_on.strftime("%d/%m/%Y")),
      (lines(@document.intro) if @document.intro), *@document.sections.flat_map { section(it) }, *sources ].compact_blank.join("\n\n") << "\n"
  end

  private
    def section(section)
      [ "## #{escape(section.heading)}", *section.blocks.map { block(it) } ]
    end

    def block(block)
      case block
      in Export::Document::Paragraph(text:) then lines(text)
      in Export::Document::List(items:) then list(items)
      in Export::Document::Table(columns:, rows:) then [ row(columns), row(columns.map { "---" }, escaped: true), *rows.map { row(it) } ].join("\n")
      end
    end

    def sources
      if @document.sources.any?
        [ "## #{I18n.t("exports.document.sources")}", list(@document.sources.map { "#{it.code}: #{it.title}" }) ]
      end
    end

    # A line he broke stays broken: two spaces at its end are Markdown's line break.
    def lines(text)
      text.split(/\n{2,}/).map { |paragraph| paragraph.lines(chomp: true).map { escape(it) }.join("  \n") }.join("\n\n")
    end

    def list(items)
      items.map { "- #{escape(it)}" }.join("\n")
    end

    def row(cells, escaped: false)
      "| #{(escaped ? cells : cells.map { escape(it) }).join(" | ")} |"
    end

    def escape(text)
      text.strip.gsub(MARKUP) { "\\#{it}" }.sub(LINE_START) { it.match?(/\d/) ? "#{it}\\" : "\\#{it}" }
    end
end
