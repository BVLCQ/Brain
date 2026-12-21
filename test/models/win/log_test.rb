require "test_helper"

# Every win as Brain 2's model.delivery (Win::Log), the newest first, with the project its ref sits in, the result (said,
# or Brain 2's words for none), the source and its label, and the documents the source names.
class Win::LogTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "answers each win as Brain 2's delivery, the newest first" do
    rows = Win::Log.new.rows

    assert_equal %w[ WIN-0902 WIN-0901 ], rows.map { it.id }
    assert_equal %i[ id title date ref project project_title result evidence impact prov source source_label files ], rows.first.to_h.keys
    assert_equal({ id: "WIN-0902", title: "Vitrine de Natal montada", date: Date.new(2026, 12, 12), ref: nil, project: nil, project_title: nil,
      result: "resultado não declarado", source: "SRC-0001", source_label: "SRC-0001", files: [] }, rows.first.to_h.slice(:id, :title, :date, :ref, :project, :project_title,
      :result, :source, :source_label, :files))
    assert_equal "Estoque do moinho para o mês inteiro", rows.second.result
  end

  test "names the project a win's ref sits in, and the source's document when Brain holds it" do
    win = acting_as(:owner) { Win.record(title: "Forno novo encomendado", ref: tasks(:forno_novo), result: "Pedido feito.", source: "SRC-0901", prov: "declarado", occurred_on: Date.new(2026, 12, 13)) }
    row = Win::Log.new.rows.find { it.id == win.code }

    assert_equal({ ref: "TASK-0902", project: "PROJ-91", project_title: "Reforma da loja", source_label: "Reunião da obra (10/12)" }, row.to_h.slice(:ref, :project, :project_title, :source_label))
    assert_equal [ "SRC-0901" ], row.files.map { it.id }
  end
end
