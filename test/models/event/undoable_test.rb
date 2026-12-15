require "test_helper"

# Event#undo (E-11, D-07; ADR-0001 §5): the declared inverse brings the record back, and records its own events, each
# pointing at the event it undoes.
class Event::UndoableTest < ActiveSupport::TestCase
  include TaskTestHelper

  # change => [ the record, the change ]. The undone event is the change's last on the record.
  CHANGES = {
    edit: [ -> { tasks(:forno) }, ->(task) { task.edit(title: "Outro", priority: "baixa", list: "watching", owner: "marina-demo") } ],
    close: [ -> { tasks(:forno) }, ->(task) { task.close(how: "feito", outcome: "forno a 250 °C") } ],
    drop: [ -> { tasks(:forno) }, ->(task) { task.drop(reason: "não precisa") } ],
    reopen_dropped: [ -> { tasks(:vitrine) }, ->(task) { task.reopen(reason: "voltou") } ],
    park: [ -> { tasks(:forno) }, ->(task) { task.park } ],
    unpark: [ -> { tasks(:centeio) }, ->(task) { task.unpark } ],
    set_due: [ -> { tasks(:orcamento_forno) }, ->(task) { task.set_due("2026-12-20") } ],
    confirm_due: [ -> { tasks(:orcamento_forno) }, ->(task) { task.confirm_due } ],
    clear_due: [ -> { tasks(:orcamento_forno) }, ->(task) { task.clear_due } ],
    add_blocker: [ -> { tasks(:forno) }, ->(task) { task.add_blocker(tasks(:das)) } ],
    remove_blocker: [ -> { tasks(:forno_novo) }, ->(task) { task.remove_blocker(tasks(:orcamento_forno)) } ],
    involve: [ -> { tasks(:forno) }, ->(task) { task.involve("heitor-demo") } ],
    uninvolve: [ -> { tasks(:cardapio) }, ->(task) { task.uninvolve("marina-demo") } ],
    add_note: [ -> { tasks(:forno) }, ->(task) { task.add_note("Pedir lenha.") } ],
    remove_note: [ -> { tasks(:forno) }, ->(task) { task.remove_note(task_notes(:forno_rachadura)) } ],
    not_duplicate: [ -> { tasks(:forno) }, ->(task) { task.not_duplicate(tasks(:forno_novo), reason: "um confere, o outro compra") } ],
    supersede: [ -> { decisions(:vespera_natal) }, ->(decision) { decision.supersede(reason: "mudou o plano") } ],
    reinstate: [ -> { decisions(:forno_lenha) }, ->(decision) { decision.reinstate(reason: "voltou a valer") } ],
    revise_win: [ -> { wins(:vitrine_natal) }, ->(win) { win.revise(impact: "Vende da calçada", result: "Fila na porta") } ],
    discard: [ -> { originals(:slack_forno) }, ->(original) { original.discard(reason: "conversa repetida") } ],
    reclassify: [ -> { originals(:manual_forno) }, ->(original) { original.reclassify(kind: "misc", reference: false) } ]
  }.freeze

  CHANGES.each do |name, (record, change)|
    test "undoes #{name} with its inverse" do
      record = instance_exec(&record)
      before = state_of(record)

      acting_as(:owner) { instance_exec(record, &change) }
      done = record.events.order(:id).last
      assert_not_equal before, state_of(record.reload), "#{name} changed nothing"

      undoing = acting_as(:owner) { done.undo }

      assert_equal before, state_of(record.reload)
      assert_predicate undoing, :any?
      assert undoing.all? { it.undoes_event_id == done.id }
      assert done.undone?
    end
  end

  test "closes a reopened task again as its closing recorded" do
    task = tasks(:forno)
    acting_as(:owner) { task.close(how: "conferido com o Heitor-demo", outcome: "forno a 250 °C", occurred_on: Date.new(2026, 12, 12)) }
    closed = state_of(task.reload)
    acting_as(:owner) { task.reopen(reason: "esfriou") }

    acting_as(:owner) { task.events.order(:id).last.undo }

    assert_equal closed.except("updated_at"), state_of(task.reload).except("updated_at")
  end

  test "undoes a merge from the task that stays, and the duplicate comes back" do
    keep, dup = tasks(:forno), tasks(:forno_novo)
    acting_as(:owner) { dup.merge(into: keep, title: "Conferir e trocar o forno") }

    acting_as(:owner) { keep.events.where(action: "task_merged").sole.undo }

    assert dup.reload.open?
    assert_equal "Conferir o forno a lenha", keep.reload.title
  end

  test "writes a removed artifact again from what its removal recorded" do
    artifact = acting_as(:owner) { Artifact.write(original: originals(:slack_forno), kind: "conector", title: "Conversa do forno", people: [ "heitor-demo" ]) }
    acting_as(:owner) { artifact.remove }
    removal = Event.where(action: "artifact_removed").sole

    rewritten = acting_as(:owner) { removal.undo }.sole

    assert_equal [ "artifact_written", removal.id ], [ rewritten.action, rewritten.undoes_event_id ]
    assert_equal [ "Conversa do forno", %w[ heitor-demo ] ], [ originals(:slack_forno).reload.artifact.title, originals(:slack_forno).artifact.people.map(&:slug) ]
  end

  test "refuses to undo twice" do
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole
    acting_as(:owner) { parked.undo }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { parked.undo } }
    assert_equal "task_parked: já foi desfeito", error.message
  end

  test "refuses what is irreversible, with its reason" do
    token = acting_as(:owner) { AccessToken.issue(scopes: %w[ read ]) }
    acting_as(:owner) { token.revoke }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { token.events.order(:id).last.undo } }
    assert_equal "access_token_revoked: não se desfaz — a revoked token stays revoked: the agent is given a new one", error.message
  end

  test "refuses a fact with no inverse, and an event no model declared" do
    decision = acting_as(:owner) { Decision.make(title: "Abrir aos domingos", decided_by: "eu") }
    loose = Event.create!(action: "oven_checked", presence: "owner", actor_kind: "owner", occurred_on: Current.today)

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { decision.events.sole.undo } }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { loose.undo } }
    assert_equal "oven_checked: não há como desfazer isto", error.message
  end

  # D-03: the owner undoes what the agent did alone with one click; the agent alone cannot reopen what it closed.
  test "answers to the policy for whoever undoes" do
    acting_as(:agent) { tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    closing = tasks(:forno).events.sole

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { closing.undo(prov: "observado") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { closing.undo(prov: "observado") } }
    assert_not closing.undone?

    reopening = acting_as(:relay) { closing.undo(reason: "o card voltou para Em andamento") }.sole
    assert_equal [ "task_reopened", "o card voltou para Em andamento", "pode registrar" ],
      [ reopening.action, reopening.particulars["reason"], reopening.quote ]
  end

  test "undoes with the undoer's provenance, and records a default reason" do
    acting_as(:agent) { tasks(:forno).add_note("Pedir lenha.", prov: "observado") }

    removal = acting_as(:agent) { tasks(:forno).events.sole.undo(prov: "observado") }.sole
    assert_equal [ "task_note_removed", "observado", "agent" ], [ removal.action, removal.prov, removal.presence ]

    acting_as(:owner) { tasks(:forno).close }
    reopening = acting_as(:owner) { tasks(:forno).events.order(:id).last.undo }.sole
    assert_equal "desfeito (task_closed)", reopening.particulars["reason"]
  end

  test "rolls the inverse back with its events when it is refused" do
    acting_as(:owner) { tasks(:forno).add_note("Pedir lenha.") }
    noted = tasks(:forno).events.sole
    acting_as(:owner) { tasks(:forno).remove_note(tasks(:forno).notes.find_by!(body: "Pedir lenha.")) }

    assert_raises(ActiveRecord::RecordNotFound) { acting_as(:owner) { noted.undo } }
    assert_not noted.undone?
  end

  private
    def state_of(record)
      record.attributes.except("updated_at").merge(
        case record
        when Task
          { people: record.people.pluck(:slug).sort, blocked_by: record.blocked_by.pluck(:code).sort, unblocks: record.unblocks.pluck(:code).sort,
            notes: record.notes.pluck(:body).sort, closure: record.closure&.attributes&.slice("how", "outcome", "closed_on"),
            pairs: record.duplicate_pairs.pluck(:other_id) }
        else {}
        end)
    end
end
