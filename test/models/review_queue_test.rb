require "test_helper"

# One review queue over every source, with one item anatomy (E-09; test_review_queue.py::ReviewQueueTests).
class ReviewQueueTest < ActiveSupport::TestCase
  include TaskTestHelper

  # test_queue_aggregates_all_six_sources_and_filters, for the sources Brain 3 has so far.
  test "gathers the open proposals, the open questions and the unjudged pairs, in that order" do
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    queue = ReviewQueue.new

    assert_equal %w[ PROP-0901 PROP-0902 PROP-0904 ASK-0901 ASK-0904 DUPE:TASK-0001:TASK-0901 ], queue.items.map(&:code)
    assert_equal({ "proposal" => 3, "ask" => 2, "dupe" => 1, "export" => 0 }, queue.counts)
    assert_equal [ 6, 1, 1 ], [ queue.total, queue.batch_acceptable, queue.doors ]
  end

  test "leaves out what is settled: rejected or accepted proposals, answered or dropped questions, judged pairs" do
    acting_as(:owner) do
      Task.open(title: "Limpar o forno a lenha").not_duplicate("TASK-0901", reason: "limpar não é conferir")
      proposals(:vitrine_no_plano).reject(reason: "outra obra")
      questions(:empreiteiro).respond(answer: "caio-demo")
      questions(:github_issue).respond(answer: "não liberar")
    end

    assert_equal %w[ PROP-0901 PROP-0904 ], ReviewQueue.new.items.map(&:code)
  end

  test "gives every item one anatomy" do
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    proposal, door, question, permission, pair = ReviewQueue.new.items.values_at(0, 2, 3, 4, 5)

    assert_equal [ "proposal", "“Encomendar o forno novo leva 2h com a visita do fornecedor”",
      "“Na reunião da obra de 10/12, o fornecedor pediu uma visita antes do pedido”",
      "Atualizar TASK-0902 (“Encomendar o forno novo”): “Encomendar o forno novo leva 2h com a visita do fornecedor”",
      "observado", "SRC-0001", Date.new(2026, 12, 11), false, false, proposals(:reestimar_forno_novo) ],
      read(proposal).values_at(:kind, :title, :why, :effect, :prov, :source, :occurred_on, :batch_acceptable, :door, :record)
    assert_equal [ false, true ], [ door.batch_acceptable, door.door ]

    assert_equal [ "ask", "“Quem é [\"]o empreiteiro[\"]?” (2 caracteres marcados entre [ ])", "contexto: SRC-0001", nil, false, false ],
      read(question).values_at(:kind, :title, :why, :effect, :batch_acceptable, :door)

    assert_equal [ "ask", "“O agente não pôde usar mcp__github__get_issue (sem detalhe). Liberar sempre?”",
      "contexto: “allow:mcp__github__get_issue”", nil, "observado", "run-9107", Date.new(2026, 12, 14), false, false, questions(:github_issue) ],
      read(permission).values_at(:kind, :title, :why, :effect, :prov, :source, :occurred_on, :batch_acceptable, :door, :record)

    assert_equal "dupe", pair.kind
    assert_equal "TASK-0001 (“Limpar o forno a lenha”) ↔ TASK-0901 (“Conferir o forno a lenha”) · #{format("%.2f", pair.record.score)}", pair.title.to_s
    assert_equal "título: forno, lenha", pair.why.to_s
    assert_equal [ false, false ], [ pair.batch_acceptable, pair.door ]
  end

  test "names the gate each item's decision goes through" do
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }

    assert_equal({ "PROP-0901" => "confirm", "PROP-0902" => "structural", "PROP-0904" => "exact_payload", "ASK-0901" => "answer",
      "ASK-0904" => "answer", "DUPE:TASK-0001:TASK-0901" => "merge" }, ReviewQueue.new.items.to_h { [ it.code, it.gate ] })
  end

  test "filters by kind and keeps the whole queue's counts for the badges" do
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    all = ReviewQueue.new
    asks = ReviewQueue.new(kind: "ask")

    assert_equal %w[ ASK-0901 ASK-0904 ], asks.items.map(&:code)
    assert_equal [ all.counts, all.total ], [ asks.counts, asks.total ]
    assert_equal %w[ PROP-0901 PROP-0902 ], ReviewQueue.new(kind: "proposal").top(2).map(&:code)
  end

  test "names each kind the way Revisão's address does" do
    assert_equal ReviewQueue::KINDS, ReviewQueue::FILTERS.keys
    assert_equal "ask", ReviewQueue::FILTERS.key("perguntas")
  end

  test "gives each item as pages show it: its age, its page and its source's page when Brain holds the original" do
    proposals(:reestimar_forno_novo).update_column(:source, "SRC-0901")
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    entries = ReviewQueue.new.entries.index_by { it.item.code }

    assert_equal [ 3, "/revisao/PROP-0901", "/documentos/SRC-0901" ], entries["PROP-0901"].to_h.values_at(:age_days, :path, :source_path)
    assert_equal [ 3, "/revisao/ASK-0901", nil ], entries["ASK-0901"].to_h.values_at(:age_days, :path, :source_path)
    assert_equal [ nil, nil, nil ], entries["DUPE:TASK-0001:TASK-0901"].to_h.values_at(:age_days, :path, :source_path)
    assert_equal %w[ ASK-0901 ], ReviewQueue.new.entries([ questions(:empreiteiro).review_item ]).map { it.item.code }
  end

  test "says which item comes after another, and the first after one no longer in the queue" do
    queue = ReviewQueue.new

    assert_equal "PROP-0902", queue.after("PROP-0901").code
    assert_equal "ASK-0904", queue.after("ASK-0901").code
    assert_nil queue.after("ASK-0904")
    assert_equal "PROP-0901", queue.after("ASK-0902").code
  end

  test "refuses a kind it does not have" do
    error = assert_raises(Brain::Error::Validation) { ReviewQueue.new(kind: "desconhecido") }

    assert_equal "tipo de revisão inválido: 'desconhecido' (use proposal, ask, dupe, export)", error.message
    assert_equal 4, error.exit_code
  end

  test "is empty when nothing waits for the owner" do
    acting_as(:owner) do
      proposals(:reestimar_forno_novo).reject(reason: "não")
      proposals(:vitrine_no_plano).reject(reason: "não")
      proposals(:atalho_publico).reject(reason: "não")
      questions(:empreiteiro).drop(reason: "resolvido")
      questions(:github_issue).drop(reason: "não")
    end

    assert ReviewQueue.new.empty?
    assert_equal({ "proposal" => 0, "ask" => 0, "dupe" => 0, "export" => 0 }, ReviewQueue.new.counts)
  end

  private
    # An item with its lines as they are read.
    def read(item) = item.to_h.transform_values { it.is_a?(Gate::Line) ? it.to_s : it }
end
