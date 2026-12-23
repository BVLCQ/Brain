require "test_helper"

# The owner's last word on a matter of a record (D-11): what an agent alone or an unattended run may not take back by a direct
# command, and what stays open to them.
class Autonomy::OwnerWordTest < ActiveSupport::TestCase
  include TaskTestHelper

  REFUSED = { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.freeze

  # What he did, the act that takes it back, and one about another matter, which goes through.
  MATTERS = {
    "a person he took off" => [ ->(it) { it.involve("caio-demo"); it.uninvolve("caio-demo") }, ->(it, p) { it.involve("caio-demo", **p) }, ->(it, p) { it.involve("sonia-demo", **p) } ],
    "a person he put on" => [ ->(it) { it.involve("caio-demo") }, ->(it, p) { it.uninvolve("caio-demo", **p) }, ->(it, p) { it.involve("sonia-demo", **p) } ],
    "a blocker he put on" => [ ->(it) { it.add_blocker("TASK-0908") }, ->(it, p) { it.remove_blocker("TASK-0908", **p) }, ->(it, p) { it.add_blocker("TASK-0902", **p) } ],
    "a blocker he took off" => [ ->(it) { it.add_blocker("TASK-0908"); it.remove_blocker("TASK-0908") }, ->(it, p) { it.add_blocker("TASK-0908", **p) }, ->(it, p) { it.add_blocker("TASK-0902", **p) } ],
    "a note he took off" => [ ->(it) { it.remove_note(it.add_note("pedir lenha")) }, ->(it, p) { it.add_note("pedir lenha", **p) }, ->(it, p) { it.add_note("pedir carvão", **p) } ],
    "a note of his" => [ ->(it) { it.add_note("pedir lenha") }, ->(it, p) { it.remove_note(it.notes.find_by!(body: "pedir lenha"), **p) }, ->(it, p) { it.add_note("feito", **p) } ],
    "a title he changed" => [ ->(it) { it.revise({ title: "Conferir a chaminé" }) }, ->(it, p) { it.revise({ title: "Conferir o forno a lenha" }, **p) }, ->(it, p) { it.revise({ effort: "2h" }, **p) } ],
    "an effort he gave" => [ ->(it) { it.revise({ effort: "3h" }) }, ->(it, p) { it.revise({ effort: "" }, **p) }, ->(it, p) { it.revise({ effort: "4h" }, **p) } ]
  }.freeze

  MATTERS.each do |name, (his, back, other)|
    test "keeps #{name} from an agent alone and an unattended run, and nothing about another matter" do
      acting_as(:owner) { his.(task) }
      word = task.owner_events.last

      REFUSED.each do |who, refusal|
        error = assert_no_difference(-> { Event.count }) { assert_raises(refusal, who.to_s) { acting_as(who) { back.(task, provenance_of(who)) } } }
        assert_match "o dono já decidiu o contrário em TASK-0901 (evento #{word.id}) e só ele volta atrás: proponha a ele (proposals.propose), pergunte (questions.ask)", error.message
      end

      acting_as(:agent) { other.(task, provenance_of(:agent)) }
      acting_as(:relay) { back.(task, {}) }
      acting_as(:owner) { his.(task) if name == "a title he changed" }
    end
  end

  test "reads his undo as his word, and his later word over his earlier one" do
    acting_as(:agent) { task.involve("caio-demo", **provenance_of(:agent)) }
    acting_as(:owner) { task.events.last.undo }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { task.involve("caio-demo", **provenance_of(:agent)) } }

    acting_as(:owner) { task.involve("caio-demo"); task.uninvolve("caio-demo"); task.involve("caio-demo") }
    acting_as(:agent) { task.revise({ people: [ "caio-demo", "sonia-demo" ] }, **provenance_of(:agent)) }
    assert_equal %w[ caio-demo sonia-demo ], task.people.map(&:slug).sort & %w[ caio-demo sonia-demo ]
  end

  test "lets an agent take back what an agent did, and close a task the owner only edited" do
    acting_as(:agent) { task.involve("caio-demo", **provenance_of(:agent)) }
    acting_as(:unattended) { task.uninvolve("caio-demo", **provenance_of(:unattended)) }
    acting_as(:owner) { task.revise({ title: "Conferir a chaminé" }) }

    acting_as(:agent) { task.close(evidence: evidences(:forno_conferido), **provenance_of(:agent)) }
    assert_predicate task, :closed?
  end

  test "writes nothing of an edit when one field takes his word back" do
    acting_as(:owner) { task.revise({ title: "Conferir a chaminé" }) }

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { task.revise({ title: "Conferir o forno a lenha", effort: "2h", people: [ "caio-demo" ] }, **provenance_of(:agent)) } }
    assert_equal [ "Conferir a chaminé", 90, [] ], task.then { [ it.title, it.effort_minutes, it.people.map(&:slug) & [ "caio-demo" ] ] }
  end

  # The rule for inverses (#69's second review): no undo, of an agent's own step included, leaves the record as he refused it.
  UNDONE_STEPS = {
    "a title" => %w[ Chaminé Lenha Chaminé ].map { |title| ->(it, p) { it.revise({ title: }, **p) } },
    "a person" => [ ->(it, p) { it.involve("caio-demo", **p) }, ->(it, p) { it.uninvolve("caio-demo", **p) }, ->(it, p) { it.involve("caio-demo", **p) } ],
    "a blocker" => [ ->(it, p) { it.add_blocker("TASK-0908", **p) }, ->(it, p) { it.remove_blocker("TASK-0908", **p) }, ->(it, p) { it.add_blocker("TASK-0908", **p) } ]
  }.freeze

  UNDONE_STEPS.to_a.product(REFUSED.to_a).each do |(name, steps), (who, refusal)|
    test "keeps #{who} from bringing back #{name} he had undone by undoing its own older step" do
      steps.each { |step| acting_as(who) { step.(task, provenance_of(who)) } }
      _, older, last = task.events.order(:id).to_a
      acting_as(:owner) { last.undo }

      assert_raises(refusal) { acting_as(who) { older.undo(**provenance_of(who)) } }
      assert_equal last.id + 1, task.events.maximum(:id), "nothing written"
      acting_as(:owner) { older.undo }
    end
  end

  test "leaves an agent its own new value on a field he gave, and keeps a field he emptied empty" do
    acting_as(:owner) { task.revise({ link: "https://dona.example" }) }
    acting_as(:agent) { task.revise({ link: "https://outra.example" }, **provenance_of(:agent)) }
    assert_equal "https://outra.example", task.reload.link, "a value of its own, over one of his"

    acting_as(:relay) { task.revise({ link: nil }) }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { task.revise({ link: "https://dona.example" }, **provenance_of(:agent)) } }
    assert_nil task.reload.link
  end

  # What he said in Brain 2 counts: its imported events are read by their voice there.
  test "reads a reopening, a close and a drop imported from Brain 2 as his word on keeping a task open" do
    task = tasks(:forno_novo)
    acting_as(:owner) { task.close(how: "feito") }
    closed = task.events.order(:id).last
    assert_not task.reload.kept_open_by_owner?, "his close ended it"

    v2 = ->(action) { Event.create!(closed.attributes.except("id").merge("action" => action, "particulars" => { "v2" => { "by" => "owner" } })) }
    v2.("v2_action_reopened")
    assert_predicate task.reload, :kept_open_by_owner?

    v2.("v2_action_closed")
    refute task.reload.kept_open_by_owner?
    v2.("v2_action_reopened")
    assert_predicate task.reload, :kept_open_by_owner?
    v2.("v2_action_dropped")
    refute task.reload.kept_open_by_owner?
  end

  test "does not bring back a title he replaced in lower case or with a full stop" do
    acting_as(:owner) { task.revise({ title: "Conferir o forno a lenha" }) && task.revise({ title: "Conferir a chaminé" }) }

    [ "conferir o forno a lenha", "Conferir o Forno a Lenha.", "  CONFERIR   O FORNO A LENHA  " ].each do |title|
      assert_raises(Brain::Error::GateRequired, title) { acting_as(:agent) { task.revise({ title: }, **provenance_of(:agent)) } }
    end
    acting_as(:agent) { task.revise({ title: "Conferir o forno a lenha e a chaminé" }, **provenance_of(:agent)) }
    assert_equal "Conferir o forno a lenha e a chaminé", task.reload.title
  end

  test "remembers a value he replaced however long ago, until he gives it again" do
    acting_as(:owner) { %w[ Chaminé Lenha ].each { |title| task.revise({ title: }) } }
    back = -> { acting_as(:agent) { task.revise({ title: "Conferir o forno a lenha" }, **provenance_of(:agent)) } }
    assert_raises(Brain::Error::GateRequired, &back)

    acting_as(:owner) { [ "Conferir o forno a lenha", "Lenha" ].each { |title| task.revise({ title: }) } }
    assert_raises(Brain::Error::GateRequired, &back)
    acting_as(:owner) { task.revise({ title: "Conferir o forno a lenha" }) }
    acting_as(:agent) { task.revise({ title: "Forno" }, **provenance_of(:agent)) }
    back.()
    assert_equal "Conferir o forno a lenha", task.title
  end

  # Every record whose edit keeps the before and after of each field holds the same.
  EDITS = {
    "an area" => [ -> { areas(:producao) }, { name: "Forno e massa" }, :name ],
    "a person" => [ -> { people(:caio_demo) }, { role: "eletricista" }, :role ],
    "a win" => [ -> { wins(:farinha) }, { result: "outra conta" }, :result ],
    "a deliverable" => [ -> { deliverables(:alvenaria) }, { title: "Outra entrega" }, :title ],
    "an original's kind" => [ -> { originals(:slack_forno) }, { kind: "notes" }, :kind ]
  }.freeze

  EDITS.each do |name, (record, change, field)|
    test "keeps the owner's edit of #{name}" do
      record = instance_exec(&record)
      before = record.public_send(field)
      edit = ->(values, p = {}) { record.reload.then { it.is_a?(Original) ? it.reclassify(**values, **p) : it.revise(**values, **p) } }
      acting_as(:owner) { edit.(change) }

      REFUSED.each { |who, refusal| assert_raises(refusal, who.to_s) { acting_as(who) { edit.({ field => before }, provenance_of(who)) } } }
      acting_as(:relay) { edit.({ field => before }) }
      assert_equal before, record.reload.public_send(field)
    end
  end

  private
    def task = Task.find_by_code!("TASK-0901")
end
