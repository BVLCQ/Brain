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
      "<b>oi</b>" => "\\<b\\>oi\\</b\\>", "[a](http://x.example)" => "\\[a\\](http://x.example)", "a | b" => "a \\| b", "`x` *y* _z_ ~w~" => "\\`x\\` \\*y\\* \\_z\\_ \\~w\\~",
      "\\| c" => "\\\\\\| c", "&lt;b&gt; &#60; P&D" => "\\&lt;b\\&gt; \\&#60; P&D", "# título" => "\\# título", "- item" => "\\- item", "+ item" => "\\+ item",
      "12. item" => "12\\. item", "3) item" => "3\\) item", "===" => "\\===", "    recuo" => "recuo", "2 pães" => "2 pães"
    }.each { |text, written| assert_includes Export::Markdown.new(document(intro: "antes\n#{text}")).to_s, "antes  \n#{written}\n", text }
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
end
