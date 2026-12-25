# Export documents for the tests of what an export says (P6-03b): one hostile in every text it holds, and the small
# stylesheet the page is made with, so no test needs the compiled one.
module ExportDocuments
  STYLESHEET = Rails.root.join("test/fixtures/files/exports/tailwind.css")
  # What ends a script or a tag, what Markdown and a table read as markup, every line break Unicode has, a NUL, a mark
  # that turns the reading order, an emoji, and a length no title has.
  HOSTILE = "</script><script>alert(1)</script><img src=x onerror=alert(1)> | [a](http://farinha.example) `x` *y* &lt; " \
    "um\u2028dois\u2029três\u0085quatro\u0000cinco\u202Eseis 🥖 #{"x" * 10_000}".freeze

  def hostile_document
    document(title: HOSTILE, intro: HOSTILE, sources: [ source("TASK-0001", HOSTILE) ], sections: [
      section(HOSTILE, paragraph(HOSTILE), Export::Document::List.new(items: [ HOSTILE, HOSTILE ]),
        table([ HOSTILE, "Estado" ], [ [ HOSTILE, HOSTILE ], [ "Pão", "feito" ] ], filter: 1))
    ])
  end

  def document(title: "Forno novo", exported_on: Date.new(2026, 12, 14), sources: [], **rest)
    Export::Document.new(title:, exported_on:, sources:, **rest)
  end

  def section(heading, *blocks) = Export::Document::Section.new(heading:, blocks:)
  def paragraph(text) = Export::Document::Paragraph.new(text:)
  def table(columns, rows, **filter) = Export::Document::Table.new(columns:, rows:, **filter)
  def source(code, title) = Export::Document::Source.new(code:, title:)
end
