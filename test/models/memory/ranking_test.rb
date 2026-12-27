require "test_helper"

# The ranking of a recall leg (P5-05), the cases of Brain 2's test_recall_temporal.py: selective decay, contradictions
# without an LLM, explicit supersession, anchors and provenance, and the line format. The day is injected; nothing is
# dropped. The `memory supersede` command and its JSON store are Brain 2's: Brain 3 reads supersession from the decisions.
class Memory::RankingTest < ActiveSupport::TestCase
  Item = Memory::Ranking::Item

  TODAY = Date.new(2026, 12, 14)

  test "takes a little from a state with age, and keeps a decision, an identity and a preference at full weight" do
    items = [
      Item.new(ref: "old-estado", text: "Forno em manutenção na unidade centro", code: "RAW/2026/08/notes/n1.md", on: ago(90), score: 0.90, fact_class: "estado"),
      Item.new(ref: "recent-estado", text: "Forno operando normalmente hoje", code: "RAW/2026/11/notes/n2.md", on: ago(5), score: 0.60, fact_class: "estado"),
      Item.new(ref: "old-decisao", text: "Decidimos usar fermentação natural", code: "DEC-0001", on: ago(365), score: 0.80),
      Item.new(ref: "old-identidade", text: "Dono da Forno & Farinha", code: "PROFILE/owner.md", on: ago(365), score: 0.75),
      Item.new(ref: "old-preferencia", text: "Prefere comunicação direta e objetiva", code: "PROFILE/preferences.md", on: ago(365), score: 0.70)
    ]

    ranked = Memory::Ranking.rank(items, today: TODAY)
    by_ref = ranked.index_by { it.item.ref }

    assert_in_delta 0.25, by_ref["old-estado"].decay, 1e-6
    assert_in_delta 0.90 - 0.75 * Memory::Ranking::AGE_WEIGHT, by_ref["old-estado"].score, 1e-6
    assert_equal by_ref["old-estado"], ranked.first, "how close it is to the question comes before its age"

    %w[ old-decisao old-identidade old-preferencia ].each { assert_equal 1.0, by_ref[it].decay, it }
    assert_equal %w[ decisao identidade preferencia ], %w[ old-decisao old-identidade old-preferencia ].map { by_ref[it].fact_class }
  end

  # The bound holds for any age and any two classes (#367): Brain 2's product of the two had none.
  test "orders by age only results about equally close to the question" do
    weight = Memory::Ranking::AGE_WEIGHT
    ages = [ 0, 1, 16, 45, 400, 4_000 ]
    closer = 0.60

    ages.product(ages, %w[ estado decisao ]).each do |age, other_age, other_class|
      items = [ Item.new(ref: "closer", text: "a", code: "SRC-0001", on: ago(age), score: closer, fact_class: "estado"),
        Item.new(ref: "other", text: "b", code: "SRC-0002", on: ago(other_age), score: closer - weight - 0.001, fact_class: other_class) ]
      assert_equal "closer", Memory::Ranking.rank(items, today: TODAY).first.item.ref, "#{age} days against #{other_age}, #{other_class}"
    end

    old, new = [ ago(90), ago(5) ].map { |on| Item.new(ref: on.iso8601, text: "ata", code: "SRC-0001", on:, score: closer) }
    assert_equal ago(5).iso8601, Memory::Ranking.rank([ old.with(score: closer + weight / 5), new ], today: TODAY).first.item.ref, "of two as close, the newer"
  end

  test "keeps every weight with a half-life of zero or less" do
    assert_equal 1.0, Memory::Ranking.decay("estado", ago(90), half_life: 0, today: TODAY)
    assert_equal 1.0, Memory::Ranking.decay("estado", ago(90), half_life: -10, today: TODAY)
    assert_equal 1.0, Memory::Ranking.decay("estado", nil, today: TODAY)
    assert_equal 1.0, Memory::Ranking.decay("estado", TODAY + 3, today: TODAY), "a fact dated ahead"
    assert_equal 45, Memory::Ranking::HALF_LIFE
  end

  test "reads a fact's class from its code, its tags and its words, a state by default" do
    assert_equal "compromisso", Memory::Ranking.fact_class(Item.new(text: "x", code: "TASK-0001"))
    assert_equal "compromisso", Memory::Ranking.fact_class(Item.new(text: "x", code: "FOCUS-0002"))
    assert_equal "config", Memory::Ranking.fact_class(Item.new(text: "x", code: "config/brain.toml"))
    assert_equal "decisao", Memory::Ranking.fact_class(Item.new(text: "x", code: "SRC-0001", tags: %w[ tipo:decisao ]))
    assert_equal "compromisso", Memory::Ranking.fact_class(Item.new(text: "Combinamos a entrega na sexta", code: "SRC-0001"))
    assert_equal "estado", Memory::Ranking.fact_class(Item.new(text: "x", code: "RAW/misc/nota.md"))
  end

  test "marks two values of one subject's predicate, keeping both, the newer standing" do
    items = [
      Item.new(ref: "loc-old", text: "PROJ-1 local: loja da esquina", code: "RAW/2026/10/meetings/ata-1.md", on: ago(30), score: 0.95),
      Item.new(ref: "loc-new", text: "PROJ-1 local: espaço da galeria", code: "RAW/2026/11/meetings/ata-2.md", on: ago(3), score: 0.85),
      Item.new(ref: "due-old", text: "TASK-0002 prazo: #{ago(10).iso8601}", code: "RAW/2026/10/notes/n1.md", on: ago(30), score: 0.80),
      Item.new(ref: "due-new", text: "TASK-0002 prazo: #{(TODAY + 5).iso8601}", code: "RAW/2026/11/notes/n2.md", on: ago(3), score: 0.78),
      Item.new(ref: "clean-fact", text: "GOAL-1 status: ativo", code: "PLANNING/goals.md", on: ago(3), score: 0.88)
    ]

    ranked = Memory::Ranking.rank(items, today: TODAY)
    assert_equal 5, ranked.size, "nothing is dropped"
    by_ref = ranked.index_by { it.item.ref }

    assert_equal [ "vale", nil ], [ by_ref["loc-new"].status, by_ref["loc-new"].superseded_by ]
    assert_equal [ "supercedado", "loc-new", "proj-1:local" ], [ by_ref["loc-old"].status, by_ref["loc-old"].superseded_by, by_ref["loc-old"].conflict_key ]
    assert_equal "vale", by_ref["due-new"].status
    assert_equal [ "supercedado", "due-new" ], [ by_ref["due-old"].status, by_ref["due-old"].superseded_by ]
    assert_equal [ nil, nil ], [ by_ref["clean-fact"].status, by_ref["clean-fact"].superseded_by ]

    order = ranked.map { it.item.ref }
    assert_operator order.index("loc-new"), :<, order.index("loc-old")
    assert_operator order.index("due-new"), :<, order.index("due-old")
  end

  test "reads a statement only from text shaped like one" do
    target = (TODAY + 14).iso8601
    assert_equal [ "", "", "" ], Memory::Ranking.statement(Item.new(text: "Precisamos definir um prazo logo"))
    assert_equal [ "", "", "" ], Memory::Ranking.statement(Item.new(text: "PROJ-1 precisa de um novo local"))
    assert_equal [ "task-0002", "prazo", target ], Memory::Ranking.statement(Item.new(text: "O prazo da TASK-0002 mudou para #{target}"))
    assert_equal [ "", "", "" ], Memory::Ranking.statement(Item.new(text: ""))
  end

  test "marks what is explicitly superseded, with no words in common" do
    items = [
      Item.new(ref: "fact-old", text: "Vamos abrir de segunda a sexta", code: "RAW/2026/10/notes/horario.md", on: ago(20), score: 0.95),
      Item.new(ref: "fact-new", text: "Atendimento agora inclui sábados de manhã", code: "RAW/2026/11/notes/ajuste.md", on: ago(1), score: 0.70,
        supersedes: "fact-old")
    ]
    by_ref = Memory::Ranking.rank(items, today: TODAY).index_by { it.item.ref }
    assert_equal [ "supercedado", "fact-new" ], [ by_ref["fact-old"].status, by_ref["fact-old"].superseded_by ]
    assert_equal "vale", by_ref["fact-new"].status

    decisions = [ Item.new(ref: "DEC-0901", text: "Manter o forno a lenha", code: "DEC-0901", score: 0.95),
      Item.new(ref: "DEC-0902", text: "Usar um forno misto", code: "DEC-0902", score: 0.70) ]
    ranked = Memory::Ranking.rank(decisions, today: TODAY, supersedes: { "DEC-0901" => "DEC-0902" })
    assert_equal [ [ "DEC-0902", "vale" ], [ "DEC-0901", "supercedado" ] ], ranked.map { [ it.item.code, it.status ] }
  end

  test "ranks a clue with no anchor below an anchored fact, as having no source" do
    items = [ Item.new(ref: "unanchored", text: "Pista solta sem documento", score: 0.99),
      Item.new(ref: "anchored", text: "Fato ancorado na reunião", code: "RAW/2026/11/meetings/ata.md", on: ago(2), score: 0.50) ]

    ranked = Memory::Ranking.rank(items, today: TODAY)
    assert_equal %w[ anchored unanchored ], ranked.map { it.item.ref }
    assert_not ranked.last.grounded
    assert_equal "sem-fonte", ranked.last.prov
    assert_equal "[pista · sem âncora] Pista solta sem documento", Memory::Ranking.line(ranked.last)
  end

  test "reads the date and provenance from the code, the tags and the path" do
    stamp = ago(4).iso8601
    assert_equal({ on: Date.iso8601(stamp), prov: "doc", grounded: true }, Memory::Ranking.anchor(Item.new(text: "x", code: "RAW/2026/11/documents/contrato-#{stamp}.md")))
    assert_equal "observado", Memory::Ranking.anchor(Item.new(text: "y", code: "RAW/2026/11/slack/canal.md"))[:prov]
    assert_equal "declarado", Memory::Ranking.anchor(Item.new(text: "y", code: "SRC-0001", tags: %w[ prov:declarado ]))[:prov]
    assert_equal "observado", Memory::Ranking.anchor(Item.new(text: "y", code: "SRC-0001", prov: "observado", tags: %w[ prov:doc ]))[:prov]
    assert_equal({ on: nil, prov: "sem-fonte", grounded: false }, Memory::Ranking.anchor(Item.new(text: "y", code: "?", on: "2026-02-30")))
  end

  test "words a line for an agent with its date, provenance and status" do
    base = Memory::Ranking.rank([ Item.new(text: "Forno aprovado", code: "SRC-0001", on: ago(1), prov: "observado") ], today: TODAY).sole
    day = ago(1).iso8601

    assert_equal "[memória · em #{day} · observado] Forno aprovado", Memory::Ranking.line(base)
    assert_equal "[memória · em #{day} · observado · vale] Forno aprovado", Memory::Ranking.line(base.with(status: "vale"))
    assert_equal "[memória · em #{day} · observado · supercedado] Forno aprovado", Memory::Ranking.line(base.with(status: "supercedado"))
    assert_equal "[memória · em sem data · doc] Forno aprovado", Memory::Ranking.line(base.with(on: nil, prov: "doc"))
  end

  test "keeps line and paragraph separators of a text when ranking it" do
    text = "forno conferido às 5h\u0085por heitor-demo"
    assert_equal text, Memory::Ranking.rank([ Item.new(text:, code: "SRC-0001") ], today: TODAY).sole.item.text
  end

  private
    def ago(days)
      TODAY - days
    end
end
