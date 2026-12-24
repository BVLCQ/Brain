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
        assert_match "o dono já decidiu o contrário em TASK-0901 (evento #{word.id}) e só ele volta atrás. Para pedir: proposals.propose com ", error.message
        assert_equal [ "mudar-decisao", word.id ], error.details[:propose].values_at(:kind, :event)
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

  test "cites his newest word when a command takes back several" do
    names = %w[ pintor-demo rolo-demo ]
    person = people(:caio_demo)
    acting_as(:system) { person.revise(aliases: names) }
    acting_as(:owner) { names.each { |name| person.reload.revise(aliases: person.aliases.map(&:name) - [ name ]) } }

    [ names, names.reverse ].each do |aliases|
      error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { person.reload.revise(aliases:, **provenance_of(:agent)) } }
      assert_includes error.message, "(evento #{person.owner_events.last.id})"
    end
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

  # What he approved in a merge was written by the merge, not by the task's own commands (the second review of #70).
  LINK = "https://dona.example/forno"

  # Who merges the duplicate into the one that stays, and how it is his.
  MERGES = {
    "his own merge" => -> { acting_as(:owner) { dup.merge(into: keep, title: "Forno a lenha") } },
    "a merge relayed with his words" => -> { acting_as(:relay) { dup.merge(into: keep, title: "Forno a lenha") } },
    "his acceptance of a proposed merge" => -> {
      proposal = acting_as(:agent) { Proposal.propose(kind: "unificar-acao", target: dup, into: keep, summary: "São a mesma", evidence: "o pedido", **provenance_of(:agent)) }
      acting_as(:owner) { proposal.accept }
    },
    "his redo of the merge he undid" => -> { acting_as(:owner) { dup.merge(into: keep, title: "Forno a lenha"); 2.times { keep.events.order(:id).last.undo } } }
  }.freeze

  # What the merge gave, and the command that takes it back.
  GIVEN = {
    "the title" => ->(p) { keep.revise({ title: "Conferir o forno a lenha" }, **p) },
    "the link" => ->(p) { keep.revise({ link: "" }, **p) },
    "the person" => ->(p) { keep.uninvolve("caio-demo", **p) },
    "the blocker" => ->(p) { keep.remove_blocker("TASK-0904", **p) },
    "the blocker it moved on another task" => ->(p) { third.remove_blocker(keep, **p) },
    "the duplicate as that task's blocker" => ->(p) { third.add_blocker(dup, **p) },
    "the note" => ->(p) { keep.remove_note(keep.notes.order(:id).last, **p) }
  }.freeze

  MERGES.each do |name, merge|
    test "keeps what #{name} gave from an agent alone and an unattended run" do
      give_the_duplicate_what_a_merge_moves
      instance_exec(&merge)
      assert_equal [ LINK, true, true, [ keep.code ] ],
        [ keep.link, keep.people.exists?(slug: "caio-demo"), keep.blocked_by.exists?(code: "TASK-0904"), third.blocked_by.map(&:code) & [ keep.code, dup.code ] ]

      # A proposal and a redo carry no title of his.
      GIVEN.except(*("the title" unless keep.title == "Forno a lenha")).each do |what, back|
        REFUSED.each do |who, refusal|
          assert_no_difference(-> { Event.count }, "#{what}, #{who}") do
            assert_raises(refusal, "#{what}, #{who}") { acting_as(who) { instance_exec(provenance_of(who), &back) } }
          end
        end
      end
      acting_as(:agent) { keep.revise({ title: "Forno do salão", effort: "2h" }, **provenance_of(:agent)) }
      acting_as(:relay) { GIVEN.values_at("the link", "the person", "the blocker", "the blocker it moved on another task").each { instance_exec({}, &it) } }
    end
  end

  test "keeps what his undoing of a merge took off, of its link, person and blocks" do
    give_the_duplicate_what_a_merge_moves
    acting_as(:owner) { dup.merge(into: keep) }
    acting_as(:owner) { keep.events.order(:id).last.undo }

    back = { "the link" => ->(p) { keep.revise({ link: LINK }, **p) }, "the person" => ->(p) { keep.involve("caio-demo", **p) },
      "the blocker" => ->(p) { keep.add_blocker("TASK-0904", **p) }, "the block of another task" => ->(p) { third.add_blocker(keep, **p) },
      "the duplicate's block" => ->(p) { third.remove_blocker(dup, **p) } }
    back.to_a.product(REFUSED.to_a).each do |(what, act), (who, refusal)|
      assert_raises(refusal, "#{what}, #{who}") { acting_as(who) { instance_exec(provenance_of(who), &act) } }
    end
    acting_as(:relay) { back.each_value { instance_exec({}, &it) } }
  end

  # His word goes with the value, wherever an agent's merge takes it (the third review of #70).
  test "keeps what he set on a duplicate through two merges by an agent, and lets go of it once one is undone" do
    [ keep, dup, third ].each { it.update_columns(due_on: nil, link: nil, project_id: nil, deliverable_id: nil) }
    acting_as(:owner) { dup.edit(link: "https://velho.example"); dup.edit(link: LINK, list: "waiting", owner: "sonia-demo"); dup.involve("caio-demo"); dup.add_blocker("TASK-0903") }
    merge = ->(from, into) { acting_as(:agent) { from.merge_or_propose(into:, decider: yes_decider, **provenance_of(:agent)) } }
    back = [ ->(it, p) { it.revise({ link: "" }, **p) }, ->(it, p) { it.revise({ link: "https://velho.example" }, **p) }, ->(it, p) { it.uninvolve("caio-demo", **p) },
      ->(it, p) { it.uninvolve("sonia-demo", **p) }, ->(it, p) { it.remove_blocker("TASK-0903", **p) } ]
    refused = ->(on) {
      back.product(REFUSED.to_a).each { |act, (who, refusal)| assert_raises(refusal) { acting_as(who) { act.(Task.find(on.id), provenance_of(who)) } } }
    }

    merge.(dup, keep)
    refused.(keep)
    merge.(keep, third)
    assert_equal [ LINK, third ], [ third.link, keep.duplicate_of ]
    refused.(third)

    acting_as(:relay) { third.events.where(action: "task_merged").last.undo }
    assert_nil third.link
    # It had this blocker by nobody's word before the merge, so it is an agent's to take off again.
    acting_as(:agent) { third.remove_blocker("TASK-0903", **provenance_of(:agent)) }
    refused.(keep)
  end

  test "holds no word of his in a merge that was not his" do
    give_the_duplicate_what_a_merge_moves
    dup.update_columns(due_on: nil, due_suggested: false, due_reason: nil)
    acting_as(:agent) { dup.merge_or_propose(into: keep, decider: yes_decider, **provenance_of(:agent)) }
    assert_equal keep, dup.duplicate_of

    acting_as(:agent) { keep.uninvolve("caio-demo", **provenance_of(:agent)); third.remove_blocker(keep, **provenance_of(:agent)) }
    assert_empty keep.owner_words + third.owner_words
  end

  test "leaves standing a mark of his that ends the matter, and takes a new one over any other" do
    deliverable = deliverables(:vitrine_nova)
    acting_as(:owner) { deliverable.mark("em-andamento") }
    acting_as(:agent) { deliverable.mark("feito", **provenance_of(:agent)) }
    assert_equal "feito", deliverable.state, "his progress mark waits for the done one"

    acting_as(:owner) { deliverable.mark("cancelado") }
    %w[ nao-iniciado em-andamento feito ].each do |state|
      REFUSED.each { |who, refusal| assert_raises(refusal, "#{who} #{state}") { acting_as(who) { deliverable.reload.mark(state, **provenance_of(who)) } } }
    end
    acting_as(:relay) { deliverable.reload.mark("em-andamento") }
    assert_equal "em-andamento", deliverable.state
  end

  test "judges a list name by name, however it is written" do
    person = people(:caio_demo)
    revise = ->(who, *aliases) { acting_as(who) { person.reload.revise(aliases:, **(who == :owner ? {} : provenance_of(who))) } }
    revise.(:owner, "Pintor da Obra", "Pintór")
    revise.(:owner, "Pintor da Obra")

    assert_raises(Brain::Error::GateRequired) { revise.(:agent, "Pintor da Obra", "PINTOR") }
    assert_raises(Brain::Error::GateRequired) { revise.(:agent, "Ajudante") }
    revise.(:agent, "Pintor da Obra", "Ajudante")
    revise.(:agent, "Pintor da Obra")
    assert_equal [ "Pintor da Obra" ], person.reload.aliases.map(&:name)

    revise.(:owner, "Pintor da Obra", "Pintór")
    revise.(:owner, "Pintor da Obra", "Pintór", "Azulejista")
    assert_raises(Brain::Error::GateRequired) { revise.(:agent, "Pintor da Obra", "Azulejista") }
  end

  test "tells an original brought back from the discard from one brought back from its processing" do
    original = originals(:manual_forno)
    acting_as(:agent) { original.discard(reason: "repetido", **provenance_of(:agent)) }
    acting_as(:owner) { original.events.last.undo }
    original.reload
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { original.discard(reason: "repetido", **provenance_of(:agent)) } }

    # What he brought it back for.
    acting_as(:agent) { original.reload.write_artifact(kind: "documento", title: "Manual do forno", **provenance_of(:agent)) }
    acting_as(:agent) { original.process(**provenance_of(:agent)) }
    assert_predicate original, :processed?

    acting_as(:owner) { original.events.where(action: "original_processed").last.undo }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { original.reload.process(**provenance_of(:agent)) } }
  end

  test "keeps an extension he turned off, with what needs it, off for an agent, whatever way it is asked" do
    acting_as(:owner) { Extension.turn_on("opportunities") }
    acting_as(:owner) { Extension.find_by!(name: "opportunities").turn_off }

    REFUSED.each do |who, refusal|
      error = assert_raises(refusal) { acting_as(who) { Extension.turn_on("opportunities", **provenance_of(who)) } }
      assert_match(/opportunities \(evento \d+\)|proibido no noturno/, error.message)
    end
    assert_not Extension.find_by!(name: "opportunities").enabled

    acting_as(:relay) { Extension.turn_on("opportunities") }
    acting_as(:unattended) { Extension.find_by!(name: "opportunities").turn_off(**provenance_of(:unattended)) }
    acting_as(:agent) { Extension.turn_on("opportunities", **provenance_of(:agent)) }
    assert Extension.find_by!(name: "opportunities").enabled, "what an agent turned off, an agent turns on"
  end

  test "takes again a change to his profile that he discarded and then brought back" do
    profile = acting_as(:owner) { Profile.current.revise(name: "Você (demo)", role: "sócio") }
    propose = -> { acting_as(:agent) { profile.propose(role: "padeiro", **provenance_of(:agent)) } }
    propose.()
    acting_as(:owner) { profile.discard_proposal }
    assert_raises(Brain::Error::GateRequired) { propose.() }

    acting_as(:owner) { profile.events.order(:id).last.undo }
    assert_nothing_raised { profile.reload && propose.() }
  end

  test "keeps a change he discarded though he brought back another" do
    profile = acting_as(:owner) { Profile.current.revise(name: "Você (demo)", role: "sócio") }
    propose = ->(role) { acting_as(:agent) { profile.reload.propose(role:, **provenance_of(:agent)) } }
    %w[ padeiro caixa ].each { |role| propose.(role); acting_as(:owner) { profile.discard_proposal } }
    acting_as(:owner) { profile.events.order(:id).last.undo }

    assert_raises(Brain::Error::GateRequired) { propose.("padeiro") }
    assert_nothing_raised { propose.("caixa") }
  end

  test "keeps a change to his profile he discarded, however it is written and whatever comes with it" do
    profile = acting_as(:owner) { Profile.current.revise(name: "Você (demo)", role: "sócio") }
    propose = ->(**changes) { acting_as(:agent) { profile.reload.propose(**changes, **provenance_of(:agent)) } }
    %w[ padeiro caixa ].each { |role| propose.(role:); acting_as(:owner) { profile.discard_proposal } }

    [ { role: "Padeiro." }, { role: "padeiro", about: "faz pão" } ].each { |changes| assert_raises(Brain::Error::GateRequired, changes.inspect) { propose.(**changes) } }
    propose.(role: "confeiteiro", about: "faz pão")
  end

  test "asks again a question that an agent dropped, and not one he did" do
    ask = -> { acting_as(:agent) { Question.ask(text: "Trocar a lenha?", **provenance_of(:agent)) } }
    acting_as(:agent) { ask.().drop(reason: "resolvida", **provenance_of(:agent)) }
    again = ask.()
    assert_equal "aberta", again.status

    acting_as(:owner) { again.drop(reason: "não") }
    assert_raises(Brain::Error::GateRequired) { ask.() }
  end

  test "closes a task on Observando by his yes to the closing an agent proposes" do
    watched = Task.find_by_code!("TASK-0904")
    acting_as(:agent) do
      assert_match "proponha o fechamento", assert_raises(Brain::Error::Validation) { watched.close(evidence: evidences(:forno_conferido), **provenance_of(:agent)) }.message
      Proposal.propose(kind: "fechar-acao", target: watched, summary: "Fechar", evidence: "pago", **provenance_of(:agent))
    end.then { |proposal| acting_as(:owner) { proposal.accept } }

    assert_equal "fechada", watched.reload.status
  end

  test "keeps a transcription he took away from coming back" do
    original = acting_as(:owner) { Original.capture(io: StringIO.new("um áudio"), filename: "conversa.m4a") }
    acting_as(:owner) { original.transcribe("Sobre o forno.") && original.forget_transcription }

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { original.transcribe("Sobre o forno, de novo.", **provenance_of(:agent)) } }
  end

  test "refuses, in the opening itself, a task he closed from the same original and one he dropped from any" do
    open = ->(source, who = :agent) { acting_as(who) { Task.open(title: "Pagar o DAS", prov: "observado", source:, not_duplicate_of: Task.all.to_a) } }
    first = open.("SRC-0904")
    acting_as(:owner) { first.close }

    REFUSED.each { |who, refusal| assert_raises(refusal) { open.("src-904", who) } }
    assert_equal "aberta", open.("SRC-0901").status, "next month's has the same title"

    acting_as(:owner) { Task.last.drop(reason: "não pago mais") }
    REFUSED.each { |who, refusal| assert_match("encerrou", assert_raises(refusal) { open.("SRC-0905", who) }.message) }
  end

  test "records again a win that went only with the close he took back" do
    acting_as(:agent) { task.close(evidence: evidences(:forno_conferido), win: "Forno conferido", **provenance_of(:agent)) }
    acting_as(:owner) { task.events.where(action: "task_closed").last.undo }
    acting_as(:owner) { task.close }
    win = acting_as(:agent) { Win.record(title: "Forno conferido", ref: "TASK-0901", **provenance_of(:agent)) }

    acting_as(:owner) { win.withdraw }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Win.record(title: "forno CONFERIDO", ref: "TASK-0901", **provenance_of(:agent)) } }
    acting_as(:agent) { Win.record(title: "Forno conferido", **provenance_of(:agent)) } # his word was for TASK-0901: nowhere else
    acting_as(:agent) { Win.record(title: "Outra entrega", ref: "TASK-0901", **provenance_of(:agent)) }
  end

  private
    def task = Task.find_by_code!("TASK-0901")
    def keep = task
    def dup = Task.find_by_code!("TASK-0908")
    def third = Task.find_by_code!("TASK-0902")

    def yes_decider
      verdict = Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "a mesma", provider: "x", model: "m", input_tokens: nil, output_tokens: nil)
      Struct.new(:verdict) { def available? = true; def same_task?(*) = verdict }.new(verdict)
    end

    def give_the_duplicate_what_a_merge_moves
      acting_as(:agent) do
        dup.revise({ link: LINK, people: [ "caio-demo" ], blocked: [ "TASK-0904" ] }, **provenance_of(:agent))
        third.add_blocker(dup, **provenance_of(:agent))
      end
    end
end
