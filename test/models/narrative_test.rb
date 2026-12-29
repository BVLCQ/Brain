require "test_helper"

# The agent's texts (Brain 2's FRESH/notes): the brief, the week and the recap. Their body is minimal Markdown from an
# agent, untrusted (E-22): kept as written, and escaped where it is shown.
class NarrativeTest < ActiveSupport::TestCase
  include TaskTestHelper

  setup { turn_on "reports" }

  test "writes a brief dated today and records it" do
    narrative = acting_as(:agent) { Narrative.write(kind: "brief", body: "## Hoje\n- TASK-0901", prov: "observado") }

    assert_equal [ "brief", Date.new(2026, 12, 14), "## Hoje\n- TASK-0901" ], [ narrative.kind, narrative.written_on, narrative.body ]

    event = narrative.events.sole
    assert_equal [ "narrative_written", nil, "observado" ], [ event.action, event.code, event.prov ]
    assert_equal({ "kind" => "brief", "written_on" => "2026-12-14" }, event.particulars)
  end

  test "writes a week and a recap, dated when they were written" do
    acting_as(:owner) do
      assert_equal "week", Narrative.write(kind: "week", body: "Semana 51").kind
      assert_equal Date.new(2026, 12, 1), Narrative.write(kind: "recap", body: "Novembro", occurred_on: Date.new(2026, 12, 1)).written_on
    end
  end

  # K-03: they are on the reports of their days, so with no extension that shows them there is nobody to write them for.
  test "refuses the week and the recap while no extension that is on shows them, whoever writes, and keeps what was written" do
    turn_off "reports"

    %w[ week recap ].product(%i[ owner agent unattended ]).each do |kind, who|
      refused = assert_raises(Brain::Error::Validation, "#{kind} #{who}") { acting_as(who) { Narrative.write(kind:, body: "Texto", prov: "observado") } }
      assert_equal "kind", refused.details[:field]
      assert_match(/ligue antes uma extensão que mostre esse texto, como Relatórios/, refused.message)
    end
    assert_equal narratives(:semana), Narrative.latest("week")
    assert acting_as(:unattended) { Narrative.write(kind: "brief", body: "Texto", prov: "sistema") }.persisted?, "the brief is the Core's"
  end

  test "lets the night write the week's text, as Brain 2 did" do
    assert_equal "unattended", acting_as(:unattended) { Narrative.write(kind: "week", body: "Semana 51", prov: "observado") }.events.sole.presence
  end

  test "refuses a kind it does not know, and an empty body" do
    acting_as(:agent) do
      assert_raises(ActiveRecord::RecordInvalid) { Narrative.write(kind: "nota", body: "Sem novidades", prov: "observado") }
      [ nil, "", "  \n", "\u2028\u2029\u0085" ].each do |body|
        assert_raises(ActiveRecord::RecordInvalid, body.inspect) { Narrative.write(kind: "brief", body:, prov: "observado") }
      end
    end
    assert_empty Event.all
  end

  # Brain 2 lets the night write its notes (R01-36); an agent still states its provenance, but a narrative is not a
  # fact, so it needs no source.
  test "lets an unattended run write without a source, never without a provenance" do
    assert_raises(Brain::Error::Validation) { acting_as(:unattended) { Narrative.write(kind: "brief", body: "Sem novidades") } }

    narrative = acting_as(:unattended) { Narrative.write(kind: "brief", body: "Sem novidades", prov: "sistema") }
    assert_equal "unattended", narrative.events.sole.presence
  end

  test "keeps an untrusted body exactly as the agent wrote it" do
    body = "<script>alert(1)</script> **forno**\u2028`código\e[31m vermelho"
    narrative = acting_as(:agent) { Narrative.write(kind: "brief", body:, prov: "observado") }

    assert_equal body, narrative.reload.body
    assert_not narrative.body.html_safe?
  end

  test "reads the latest of a kind" do
    assert_equal narratives(:brief_hoje), Narrative.latest("brief")
    assert_equal narratives(:semana), Narrative.latest("week")
    assert_nil Narrative.latest("recap")

    newer = acting_as(:agent) { Narrative.write(kind: "brief", body: "Brief refeito", prov: "observado") }
    assert_equal newer, Narrative.latest("brief")
  end

  test "reads the latest of some days, their first and their last among them" do
    days = Date.new(2026, 12, 7)..Date.new(2026, 12, 13)
    write = ->(body, date) { acting_as(:agent) { Narrative.write(kind: "week", body:, occurred_on: Date.parse(date), prov: "observado") } }

    assert_nil Narrative.latest("week", on: days), "the one there is, is of the Monday after"
    monday = write.("Segunda", "2026-12-07")
    assert_equal monday, Narrative.latest("week", on: days)
    sunday = write.("Domingo", "2026-12-13")
    write.("Antes", "2026-12-06")
    write.("Terça", "2026-12-08")
    assert_equal sunday, Narrative.latest("week", on: days), "by its day, and not by when it was written"
    assert_equal write.("Domingo, de novo", "2026-12-13"), Narrative.latest("week", on: days)
  end
end
