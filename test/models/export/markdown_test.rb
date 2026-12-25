require "test_helper"

class Export::MarkdownTest < ActiveSupport::TestCase
  include ExportDocuments

  test "writes a document as headings, lists and tables, with its date and its sources" do
    told = document(intro: "a loja não para\nna reforma", sources: [ source("PROJ-91", "Reforma da loja") ], sections: [
      section("Como está", Export::Document::List.new(items: [ "Situação: ativo", "Progresso: 25%" ])),
      section("Projetos", paragraph("Um só."), table(%w[ Projeto Estado ], [ [ "Reforma", "ativo" ], [ "Vitrine", nil ] ]))
    ])

    assert_equal <<~MARKDOWN, Export::Markdown.new(told).to_s
      # Forno novo

      Exportado em 14/12/2026. Mostra como estava nesse dia.

      a loja não para\s\s
      na reforma

      ## Como está

      - Situação: ativo
      - Progresso: 25%

      ## Projetos

      Um só.

      | Projeto | Estado |
      | --- | --- |
      | Reforma | ativo |
      | Vitrine |  |

      ## Fontes

      - PROJ-91: Reforma da loja
    MARKDOWN
  end

  test "keeps a text that reads as markup a text" do
    {
      "<b>oi</b>" => "\\<b\\>oi\\</b\\>", "[a](http://x.example)" => "\\[a\\](http\\://x.example)", "a | b" => "a \\| b", "`x` *y* _z_ ~w~" => "\\`x\\` \\*y\\* \\_z\\_ \\~w\\~",
      "\\| c" => "\\\\\\| c", "&lt;b&gt; &#60; P&D" => "\\&lt;b\\&gt; \\&#60; P&D", "# título" => "\\# título", "- item" => "\\- item", "+ item" => "\\+ item",
      "12. item" => "12\\. item", "3) item" => "3\\) item", "===" => "\\===", ":--" => "\\:--", ": nota" => ": nota", "    recuo" => "recuo", "2 pães" => "2 pães"
    }.each { |text, written| assert_includes Export::Markdown.new(document(intro: "antes\n#{text}")).to_s, "antes  \n#{written}\n", text }
  end

  ADDRESSES = [ "http://x.example", "https://x.example/a_b_c?d=1", "HTTPS://X.EXAMPLE/*a*", "https://x.example/~ana/~b", "ftp://x.example/_a",
    "www.x.example/a_b", "WWW.X.EXAMPLE", "ana_demo@x.example", "mailto:ana.demo+pao@x-y.example", "joão@x.example", "ana@x.example_@y.example", "ana@.x.example", "https://ana@x.example/a|b" ].freeze

  test "never lets a bare address be a link, wherever it is written, and keeps it as it was" do
    ADDRESSES.product([ "%s", "ver %s.", "(%s)", "*%s*", "`%s`" ]) do |address, around|
      text = format(around, address)
      told = document(title: text, intro: text, sources: [ source("PROJ-91", text) ],
        sections: [ section(text, paragraph(text), Export::Document::List.new(items: [ text ]), table([ text ], [ [ text ] ])) ])
      written = Export::Markdown.new(told).to_s

      assert_empty links_in(written), written
      assert_equal 8, as_read(written).scan(text).size, written
    end
  end

  test "keeps the # a heading ends in" do
    { "Forno #" => "Forno \\#", "Forno ##" => "Forno \\##", "C#" => "C#", "#" => "\\#" }.each do |text, written|
      lines = Export::Markdown.new(document(title: text, sections: [ section(text) ])).to_s.lines(chomp: true)
      assert_equal [ "# #{written}", "## #{written}" ], lines.grep(/\A#/), text
    end
  end

  test "writes a hostile document with the same lines a plain one has" do
    lines = Export::Markdown.new(hostile_document).to_s.lines(chomp: true)

    assert_equal 1, lines.count { it.start_with?("# ") }
    assert_equal 2, lines.count { it.start_with?("## ") }
    assert_equal 3, lines.count { it.start_with?("- ") }
    assert_equal [ 3, 3, 3, 3 ], lines.grep(/\A\|/).map { it.scan(/(?<!\\)\|/).size }
    assert_empty lines.grep(/(?<!\\)[<>`*\[\]]|[\u0000\u0085\u2028\u2029\u202E]/)
  end

  test "writes a document with nothing in it" do
    assert_equal "# Forno novo\n\nExportado em 14/12/2026. Mostra como estava nesse dia.\n", Export::Markdown.new(document).to_s
  end

  private
    # A code span ends at a run of as many backticks as it began with, so two spans that touch are read as one.
    ESCAPE_OR_CODE = /\\([[:punct:]])|(?<![^\\]`)`((?:[^`]|``+)*)`(?!`)/

    # What GitHub's Markdown would link by itself: an address whose start is not escaped, and an e-mail outside code whether
    # its characters are escaped or not, since those are looked for in the text once it is read.
    def links_in(markdown)
      markdown.gsub(ESCAPE_OR_CODE, "\u0001").scan(%r{\w+://|www\.}i) + markdown.gsub(ESCAPE_OR_CODE) { $1 || "\u0001" }.scan(/[\w.+-]+@[\w.-]*\.\w+/)
    end

    def as_read(markdown) = markdown.gsub(ESCAPE_OR_CODE) { $1 || $2 }
end
