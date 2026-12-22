require "test_helper"

# The `processes` extension (K-02, N-02; Brain 2's `process` commands, portfolio.py and state.Process): a process's
# hours per month are computed from how often it runs, how long one run takes and how many people run it, never taken
# as input.
class Processes::ProcessTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "computes the hours per month as executions per month × duration × executors" do
    assert_equal 21.0, processes_processes(:levain).hours_per_month, "daily (21 runs) × 30 min × 2 executors"
    assert_equal 6.0, processes_processes(:caixa).hours_per_month, "8 runs on demand × 45 min × at least 1 executor"
  end

  test "reads each recurrence as Brain 2's runs per month" do
    process = processes_processes(:levain)

    runs = %w[ diaria semanal quinzenal mensal trimestral ].map { |recurrence| process.tap { it.recurrence = recurrence }.runs_per_month }
    assert_equal [ 21, 4.33, 2.17, 1, 1.0 / 3 ], runs
    process.recurrence = "semanal"
    process.executor_slugs = %w[ heitor-demo marina-demo voce ]
    process.duration_minutes = 60
    assert_equal 12.99, process.hours_per_month
  end

  test "has no hours per month while the recurrence or the duration is missing" do
    process = processes_processes(:levain)

    assert_nil process.tap { it.duration_minutes = nil }.hours_per_month
    assert_nil processes_processes(:caixa).tap { it.per_month = nil }.hours_per_month
    assert_nil processes_processes(:caixa).tap { it.recurrence = nil }.hours_per_month
  end

  test "adds a process with its area and people from any name, and records it" do
    process = acting_as(:owner) do
      Processes::Process.add(title: "Conferir o forno", area: "Cozinha", owner: "eu", executors: [ "Mari-demo", "heitor-demo" ],
        recurrence: "semanal", duration: "1h30", tools: [ "planilha" ], pains: [ "esquece de anotar" ], maturity: 2)
    end

    assert_equal "PROC-0001", process.code
    assert_equal [ "producao", "voce", %w[ marina-demo heitor-demo ], 90 ],
      [ process.area_slug, process.owner_slug, process.executor_slugs, process.duration_minutes ]
    assert_equal 12.99, process.hours_per_month
    assert_equal [ "declarado", "painel" ], [ process.prov, process.source ]

    event = process.events.sole
    assert_equal [ "process_added", "PROC-0001" ], [ event.action, event.code ]
    assert_equal({ "title" => "Conferir o forno", "area" => "producao", "owner" => "voce", "executors" => %w[ marina-demo heitor-demo ],
      "recurrence" => "semanal", "duration_minutes" => 90, "tools" => [ "planilha" ], "pains" => [ "esquece de anotar" ], "maturity" => 2 },
      event.particulars["after"])
  end

  test "makes an agent or an unattended run name the source of a process it records" do
    %i[ agent unattended ].each do |who|
      assert_raises(Brain::Error::Validation, who.to_s) do
        acting_as(who) { Processes::Process.add(title: "Repor farinha", area: "producao", prov: "observado") }
      end
    end

    process = acting_as(:agent) { Processes::Process.add(title: "Repor farinha", area: "producao", **provenance_of(:agent)) }
    assert_equal [ "observado", "SRC-0001" ], [ process.prov, process.source ]
  end

  test "refuses what Brain 2's validation refuses, and records nothing" do
    [
      [ Brain::Error::NotFound, { area: "confeitaria" } ],
      [ Brain::Error::Validation, { recurrence: "anual" } ],
      [ Brain::Error::Validation, { recurrence: "sob-demanda" } ],
      [ Brain::Error::Validation, { recurrence: "por-evento", per_month: 0 } ],
      [ Brain::Error::Validation, { per_month: -2 } ],
      [ Brain::Error::Validation, { duration: "uma hora" } ],
      [ Brain::Error::Validation, { duration: "0m" } ],
      [ Brain::Error::Validation, { maturity: 6 } ],
      [ Brain::Error::Validation, { maturity: 0 } ],
      [ Brain::Error::Validation, { title: " " } ],
      [ Brain::Error::Validation, { title: "Primeira\u2028segunda" } ]
    ].each do |error, changes|
      assert_raises(error, changes.inspect) do
        acting_as(:owner) { Processes::Process.add(**{ title: "Repor farinha", area: "producao" }.merge(changes)) }
      end
    end

    assert_empty Processes::Process.where.not(id: [ processes_processes(:levain).id, processes_processes(:caixa).id ])
    assert_empty Event.all
  end

  test "revises a process with what changed, before and after, and records nothing when nothing changed" do
    process = processes_processes(:caixa)

    acting_as(:owner) { process.revise(recurrence: "mensal", executors: [ "sonia-demo" ], note: "a contadora fecha no dia 5") }
    assert_equal [ "mensal", [ "sonia-demo" ], [ "a contadora fecha no dia 5" ] ], [ process.recurrence, process.executor_slugs, process.notes ]
    assert_equal 0.75, process.hours_per_month

    event = process.events.sole
    assert_equal "process_revised", event.action
    assert_equal({ "recurrence" => "sob-demanda", "executors" => [] }, event.particulars["before"].except("notes"))
    assert_equal({ "recurrence" => "mensal", "executors" => [ "sonia-demo" ] }, event.particulars["after"].except("notes"))

    assert_no_difference -> { Event.count } do
      acting_as(:owner) { process.revise(recurrence: "mensal") }
    end
  end

  test "retires a process with a reason, as the owner's act, and reinstates it" do
    process = processes_processes(:levain)

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { process.retire(reason: " ") } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { process.retire(reason: "virou máquina") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { process.retire(reason: "virou máquina") } }
    assert_equal "ativo", process.reload.status

    acting_as(:relay) { process.retire(reason: "virou máquina") }
    assert_equal [ "aposentado", "virou máquina" ], [ process.status, process.retired_reason ]
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { process.revise(title: "Outro") } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { process.retire(reason: "de novo") } }

    # A retire of a retired process is refused before the gate is asked: that refusal needs nobody's yes, so an agent
    # alone reads it as it is, not as a command waiting at the owner's gate (review of PR #38).
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { process.retire(reason: "de novo") } }
    assert_match(/já está aposentado/, error.message)
    assert_equal "aposentado", process.reload.status

    acting_as(:owner) { process.reinstate }
    assert_equal [ "ativo", nil ], [ process.status, process.retired_reason ]
    assert_equal %w[ process_retired process_reinstated ], process.events.order(:id).pluck(:action)
    assert_equal({ "status" => "aposentado", "retired_reason" => "virou máquina" }, process.events.last.particulars["before"])
  end

  test "finds a process by any form of its code" do
    assert_equal processes_processes(:levain), Processes::Process.find_by_code!("proc-91")
  end

  # The inverses (ADR-0003): each verb's undo is declared on the model, so the toast's Desfazer and the drawer's entry
  # take the change back and the history holds both events.
  test "takes a revision back to the state it recorded before it, the notes included" do
    process = processes_processes(:caixa)
    acting_as(:owner) { process.revise(recurrence: "semanal", duration: "1h30", note: "a contadora fecha no dia 5") }
    revision = process.events.sole

    assert_predicate revision, :undoable?
    undone = acting_as(:owner) { revision.undo }

    assert_equal [ "sob-demanda", 45, [] ], [ process.reload.recurrence, process.duration_minutes, process.notes ]
    assert_equal({ "recurrence" => "semanal", "duration_minutes" => 90, "notes" => [ "a contadora fecha no dia 5" ] }, undone.sole.particulars["before"])
    assert_equal [ "process_revised", revision.id ], [ undone.sole.action, undone.sole.undoes_event_id ]
    assert revision.reload.undone?
    assert_raises(Event::Undoable::Refused) { acting_as(:owner) { revision.undo } }
  end

  test "takes a retirement back and forth, keeping its reason, and the undo of an added process retires it" do
    process = processes_processes(:levain)
    acting_as(:relay) { process.retire(reason: "virou máquina") }
    retired = process.events.order(:id).last

    acting_as(:owner) { retired.undo }
    assert_equal [ "ativo", nil, "process_reinstated" ], [ process.reload.status, process.retired_reason, process.events.order(:id).last.action ]

    acting_as(:owner) { process.events.order(:id).last.undo }
    assert_equal [ "aposentado", "virou máquina" ], [ process.reload.status, process.retired_reason ], "the reason it had comes back"

    added = acting_as(:owner) { Processes::Process.add(title: "Conferir o forno", area: "producao") }
    acting_as(:owner) { added.events.sole.undo }
    assert_equal [ "aposentado", I18n.t("events.undo.reason", action: "process_added") ], [ added.reload.status, added.retired_reason ]

    # The undo of an add is a retirement, an owner act: an agent alone meets the gate.
    other = acting_as(:owner) { Processes::Process.add(title: "Outro", area: "producao") }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { other.events.sole.undo } }
    assert_equal "ativo", other.reload.status
  end

  test "refuses to revert a retired process" do
    process = processes_processes(:caixa)
    acting_as(:owner) { process.revise(recurrence: "semanal") }
    revision = process.events.sole
    acting_as(:owner) { process.retire(reason: "virou máquina") }

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { process.revert(revision.particulars["before"]) } }
    assert_equal "semanal", process.reload.recurrence
  end

  test "answers what its registration is missing, in Brain 2's order, the playbook handed in" do
    assert_equal [ "sem playbook" ], processes_processes(:levain).registration_gaps,
      "owner, recurrence and duration are all there"

    assert_equal [ "sem playbook", "sem responsável" ], process.tap { it.owner_slug = nil }.registration_gaps
    assert_equal [ "sem playbook", "sem recorrência/duração" ], process.tap { it.recurrence = nil }.registration_gaps
    assert_equal [ "sem playbook", "sem recorrência/duração" ], process.tap { it.duration_minutes = nil }.registration_gaps
    assert_equal [ "sem playbook", "sem recorrência/duração" ], process.tap { it.recurrence = "sob-demanda"; it.per_month = nil }.registration_gaps,
      "a counted recurrence needs its count"
    assert_equal [ "sem playbook", "sem responsável", "sem recorrência/duração" ],
      process.tap { it.owner_slug = nil; it.recurrence = nil }.registration_gaps, "Brain 2's order, one line each"
    assert_equal [], process.registration_gaps(playbook: true), "a linked playbook is the caller's fact (DocLink)"
  end

  private
    # A fresh read, so each tap mutates its own copy.
    def process
      Processes::Process.find_by(code: "PROC-0091")
    end
end
