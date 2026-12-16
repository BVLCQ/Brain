# The CHANGELOG.md convention (B-15): one `## <version>` section per release, newest first, each opening with one plain
# sentence for someone who is not technical, then the full list of changes. Novidades shows the sentence, with the list
# behind a toggle.
#
#   ## 3.0.1 - 2026-12-20
#
#   O Brain abre mais rápido e a Revisão não esquece mais o filtro.
#
#   - Revisão: o filtro sobrevive ao recarregar.
#   - Início: a lista de hoje carrega em uma consulta.
#
# Its text is untrusted (a release is a download): it is read as plain text and never as markup.
module Update::Changelog
  Entry = Data.define(:version, :date, :sentence, :changes)

  HEADING = /\A##\s+v?(?<version>3\.\d+\.\d+)(?:\s*[-–—]\s*(?<date>\d{4}-\d{2}-\d{2}))?\s*\z/
  BULLET = /\A\s*[-*]\s+/
  MAX_BYTES = 1.megabyte
  SENTENCE_LIMIT = 280

  class << self
    def parse(text)
      # A download's body arrives as bytes: read as UTF-8, and what is not valid goes.
      text = text.to_s.b.byteslice(0, MAX_BYTES).to_s.force_encoding(Encoding::UTF_8).scrub("").gsub(/[\u0000-\u0008\u000B-\u001F\u007F-\u009F]/, "").tr("\u2028\u2029", "  ")
      sections(text).map { entry(*it) }
    end

    def read(path)
      parse(path.read)
    rescue SystemCallError
      []
    end

    private
      def sections(text)
        text.each_line(chomp: true).slice_before { HEADING.match?(it) }.filter_map do |lines|
          heading = HEADING.match(lines.first) or next
          [ heading, lines.drop(1) ]
        end
      end

      # The first paragraph is the sentence, unless the section opens straight into its list.
      def entry(heading, lines)
        lines = lines.drop_while(&:blank?)
        opening = lines.take_while(&:present?)
        sentence, rest = BULLET.match?(opening.first.to_s) ? [ "", lines ] : [ opening.join(" ").squish.truncate(SENTENCE_LIMIT), lines.drop(opening.size) ]

        Entry.new(version: heading[:version], date: heading[:date], sentence:, changes: rest.map { it.sub(BULLET, "").squish }.compact_blank)
      end
  end
end
