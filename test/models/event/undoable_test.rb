require "test_helper"

# Event#undo (E-11, D-07; ADR-0001 §5): the declared inverse brings the record back, and records its own events, each
# pointing at the event it undoes.
class Event::UndoableTest < ActiveSupport::TestCase
  include TaskTestHelper

  # change => [ the record, the change, the event to undo ]. The undone event is the change's last on the record, but where it names one.
  CHANGES = {
    edit: [ -> { tasks(:forno) }, ->(task) { task.edit(title: "Outro", priority: "baixa", list: "watching", owner: "marina-demo") } ],
    close: [ -> { tasks(:forno) }, ->(task) { task.close(how: "feito", outcome: "forno a 250 °C") } ],
    drop: [ -> { tasks(:forno) }, ->(task) { task.drop(reason: "não precisa") } ],
    # A task he was doing, or waiting on, is that again (P3-16).
    close_doing: [ -> { tasks(:cardapio) }, ->(task) { task.close(how: "feito") } ],
    close_waiting: [ -> { tasks(:orcamento_forno) }, ->(task) { task.close(how: "feito") } ],
    drop_doing: [ -> { tasks(:cardapio) }, ->(task) { task.drop(reason: "não precisa") } ],
    merge_doing: [ -> { tasks(:cardapio) }, ->(task) { task.merge(into: tasks(:forno)) }, -> { tasks(:forno).events.find_by!(action: "task_merged") } ],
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

  CHANGES.each do |name, (record, change, event)|
    test "undoes #{name} with its inverse" do
      record = instance_exec(&record)
      before = state_of(record)

      acting_as(:owner) { instance_exec(record, &change) }
      done = event ? instance_exec(&event) : record.events.order(:id).last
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

  # The drop and the reopening are parts of the pair's own acts: each alone would leave the two tasks half unified.
  test "undoes a merge's drop and an unmerging's reopening only through the pair's own event, which it names" do
    keep, dup = tasks(:forno), tasks(:cardapio)
    before = [ keep, dup ].map { state_of(it) }
    acting_as(:owner) { dup.merge(into: keep) }
    merged = [ keep, dup ].map { state_of(it.reload) }
    merge, drop = last_event(keep, "task_merged"), last_event(dup, "task_dropped")

    assert_part_of merge, drop
    assert_equal merged, [ keep, dup ].map { state_of(it.reload) }
    acting_as(:owner) { merge.undo }
    assert_equal before, [ keep, dup ].map { state_of(it.reload) }

    unmerge = last_event(keep, "task_unmerged")
    assert_part_of unmerge, last_event(dup, "task_reopened")
    acting_as(:owner) { unmerge.undo }
    assert_equal merged, [ keep, dup ].map { state_of(it.reload) }
    assert_part_of last_event(keep, "task_merged"), last_event(dup, "task_dropped")
    acting_as(:owner) { last_event(keep, "task_merged").undo }
    assert_equal before, [ keep, dup ].map { state_of(it.reload) }
  end

  # What an older Brain let him do: the drop undone alone. The way back is that undo's own line, then the merge's.
  test "brings back a pair left half unified, through the undo of its drop and then the merge" do
    keep, dup = tasks(:forno), tasks(:cardapio)
    before = [ keep, dup ].map { state_of(it) }
    acting_as(:owner) { dup.merge(into: keep) }
    drop = last_event(dup, "task_dropped")
    acting_as(:owner) { Current.set(undoing: drop) { dup.reopen(reason: "desfeito", as: "fazendo") } }

    reopening = last_event(dup, "task_reopened")
    assert_equal :undoable, reopening.undo_state
    acting_as(:owner) { reopening.undo }
    assert_part_of last_event(keep, "task_merged"), last_event(dup, "task_dropped")
    acting_as(:owner) { last_event(keep, "task_merged").undo }
    assert_equal before, [ keep, dup ].map { state_of(it.reload) }
  end

  test "gives back the status from before the merge when he reopened the duplicate in between and took that back" do
    keep, dup = tasks(:forno), tasks(:cardapio)
    before = [ keep, dup ].map { state_of(it) }
    assert_equal "fazendo", dup.status
    acting_as(:owner) { dup.merge(into: keep) }
    acting_as(:owner) { dup.reload.reopen(reason: "não era a mesma") }
    acting_as(:owner) { last_event(dup, "task_reopened").undo }

    acting_as(:owner) { last_event(keep, "task_merged").undo }
    assert_equal before, [ keep, dup ].map { state_of(it.reload) }
  end

  # Merged, reopened by him, set to Aguardando and dropped by him as a duplicate of the same task: that drop is his.
  test "undoes on its own the drop he made after a merge he had reopened, which gives back the status he had set" do
    keep, dup = tasks(:forno), tasks(:cardapio)
    his = drop_again_after_a_merge(dup, keep)

    assert_equal :undoable, his.undo_state
    acting_as(:owner) { his.undo }
    assert_equal [ "aguardando", nil ], [ dup.reload.status, dup.duplicate_of ]

    acting_as(:owner) { last_event(dup, "task_reopened").undo }
    assert_equal :undoable, last_event(dup, "task_dropped").undo_state, "the redo of his drop is his"
  end

  test "undoes a merge under his own later drop, taken back and made again included, to the status he had set" do
    keep, dup = tasks(:forno), tasks(:cardapio)
    before = state_of(keep)
    drop_again_after_a_merge(dup, keep)
    acting_as(:owner) { dup.reload.reopen(reason: "não era") }
    acting_as(:owner) { last_event(dup, "task_reopened").undo }

    acting_as(:owner) { last_event(keep, "task_merged").undo }
    assert_equal [ "aguardando", nil, before ], [ dup.reload.status, dup.duplicate_of, state_of(keep.reload) ]
    assert_nil Event.where(action: "task_dropped").order(:id).second.undo_state
  end

  test "gives each merge of a pair merged twice its own drop, and leaves him the one between" do
    keep, dup = tasks(:forno), tasks(:cardapio)
    his = drop_again_after_a_merge(dup, keep)
    acting_as(:owner) { dup.reload.reopen(reason: "não era") }
    acting_as(:owner) { dup.reload.merge(into: keep.reload) }

    first, second = keep.events.where(action: "task_merged").order(:id).to_a
    drops = dup.events.where(action: "task_dropped").order(:id).to_a
    assert_equal [ drops.first.id, his.id, drops.last.id ], drops.map(&:id)
    assert_equal({ drops.first.id => first, drops.last.id => second }, Event.undone_through(drops))
  end

  test "undoes on its own a drop as a duplicate that no merge made, one of a pair since taken apart included" do
    keep, dup = tasks(:forno), tasks(:cardapio)
    acting_as(:owner) { dup.merge(into: keep) }
    acting_as(:owner) { last_event(keep, "task_merged").undo }
    acting_as(:owner) { dup.reload.drop(reason: "é a mesma", duplicate_of: keep) }

    acting_as(:owner) { last_event(dup, "task_dropped").undo }
    assert_equal :undoable, last_event(dup, "task_reopened").undo_state
    acting_as(:owner) { last_event(dup, "task_reopened").undo }
    assert_equal [ "descartada", keep ], [ dup.reload.status, dup.duplicate_of ]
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
    token = acting_as(:owner) { AccessToken.issue(name: "Claude Code", scopes: %w[ read ]) }
    acting_as(:owner) { token.revoke }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { token.events.order(:id).last.undo } }
    assert_equal "access_token_revoked: não se desfaz — um token revogado continua revogado: o agente recebe um novo", error.message
  end

  test "refuses a fact with no inverse, and an event no model declared" do
    brief = acting_as(:owner) { Narrative.write(kind: "brief", body: "## Hoje\n- Conferir o forno") }
    loose = Event.create!(action: "oven_checked", presence: "owner", actor_kind: "owner", occurred_on: Current.today)

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { brief.events.sole.undo } }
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
    assert_equal "desfeito", reopening.particulars["reason"]
  end

  test "rolls the whole change back when one of its events is refused" do
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }
    acting_as(:owner) { token.revoke }
    revoked = token.events.order(:id).last

    error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { Event.undo_together([ revoked, parked ]) } }

    assert_equal :irreversible, error.key
    assert_not parked.undone?, "the park stayed undone when the other event was refused"
    assert tasks(:forno).reload.parked?
  end

  test "undoes what one request recorded together, the newest first" do
    acting_as(:owner) { tasks(:forno).add_note("Pedir lenha.") }
    acting_as(:owner) { tasks(:forno).park }
    noted, parked = tasks(:forno).events.order(:id).to_a

    assert_predicate parked, :undoable?
    assert_predicate noted, :superseded?
    assert_not noted.undoable?
    assert noted.undoable?(ignoring: [ parked.id ]), "what goes with it does not supersede it"

    undone = acting_as(:owner) { Event.undo_together([ noted, parked ]) }

    assert_equal %w[ task_unparked task_note_removed ], undone.map(&:action)
    assert_not tasks(:forno).reload.parked?
    assert_empty tasks(:forno).notes.where(body: "Pedir lenha.")
    assert_predicate noted, :undone?
    assert_predicate parked, :undone?
  end

  # The stack rule (E-11): an undo writes over the record as it stands, so it never goes on a change the record has since
  # changed again. Undoing the later change first opens the earlier one.
  test "refuses to undo what the record changed after, and opens it once the later change is undone" do
    acting_as(:owner) { tasks(:forno).edit(title: "Conferir o forno a gás") }
    edit = tasks(:forno).events.order(:id).last
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.order(:id).last

    assert_predicate edit, :superseded?
    assert_equal :superseded, edit.undo_refusal
    error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { edit.undo } }
    assert_equal "task_updated: o registro mudou depois disso; desfazer escreveria por cima da mudança mais nova", error.message
    assert_equal "Conferir o forno a gás", tasks(:forno).reload.title

    acting_as(:owner) { parked.undo }
    assert_not_predicate edit, :superseded?
    acting_as(:owner) { edit.undo }
    assert_equal "Conferir o forno a lenha", tasks(:forno).reload.title
  end

  test "counts an event of another record, and an undo of a newer change, as no change after" do
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.order(:id).last

    acting_as(:owner) { tasks(:centeio).unpark }
    acting_as(:owner) { tasks(:forno).add_note("Pedir lenha.") }
    acting_as(:owner) { tasks(:forno).events.order(:id).last.undo }

    assert_not parked.superseded?
    assert_predicate parked, :undoable?
  end

  test "undoes an undo, and the change it took back stands again" do
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole
    unparking = acting_as(:owner) { parked.undo }.sole
    assert_predicate parked, :undone?
    assert_not_predicate parked, :undoable?
    assert_equal :undone, parked.undo_state
    assert_predicate unparking, :undoable?

    acting_as(:owner) { unparking.undo }

    assert tasks(:forno).reload.parked?
    assert_not_predicate parked, :undone?, "the undo of it was undone, so it stands again"
    assert_predicate parked, :undoable?
    assert_predicate unparking, :undone?
    assert_equal [ parked.id, unparking.id ], Event.where(undoes_event_id: [ parked.id, unparking.id ]).order(:id).map(&:undoes_event_id)
  end

  # The review of #272: an undo of the undo of e2 wrote C over u1, a newer change, and the history then said e1 and e2
  # both stood while the title said B. A later undo of something older than an event changed its record after it, so it
  # supersedes it like any change; at every step the title is what the standing changes make it.
  test "applies an undo only to the newest standing state, so the history and the record never disagree" do
    task = tasks(:forno)
    a = task.title
    acting_as(:owner) { task.edit(title: "B") }
    e1 = task.events.order(:id).last
    acting_as(:owner) { task.reload.edit(title: "C") }
    e2 = task.events.order(:id).last
    agrees = -> { assert_equal({ [] => a, [ e1.id ] => "B", [ e1.id, e2.id ] => "C" }.fetch(Event.standing(e1.id, e2.id)), task.reload.title) }
    agrees.()

    u2 = acting_as(:owner) { e2.undo }.sole
    agrees.()
    u1 = acting_as(:owner) { e1.undo }.sole
    agrees.()
    assert_equal a, task.title

    assert_equal :superseded, u2.undo_refusal, "u1 took the record back past u2"
    assert_nil u2.undo_state
    assert_no_difference("Event.count") do
      error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { u2.undo } }
      assert_equal :superseded, error.key
    end
    agrees.()

    acting_as(:owner) { u1.undo }
    agrees.()
    assert_equal "B", task.title
    assert_equal [ :undoable, :undone, :undone, :undoable ], [ e1, e2, u1, u2 ].map(&:undo_state), "with u1 undone, u2 stands as the newest change"

    acting_as(:owner) { u2.undo }
    agrees.()
    assert_equal "C", task.title
  end

  # After park → undo → redo, the park and the redo both offer Desfazer: either takes the park back, and the other is then
  # stale and refused, never applied over it.
  test "takes a redone change back by the redo's Desfazer, and the original's is then undone" do
    parked, unparking, reparking = park_undo_redo
    assert_equal [ :undoable, :undone, :undoable ], [ parked, unparking, reparking ].map(&:undo_state)

    acting_as(:owner) { reparking.undo }

    assert_not tasks(:forno).reload.parked?
    assert_equal [ :undone, :undone ], [ parked, reparking ].map(&:undo_state)
    assert_equal :already_undone, parked.undo_refusal
  end

  test "takes a redone change back by the original's Desfazer, and the redo's is then stale" do
    parked, _, reparking = park_undo_redo

    acting_as(:owner) { parked.undo }

    assert_not tasks(:forno).reload.parked?
    assert_equal :undone, parked.undo_state
    assert_nil reparking.undo_state, "the original's undo came after the redo"
    assert_equal :superseded, reparking.undo_refusal
    assert_no_difference("Event.count") { assert_raises(Event::Undoable::Refused) { acting_as(:owner) { reparking.undo } } }
  end

  test "returns only the events this undo recorded" do
    parked, unparking, = park_undo_redo

    again = acting_as(:owner) { parked.undo }

    assert_equal 1, again.size
    assert_equal [ "task_unparked", parked.id ], [ again.sole.action, again.sole.undoes_event_id ]
    assert_not_equal unparking, again.sole
  end

  # The check and the write are one transaction (IMMEDIATE in SQLite), so no write comes between them, whoever calls
  # #undo: nothing is read before it opens (in a test, the savepoint inside the test's own transaction).
  test "checks the event inside the transaction that undoes it" do
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole
    statements = []
    record = ->(*, payload) { statements << payload[:sql] }

    ActiveSupport::Notifications.subscribed(record, "sql.active_record") { acting_as(:owner) { parked.undo } }

    assert_match(/\A(SAVEPOINT|BEGIN)/, statements.first)
    assert_predicate parked, :undone?
  end

  test "answers the same for many events at once as for each alone" do
    acting_as(:owner) { tasks(:forno).edit(title: "Conferir o forno a gás") }
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.order(:id).last
    unparking = acting_as(:owner) { parked.undo }.sole
    acting_as(:owner) { unparking.undo }
    acting_as(:owner) { tasks(:centeio).unpark }
    acting_as(:owner) { tasks(:centeio).events.order(:id).last.undo }
    acting_as(:owner) { tasks(:cardapio).add_note("Trocar o pão de centeio.") }
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }
    acting_as(:owner) { token.revoke }
    acting_as(:owner) { decisions(:vespera_natal).supersede(reason: "mudou o plano") }
    2.times { Event.create!(action: "health_originals_repaired", eventable_type: "Health::Fix", presence: "owner", actor_kind: "owner", occurred_on: Current.today) }
    Event.create!(action: "oven_checked", presence: "owner", actor_kind: "owner", occurred_on: Current.today)
    events = Event.order(:id).to_a

    batch = Event.undo_states(events)

    alone = events.to_h do |event|
      act = event.declared_act
      [ event.id, (if act&.irreversible then :irreversible elsif act&.undo.nil? then nil elsif event.undone? then :undone elsif !event.superseded? then :undoable end) ]
    end
    assert_equal alone, batch
    assert_equal %i[ irreversible undoable undone ], batch.values.compact.uniq.sort
    assert_includes batch.values, nil
  end

  test "judges an event of an area with no record among the events of its own action" do
    first = Event.create!(action: "health_originals_repaired", eventable_type: "Health::Fix", presence: "owner", actor_kind: "owner", occurred_on: Current.today)
    other = Event.create!(action: "health_storage_repaired", eventable_type: "Health::Fix", presence: "owner", actor_kind: "owner", occurred_on: Current.today)
    Event.create!(action: "health_originals_repaired", eventable_type: "Health::Fix", presence: "owner", actor_kind: "owner", occurred_on: Current.today)

    assert_predicate first, :superseded?
    assert_not_predicate other, :superseded?
  end

  # The models that answer act_of by hand, not through Eventable's `acts`, and the events each records.
  HAND_DECLARED = EventActions::HAND_DECLARED

  test "words every irreversible declaration in the locale" do
    Rails.application.eager_load!
    declared = ApplicationRecord.descendants.select { it.respond_to?(:declared_acts) && it.include?(Eventable) && it.name }.flat_map do |model|
      model.declared_acts.filter_map { |verb, act| "#{model.event_prefix}_#{verb}" if act.irreversible }
    end
    declared += Health::Fix.registry.filter_map { |check, fix| "health_#{check}_repaired" if fix.act.irreversible }
    declared += HAND_DECLARED.flat_map { |model, actions| actions.select { model.constantize.act_of(it)&.irreversible } }

    assert_operator declared.size, :>=, 15
    assert_empty declared.reject { I18n.exists?("events.undo.irreversible.#{it}", :"pt-BR") }, "declared with no reason in the locale"
    assert_empty I18n.t("events.undo.irreversible", locale: :"pt-BR").keys.map(&:to_s) - declared, "a reason in the locale for no declaration"
  end

  test "words every declaration that is undone on another page, and no other" do
    Rails.application.eager_load!
    declared = ApplicationRecord.descendants.select { it.include?(Eventable) && it.name }.flat_map do |model|
      model.declared_acts.filter_map { |verb, act| "#{model.event_prefix}_#{verb}" if act.elsewhere }
    end

    assert_includes declared, "door_setting_folder_made"
    assert_equal declared.sort, I18n.t("events.undo.elsewhere", locale: :"pt-BR").keys.map(&:to_s).sort
  end

  test "knows every model that answers act_of by hand, and each of its events" do
    hand = Rails.root.join("app/models").glob("**/*.rb").filter_map do |path|
      path.relative_path_from(Rails.root.join("app/models")).to_s.delete_suffix(".rb").camelize if path.read.match?(/def (self\.)?act_of\b/)
    end

    assert_equal [ "Concerns::Eventable", "Health::Fix", *HAND_DECLARED.keys ].sort, hand.sort
    HAND_DECLARED.each { |model, actions| actions.each { assert model.constantize.act_of(it), "#{model}: #{it} is not declared" } }
  end

  private
    # The park of TASK-0901, its undo, and the undo of that undo (a redo).
    def park_undo_redo
      acting_as(:owner) { tasks(:forno).park }
      parked = tasks(:forno).events.sole
      unparking = acting_as(:owner) { parked.undo }.sole
      reparking = acting_as(:owner) { unparking.undo }.sole
      assert tasks(:forno).reload.parked?

      [ parked, unparking, reparking ]
    end

    def last_event(task, action) = task.events.where(action:).order(:id).last

    def drop_again_after_a_merge(dup, keep)
      acting_as(:owner) { dup.merge(into: keep) }
      acting_as(:owner) { dup.reload.reopen(reason: "não era a mesma") }
      acting_as(:owner) { dup.edit(status: "aguardando") }
      acting_as(:owner) { dup.drop(reason: "é a mesma, sim", duplicate_of: keep) }
      last_event(dup, "task_dropped")
    end

    def assert_part_of(whole, part)
      assert_nil part.undo_state
      refusal = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { part.undo } }
      assert_equal [ :part_of_merge, [ whole ] ], [ refusal.key, refusal.changes ]
      assert_match(/unificação de duas tarefas.*#{whole.code} \(#{whole.action}, evento #{whole.id}\)/, refusal.message)
      assert_equal :undoable, whole.undo_state
    end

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
