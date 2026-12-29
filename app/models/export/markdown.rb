# An export as Markdown (J-03): headings, lists and GitHub's tables, and nothing else. Every text of the document stays
# text: what Markdown or HTML would read as markup is escaped, so a title is never a heading, a link or a tag.
#
# GitHub's Markdown links a bare address by itself, and reads an escape inside one as part of it. So what starts it is
# escaped (`https\://`, `www\.`). An e-mail is linked after the escapes are read, so no escape stops it: it is written as
# code, which is never a link.
class Export::Markdown
  # `&` only where it would start an entity: "P&D" stays as he wrote it.
  MARKUP = %r{[\\`*_\[\]<>|~]|&(?=\#?\w+;)|:(?=//)|(?<=www)\.}i
  # The whole run an e-mail is in, so two that touch are one piece of code: two would join their marks and lose both.
  EMAIL = /(?<![\p{Alnum}._+@-])(?=[\p{Alnum}._+@-]*[\p{Alnum}._+-]@[\p{Alnum}_-]*\.)[\p{Alnum}._+@-]*\p{Alnum}/
  ESCAPED = Regexp.union(EMAIL, MARKUP)
  # What starts a heading, a list, a rule, an underlined title or a table's second line at the head of a line.
  LINE_START = /\A(?:[-+=#]|:(?=-)|\d+(?=[.)]))/
  # A run of `#` that Markdown takes for the end of a heading's mark, and drops.
  HEADING_END = /(?<=\s)#+\z/

  def initialize(document, exported_on: document.exported_on)
    @document, @exported_on = document, exported_on
  end

  def to_s
    [ heading(1, @document.title), @document.dated(@exported_on),
      (lines(@document.intro) if @document.intro), *@document.sections.flat_map { section(it) }, *sources, *whole ].compact_blank.join("\n\n") << "\n"
  end

  private
    def heading(level, text)
      "#{"#" * level} #{escape(text).sub(HEADING_END) { "\\#{it}" }}"
    end

    def section(section)
      [ heading(2, section.heading), *section.blocks.map { block(it) } ]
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
        [ heading(2, I18n.t("exports.document.sources")), list(@document.sources.map { "#{it.code}: #{it.title}" }) ]
      end
    end

    # As it is: a line of JSON never begins with the three marks that would end the block, and what does not show is an escape in it already.
    def whole
      [ heading(2, I18n.t("exports.document.whole")), I18n.t("exports.document.whole_about"), "```json\n#{@document.whole}\n```" ] if @document.whole
    end

    # A line he broke stays broken: two spaces at its end are Markdown's line break.
    def lines(text)
      text.split(/\n{2,}/).map { |paragraph| paragraph.lines(chomp: true).map { escape(it) }.join("  \n") }.join("\n\n")
    end

    def list(items)
      items.map { "- #{escape(it)}" }.join("\n")
    end

    # A cell of several lines is one line of the table still.
    def row(cells, escaped: false)
      "| #{(escaped ? cells : cells.map { escape(it).gsub("\n", "<br>") }).join(" | ")} |"
    end

    def escape(text)
      text.strip.gsub(ESCAPED) { it.include?("@") ? "`#{it}`" : "\\#{it}" }
        .sub(LINE_START) { it.match?(/\d/) ? "#{it}\\" : "\\#{it}" }
    end
end
