require "test_helper"
require_relative "import_test_helper"

# The words he and his agent wrote in Brain 2 beside a record's own fields (P9-01, spec/09 §2): each comes where Brain keeps such
# words, or the report names what stayed in the history. That each is read on a page is test/integration/import_words_test.rb.
class Brain2Import::WordsTest < ActiveSupport::TestCase
  include ImportTestHelper, DiskFixtures

  test "brings each note of a task as a note, with who wrote it, its day and its order" do
    result = bring(instance([ owner_added, task(1), task(2), noted(4, "pedir lenha"), noted(5, "a fornecedora atrasou", by: "agent", date: "2026-11-18"),
      noted(6, "desbloqueada (TASK-0002 fechada)", by: "system").merge("ts" => "ontem"), noted(7, "pedir lenha"), noted(8, " "),
      noted(9, "conferir o alvará", id: "A-0002", status: "fazendo").merge("by" => "alguém") ]))

    assert_equal [ [ "a fornecedora atrasou", "agent", Date.new(2026, 11, 18) ], [ "pedir lenha", "owner", Date.new(2026, 11, 20) ], [ "pedir lenha", "owner", Date.new(2026, 11, 20) ],
      [ "desbloqueada (TASK-0002 fechada)", "system", Date.new(2026, 11, 20) ] ], notes_of("TASK-0001")
    assert_equal [ [ "conferir o alvará", "import", Date.new(2026, 11, 20) ] ], notes_of("TASK-0002")
    assert_equal "fazendo", Task.find_by!(code: "TASK-0002").status
    assert_equal Time.iso8601("2026-11-20T09:00:00-03:00"), TaskNote.where(body: "pedir lenha").first.created_at
    assert_equal [ 5, 5 ], result[:compared]["records"]["notes"]
  end

  test "gives a note whose day nobody can read the time of the import, never one to come, and names it" do
    folder = instance([ owner_added, task(1), noted(3, "sem dia", date: "ontem").merge("ts" => "ontem"), noted(4, "de hoje", date: Current.today.iso8601).merge("ts" => "ontem"), noted(5, "de antes") ])

    before = Time.current
    result = bring(folder)
    assert_equal [ "de antes", "sem dia", "de hoje" ], Task::Page.new("TASK-0001").notes.map(&:body)
    TaskNote.where.not(body: "de antes").pluck(:created_at, :updated_at).flatten.each { assert it.between?(before, Time.current), it.to_s }
    assert_equal [ [ "TASK-0001: data" ] ], named(result, "date_unread")
  end

  test "keeps the provenance of a note with its event, and his word over the agent's" do
    bring(instance([ owner_added, task(1), noted(3, "pedir lenha"), noted(4, "pedir farinha", by: "agent").merge("source" => "chat-demo") ]))
    his, its = Task.sole.notes.order(:id).to_a

    assert_equal [ %w[ declarado chat ], %w[ observado chat-demo ] ], Event.where(action: "v2_action_updated").order(:id).pluck(:prov, :source)
    acting_as(:agent) do
      assert_raises(Brain::Error::GateRequired) { Task.sole.remove_note(his, prov: "observado", source: "chat") }
      Task.sole.remove_note(its, prov: "observado", source: "chat")
    end
    assert_equal [ his ], Task.sole.notes.to_a
  end

  test "tells a note that did not come, one of two alike and one of another hand" do
    folder = instance([ owner_added, task(1), noted(3, "pedir lenha"), noted(4, "pedir lenha") ])

    { "one alike" => ->(note) { note.delete }, "another hand" => ->(note) { note.update_columns(author: "agent") } }.each do |what, change|
      ActiveRecord::Base.transaction do
        just_after(Brain::Extensions::CoreImport, :finish) { change[TaskNote.last] }
        assert_equal [ 2, 1 ], bring(folder)[:compared]["records"]["notes"], what
        raise ActiveRecord::Rollback
      end
    end
  end

  test "names what only the record of a person who went into another said" do
    person = ->(seq, id, **data) { event(seq, "person.added", id:, data: { "name" => id, **data.transform_keys(&:to_s) }) }
    merged = ->(seq, id, **data) { event(seq, "person.merged", id:, data: { "into" => "heitor-demo", **data.transform_keys(&:to_s) }) }
    result = bring(instance([ owner_added, person[2, "heitor-demo", role: "padeiro-chefe"], person[3, "heitor-antigo", role: "padeiro"], person[4, "heitor-igual", role: "padeiro-chefe"],
      person[5, "heitor-dois"], person[6, "heitor-tres", relation: "amigo-demo"], merged[7, "heitor-antigo"], merged[8, "heitor-igual"], merged[9, "heitor-dois", reason: "é a mesma pessoa"], merged[10, "heitor-tres"] ]))

    assert_equal [ [ "heitor-antigo → heitor-demo", "heitor-dois → heitor-demo" ] ], named(result, "person_merged")
    assert_equal "amigo-demo", Person.find_by!(slug: "heitor-demo").relation
  end

  test "names the evidence written with a change of a deliverable, before his yes and after" do
    folder = instance([ owner_added, event(2, "deliverable.updated", id: "PROJ-1.1", data: { "status" => "em-andamento" }), event(3, "deliverable.updated", id: "PROJ-1.1", data: { "status" => "feito", "evidence" => "foto da obra" }) ])

    assert_equal({ "history_deliverable" => 1, "history_deliverable_evidence" => 1 }, counted(folder, "set_aside").select { |rule, _| rule.start_with?("history_deliverable") })
    assert_equal [ [ "PROJ-1.1" ], [ "PROJ-1.1" ] ], named(bring(folder), "history_deliverable", "history_deliverable_evidence")
    assert_not_includes Brain2::Import::Report::QUIET_RULES, "history_deliverable_evidence"
  end

  # Brain 2 keeps his yes to a promotion with the plan's change; one written on the promotion itself is on no page.
  test "names his yes written on a promotion, before his yes and after" do
    promoted = ->(seq, id, **data) { event(seq, "opportunity.promoted", id:, data: { "goal" => "GOAL-1", **data.transform_keys(&:to_s) }) }
    folder = instance([ owner_added, event(2, "area.added", id: "producao", data: { "name" => "Produção" }),
      *[ 1, 2 ].map { event(2 + it, "opportunity.added", id: "OPP-000#{it}", data: { "title" => "Medir #{it}", "area" => "producao" }) },
      promoted[5, "OPP-0001", approval: "pode promover"], promoted[6, "OPP-0002", approval: " "] ])

    assert_equal 1, counted(folder, "set_aside")["promotion_approval"]
    assert_equal [ [ "OPP-0001" ] ], named(bring(folder), "promotion_approval")
    assert_not_includes Brain2::Import::Report::QUIET_RULES, "promotion_approval"
  end

  private
    def task(number)
      event(number + 1, "action.opened", id: "TASK-000#{number}", data: { "title" => "Assar #{number}", "owner" => "voce" })
    end

    def noted(seq, note, id: "TASK-0001", by: "owner", date: "2026-11-20", **data)
      event(seq, "action.updated", id:, by:, date:, data: { "note" => note, **data.transform_keys(&:to_s) })
    end

    def notes_of(code)
      Task::Page.new(code).notes.map { [ it.body, it.author, it.created_at.in_time_zone(Current.zone).to_date ] }
    end
end
