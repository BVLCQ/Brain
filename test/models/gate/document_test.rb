require "test_helper"

# A payload that is a document is drawn as one (#402), with nothing of it left out, and any other payload keeps its form.
class Gate::DocumentTest < ActiveSupport::TestCase
  PAYLOAD = { "kind" => "drive_doc", "export" => "PUB-0001", "folder" => nil, "create_if_gone" => false,
    "content" => [ "# Título", "", "a\u202Eb\r", "“{” <b>", "\u2028", "" ] }.freeze

  test "keeps each line a line, an empty one empty, with what nobody sees written out" do
    assert_equal [ "# Título", "", "a[U+202E]b[U+000D]", "“{” <b>", "[U+2028]", "" ], document(PAYLOAD).lines.map(&:to_s)
    assert_equal "na pasta", document(PAYLOAD).destination
  end

  test "is drawn with the same marks, and with nothing of it read as markup" do
    page = Nokogiri::HTML5.fragment(ApplicationController.render(partial: "gates/document", locals: { document: document(PAYLOAD) }))

    assert_equal document(PAYLOAD).lines.map(&:to_s), page.css("ul li").map(&:text)
    assert_equal "O texto do documento, linha por linha", page.at_css("ul[tabindex='0']")["aria-label"]
  end

  test "names every other part of the payload, one it has no words for by its key" do
    fields = document(PAYLOAD.merge("novo_campo" => { "a" => "\u200B" })).fields.to_h { |label, value| [ label, value.to_s ] }

    assert_equal({ "O que é" => "Documento do Google", "Exportação" => "PUB-0001", "Pasta no Drive" => "não há", "Se ele não voltar, cria outro" => "não",
      "novo_campo" => "{\"a\":\"[U+200B]\"}" }, fields)
    keys = Export.new(code: "PUB-0001", kind: "goal", subject_code: "GOAL-91", destinations: {}).drive.tap { it.define_singleton_method(:content) { "x" } }.payload.keys
    assert_empty (keys - [ "content" ]).reject { I18n.exists?("gates.document.fields.#{it}") }, "a part of an export's payload has no words"
  end

  test "words every kind a document can be, so none shows its key" do
    assert_equal "Documento do Google", document(PAYLOAD).fields.to_h.fetch("O que é").to_s
    assert_not_includes document(PAYLOAD).fields.map { |_, value| value.to_s }, Doors::Attempt::DRIVE_DOC
  end

  test "a one-pager's says apart, above the box, what the send does, and its text is in the box alone" do
    payload = { "kind" => "one_pager", "act" => "make", "agent" => "claude-code", "root" => "pasta-das-oportunidades-demo", "folder" => "pasta-da-encomenda-demo", "code" => "OPP-0091",
      "name" => "One-pager — OPP-0091: Encomendas", "title" => "OPP-0091: Encomendas", "head" => [ %w[ area Área Atendimento ] ], "body" => [ [ "problema", "Problema", "Pedidos se perdem" ] ], "detail" => [ [ "p", "Um caderno" ] ] }
    drawn = document(payload)

    assert_equal Doors::OnePager.sheet(payload).text, drawn.lines.map(&:to_s)
    assert_match(/Cria na pasta desta oportunidade/, drawn.notes.first.to_s)
    assert_empty drawn.notes.map(&:to_s) & drawn.lines.map(&:to_s)
    page = Nokogiri::HTML5.fragment(ApplicationController.render(partial: "gates/document", locals: { document: drawn }))
    assert_equal [ drawn.notes.size, drawn.lines.size ], [ page.css("[data-document-notes] li").size, page.css("ul:not([data-document-notes]) > li").size ]
    assert_nil document(payload.merge("act" => "trash")), "nothing is written: its lines are the gate's own"
  end

  test "is none for a payload of another kind, or with no lines" do
    assert_nil document(PAYLOAD.merge("kind" => "drive_file"))
    assert_nil document(PAYLOAD.merge("content" => "um texto"))
    assert_nil document({ "titulo" => "x" })
  end

  private
    def document(payload) = Gate::Document.of(payload, destination: "na pasta")
end
