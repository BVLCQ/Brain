require "test_helper"

# What an export says, before a renderer writes it: its texts with nothing hidden and no code outside the sources.
class Export::DocumentTest < ActiveSupport::TestCase
  include ExportDocuments

  test "writes a code in the sources only: a source's title stands for it, and no other is named" do
    told = document(title: "Forno do PROJ-91", intro: "ver task-1, (DEC-0002) e _PROJ-91.3_",
      sources: [ source("PROJ-91", "Reforma da loja"), source("TASK-0001", "Medir o vão do DEC-0002"), source("PROJ-91.3", "Forno instalado") ],
      sections: [ section("Do PROJ-91", paragraph("TASK\u200B-0001"), Export::Document::List.new(items: [ "PROP-0031" ]), table([ "OPP-0001" ], [ [ "PROJ-91." ] ])) ])
    texts = told.sections.sole.blocks

    assert_equal "Forno do Reforma da loja", told.title
    assert_equal "ver Medir o vão do um registro interno, (um registro interno) e _Forno instalado_", told.intro
    assert_equal [ "Do Reforma da loja", "Medir o vão do um registro interno", [ "um registro interno" ] ],
      [ told.sections.sole.heading, texts.first.text, texts.second.items ]
    assert_equal [ [ "um registro interno" ], [ [ "Reforma da loja." ] ] ], [ texts.third.columns, texts.third.rows ]
    assert_equal [ "PROJ-91", "Medir o vão do DEC-0002" ], [ told.sources.first.code, told.sources.second.title ]
  end

  test "leaves alone what only looks like a code" do
    text = "Forno F-90, sala A-4, G1, 2026-12, XTASK-1 e TASK-1a"

    assert_equal text, document(intro: text).intro
  end

  test "keeps an address whole, with the code in it" do
    told = document(intro: "PROJ-91: https://x.example/PROJ-91/TASK-0002?a=1 e TASK-0002", sources: [ source("PROJ-91", "Reforma") ])

    assert_equal "Reforma: https://x.example/PROJ-91/TASK-0002?a=1 e um registro interno", told.intro
  end

  test "takes out what a reader cannot see, and keeps a line's breaks only where a text has lines" do
    told = document(title: "um\u2028dois\u0085três\u0000\u202E", intro: "um\u2028dois\u2029três", sections: [ section("a\nb", table([ "c\u2029d" ], [ [ "e\nf" ] ])) ])

    assert_equal [ "um dois três", "um\ndois\n\ntrês", "a b" ], [ told.title, told.intro, told.sections.sole.heading ]
    assert_equal [ [ "c d" ], [ [ "e f" ] ] ], told.sections.sole.blocks.sole.then { [ it.columns, it.rows ] }
  end

  test "gives the page its tables' cells, in the order it draws them" do
    told = document(sections: [ section("A", paragraph("x"), table([ "a", "b" ], [ [ 1, nil ] ], filter: 1)), section("B", table([ "c" ], [])) ])

    assert_equal({ "tables" => [ { "filter" => 1, "rows" => [ [ "1", "" ] ] }, { "filter" => nil, "rows" => [] } ] }, told.data)
  end

  test "makes both formats, or neither while the stylesheet is not built" do
    assert_equal %w[ html md ], document.files(stylesheet: STYLESHEET).keys

    Dir.mktmpdir do |dir|
      empty = Pathname(dir).join("empty.css").tap { it.write("") }
      [ empty, Pathname(dir).join("missing.css") ].each do |stylesheet|
        refusal = assert_raises(Brain::Error::Validation) { document.files(stylesheet:) }
        assert_equal "A página HTML não pôde ser montada nesta instalação; nada foi gravado.", refusal.message
      end
    end
  end
end
