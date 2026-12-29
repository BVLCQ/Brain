require "test_helper"

# The requests that write a one-pager in an empty Google Doc (P6-06c, Doors::OnePager::Layout), run on a body that counts as the Docs API does.
class Doors::OnePager::LayoutTest < ActiveSupport::TestCase
  PAYLOAD = { "title" => "OPP-0091: Encomendas 🥖 de Natal", "head" => [ [ "area", "Área", "Atendimento" ], [ "tipo", "Tipo", "Novo processo" ], [ "status", "Status", "Ideia" ] ],
    "body" => [ [ "problema", "Problema", "Pedidos se perdem 📱\nno telefone" ], [ "ganho", "Ganho esperado", "não consta" ] ],
    "detail" => [ [ "h3", "Proposta" ], [ "p", "Um caderno 🥐 no balcão." ], [ "ul", "anotar" ], [ "ul", "conferir" ], [ "h4", "Passos" ], [ "ol", "abrir" ], [ "ol", "fechar" ], [ "p", "Fim" ] ] }.freeze

  test "leaves in the Doc its text in the order it is read, with each value in its named range" do
    body = written(PAYLOAD)

    assert_equal spaceless(layout.text), spaceless(body.text)
    assert_equal layout.ranges.sort, body.ranges.sort
    assert_equal({ "brain:titulo" => "OPP-0091: Encomendas 🥖 de Natal", "brain:area" => "Atendimento", "brain:tipo" => "Novo processo", "brain:status" => "Ideia",
      "brain:problema" => "Pedidos se perdem 📱\nno telefone", "brain:ganho" => "não consta" }, layout.ranges.index_with { body.in_range(it) })
  end

  test "gives each line its style, and none to what is beside it" do
    body = written(PAYLOAD)

    assert_equal [ PAYLOAD["title"] ], body.styled("HEADING_1")
    assert_equal %w[ Resumo Detalhamento ], body.styled("HEADING_2")
    assert_equal [ "Proposta" ], body.styled("HEADING_3")
    assert_equal [ "Passos" ], body.styled("HEADING_4")
    assert_equal %w[ anotar conferir ], body.styled("BULLET_DISC_CIRCLE_SQUARE")
    assert_equal %w[ abrir fechar ], body.styled("NUMBERED_DECIMAL_ALPHA_ROMAN")
    assert_equal [ "Área", "Tipo", "Status", "Problema", "Ganho esperado" ], body.bold
  end

  test "says where the text of each row of the second table begins, and puts new ones first, between, after one another and last" do
    before = written(PAYLOAD)
    found = before.marked.index_by { it[:name].delete_prefix("brain:") }.slice("problema", "ganho")
    table = found["ganho"][:table]
    assert_equal found.transform_values { it.values_at(:row, :start) }, layout.offsets.transform_values { |places| places.map { it + table } }
    assert_equal found["ganho"][:table_end], layout.ending + table

    adds = [ [ "topo", "Topo 🥐", "no alto", nil ], [ "um", "Um", "duas 📱\nlinhas", "problema" ], [ "dois", "Dois", "b", "um" ], [ "fim", "Fim", "c", "ganho" ] ]
    whole = PAYLOAD.merge("body" => Doors::OnePager::Layout.joined(PAYLOAD["body"], adds))
    assert_equal %w[ topo problema um dois ganho fim ], whole["body"].map(&:first)

    before.apply JSON.parse(JSON.generate(layout.adding(adds, table:)))
    fresh = written(whole)
    assert_equal [ fresh.text, fresh.bold, fresh.marked.sort_by { it[:name] } ], [ before.text, before.bold, before.marked.sort_by { it[:name] } ], "as if it had been written with them"
  end

  test "reads simple Markdown line by line, with nothing hidden and no mark left" do
    assert_equal [ [ "h3", "Proposta" ], [ "p", "Leia o guia (https://padaria.example/guia) hoje" ], [ "ul", "um" ], [ "ul", "dois" ], [ "ol", "três" ], [ "h4", "Fim" ] ],
      Doors::OnePager::Layout.lines("## Proposta\r\n\r\nLeia o **[guia](https://padaria.example/guia)** `hoje`\n- um\n* dois\u2028 1. três\n#### Fim\n\u200B\n** **\uE000")
    [ nil, "", " \n ", "\u200B" ].each { assert_empty Doors::OnePager::Layout.lines(it) }
    assert_equal "a b", Doors::OnePager::Layout.plain(" a\u0085\u0007b\uE000 ")
    assert_nil Doors::OnePager::Layout.cell("\n\u200B\n")
    assert_equal "a\nb", Doors::OnePager::Layout.cell("a\r\n\r\n b ")
  end

  private
    def layout(payload = PAYLOAD) = Doors::OnePager::Layout.new(payload)
    def written(payload) = FakeDocBody.new.tap { it.apply(JSON.parse(JSON.generate(layout(payload).requests))) }
    def spaceless(text) = text.gsub(/\s/, "")
end
