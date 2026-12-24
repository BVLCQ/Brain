require "test_helper"

# The rich close (D-02, P4-09): an agent that closes a task on a hard signal says how and with what outcome, links the
# documents that show it, and records the win, or updates the task's own, with its impact. Undoing it takes all of that
# back (D-03), and a watched task never closes alone (G-10).
class Task::RichCloseTest < ActiveSupport::TestCase
  include TaskTestHelper

  IMPACT = "O forno novo dá conta das fornadas de Natal sem turno extra"

  test "closes with how and outcome, links the documents, and records the win with its impact and evidence" do
    task = tasks(:forno_novo)
    rich_close(task)

    assert_equal [ "fechada", "instalado e testado pelo Heitor-demo", "primeira fornada saiu às 5h" ],
      [ task.reload.status, task.closure.how, task.closure.outcome ]
    closed = task.events.find_by!(action: "task_closed")
    win = task.wins.sole
    assert_equal [ %w[ SRC-0902 SRC-0901 ], win.code, evidences(:forno_conferido).id ], closed.particulars.values_at("documents", "win", "evidence_id")
    assert_equal [ "Forno novo instalado", "primeira fornada saiu às 5h", IMPACT, "SRC-0904, SRC-0902, SRC-0901" ],
      [ win.title, win.result, win.impact, win.evidence ]
    assert_equal [ "doc", "SRC-0904", Date.new(2026, 12, 14) ], [ win.prov, win.source, win.delivered_on ]
    assert_equal [ "win_recorded", "agent", win.events.sole.id ], [ win.events.sole.action, win.events.sole.presence, closed.particulars["win_event_id"] ]
  end

  test "names the win after the task when only the impact is given, and records none without either" do
    acting_as(:agent) { tasks(:cardapio).close(evidence: evidences(:commit_cardapio), impact: IMPACT, prov: "observado", source: "git") }
    assert_equal [ "Fechar o cardápio de Natal", nil, "9b2e4d1" ], tasks(:cardapio).wins.sole.then { [ it.title, it.result, it.evidence ] }

    assert_no_difference -> { Win.count } do
      acting_as(:agent) { tasks(:centeio).close(evidence: evidences(:reuniao_obra), outcome: "fornada aprovada", prov: "doc", source: "SRC-0901") }
    end
    assert_not tasks(:centeio).events.sole.particulars.key?("win")
  end

  test "updates the task's own win instead of recording a second one, keeping what it already cited" do
    reopened_by_system(tasks(:farinha))

    assert_no_difference -> { Win.count } do
      acting_as(:agent) { tasks(:farinha).close(evidence: evidences(:forno_conferido), outcome: "trigo e centeio no estoque", impact: IMPACT, prov: "doc", source: "SRC-0904") }
    end

    win = wins(:farinha).reload
    assert_equal [ "Farinha de trigo garantida para dezembro", "trigo e centeio no estoque", IMPACT, "nota fiscal do moinho · SRC-0904" ],
      [ win.title, win.result, win.impact, win.evidence ]
    revised = win.events.sole
    assert_equal [ "win_revised", "Estoque do moinho para o mês inteiro" ], [ revised.action, revised.particulars.dig("before", "result") ]
    assert_equal [ "WIN-0901", revised.id ], tasks(:farinha).events.where(action: "task_closed").sole.particulars.values_at("win", "win_event_id")
  end

  test "refuses a document Brain does not hold, or too many, and writes nothing" do
    assert_no_difference %w[ Event.count Win.count ] do
      error = assert_raises(Brain::Error::Validation) { rich_close(tasks(:forno_novo), documents: [ "SRC-0902", "SRC-9999" ]) }
      assert_equal [ "task_closed: documento 'SRC-9999' não existe — cite o código de um original (SRC-…)", "documents" ], [ error.message, error.details[:field] ]

      too_many = (1..21).map { "SRC-#{it.to_s.rjust(4, "0")}" }
      assert_raises(Brain::Error::Validation) { rich_close(tasks(:forno_novo), documents: too_many) }
    end
    assert tasks(:forno_novo).reload.open?
  end

  test "links each document once, by any form of its code" do
    rich_close(tasks(:forno_novo), documents: [ "SRC-0902", "SRC-0902", "SRC-0901" ])

    assert_equal %w[ SRC-0902 SRC-0901 ], tasks(:forno_novo).events.find_by!(action: "task_closed").particulars["documents"]
  end

  test "never closes a watched task alone, and closes it for the owner and his relay" do
    %i[ agent unattended ].each do |who|
      error = assert_raises(Brain::Error::Validation, who.to_s) do
        acting_as(who) { tasks(:das).close(evidence: evidences(:reuniao_obra), prov: "doc", source: "SRC-0901") }
      end
      assert_equal "task_closed: TASK-0904 está em Observando, que nunca se fecha sozinha — proponha o fechamento ao dono", error.message
    end
    assert_empty Event.all

    acting_as(:relay) { tasks(:das).close(evidence: evidences(:dono_disse)) }
    assert tasks(:das).reload.closed?
  end

  # The undo round-trip (D-03): what the agent did alone comes back in one click, and the redo puts it back.
  test "takes back the close and the win it recorded, and puts both back on the redo" do
    task = tasks(:forno_novo)
    rich_close(task)
    closed = task.events.find_by!(action: "task_closed")
    win = task.wins.sole
    assert_includes Event.done_alone, closed

    reopened = acting_as(:owner) { closed.undo }.sole
    withdrawn = Event.find_by!(action: "win_withdrawn")
    assert task.reload.open?
    assert_nil task.closure
    assert_nil Win.find_by(code: win.code)
    assert_equal [ "task_reopened", closed.id ], [ reopened.action, reopened.undoes_event_id ]
    assert_equal [ "win_withdrawn", win.events.find_by!(action: "win_recorded").id ], [ withdrawn.action, withdrawn.undoes_event_id ]
    assert_equal :undone, closed.undo_state

    acting_as(:owner) { reopened.undo }
    acting_as(:owner) { withdrawn.undo }
    assert task.reload.closed?
    restored = Win.find_by!(code: win.code)
    assert_equal [ win.id, win.title, win.result, win.impact, win.evidence, task, win.delivered_on ],
      [ restored.id, restored.title, restored.result, restored.impact, restored.evidence, restored.ref, restored.delivered_on ]
    assert_equal [ "doc", "SRC-0904" ], [ restored.prov, restored.source ], "the win keeps the agent's provenance, not the undoer's"
    assert Event.standing?(closed.id)

    # The close undoes again after both redos: its win is the same row, so the win's first event still reaches it.
    assert closed.reload.undoable?
    acting_as(:owner) { closed.undo }
    assert task.reload.open?
    assert_nil Win.find_by(code: win.code)
  end

  test "keeps the win the owner changed since, and reopens the task" do
    rich_close(tasks(:forno_novo))
    win = tasks(:forno_novo).wins.sole
    acting_as(:owner) { win.revise(impact: "Fornadas de Natal garantidas") }

    acting_as(:owner) { tasks(:forno_novo).events.find_by!(action: "task_closed").undo }

    assert tasks(:forno_novo).reload.open?
    assert_equal "Fornadas de Natal garantidas", win.reload.impact
  end

  test "takes back the revision the close made to the task's own win" do
    reopened_by_system(tasks(:farinha))
    acting_as(:agent) { tasks(:farinha).close(evidence: evidences(:forno_conferido), impact: IMPACT, prov: "doc", source: "SRC-0904") }

    acting_as(:owner) { tasks(:farinha).events.where(action: "task_closed").sole.undo }

    assert_equal [ "Nenhum dia sem pão na semana do Natal", "nota fiscal do moinho" ], [ wins(:farinha).reload.impact, wins(:farinha).evidence ]
  end

  test "lets neither an agent alone nor an unattended run take back its own close" do
    rich_close(tasks(:forno_novo))
    closed = tasks(:forno_novo).events.find_by!(action: "task_closed")

    assert_no_difference %w[ Event.count Win.count ] do
      assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { closed.undo(prov: "doc", source: "SRC-0904") } }
      assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { closed.undo(prov: "doc", source: "SRC-0904") } }
    end
    assert tasks(:forno_novo).reload.closed?
  end

  test "lets only the owner's voice withdraw a win" do
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { wins(:farinha).withdraw(prov: "doc", source: "SRC-0904") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { wins(:farinha).withdraw(prov: "doc", source: "SRC-0904") } }
    assert Win.exists?(wins(:farinha).id)

    acting_as(:relay) { wins(:farinha).withdraw }
    assert_not Win.exists?(code: "WIN-0901")
  end

  test "closes without a win that is the owner's to bring back, and says so" do
    # His withdrawal speaks for its own ref (blocker B): the close's win would be this task's, the same place.
    acting_as(:owner) { Win.record(title: "Forno novo instalado", ref: tasks(:forno_novo)).withdraw }

    %i[ agent unattended ].each do |who|
      Task.transaction(requires_new: true) do
        task = tasks(:forno_novo).reload
        assert_no_difference(-> { Win.count }) { rich_close(task, who:) }
        closed = task.events.where(action: "task_closed").sole
        assert_equal [ "fechada", nil ], [ task.reload.status, closed.particulars["win"] ]
        assert_match "encerrou", closed.particulars["win_refused"]
        raise ActiveRecord::Rollback
      end
    end

    # A win he withdrew without a ref is another place (blocker B): the close records the title for the task, and its
    # event says the win it made, with the refusal note gone.
    acting_as(:owner) { Win.record(title: "Forno novo religado").withdraw }
    task = Task.find(tasks(:forno_novo).id) # a clean face: the withdrawn attempts above left their note on the cached one
    acting_as(:agent) { rich_close(task, win: "Forno novo religado") }
    won = Win.where(title: "Forno novo religado").sole
    assert_equal tasks(:forno_novo), won.ref
    closed = task.events.where(action: "task_closed").sole
    assert_equal won.code, closed.particulars["win"]
    assert_nil closed.particulars["win_refused"]
  end

  private
    # Reopened, and not by the owner, whose reopening an agent never closes again (#70).
    def reopened_by_system(task) = acting_as(:system) { task.reopen(reason: "faltou conferir o centeio") }

    def rich_close(task, documents: %w[ SRC-0902 src-0901 ], who: :agent, win: "Forno novo instalado")
      acting_as(who) do
        task.close(how: "instalado e testado pelo Heitor-demo", outcome: "primeira fornada saiu às 5h", evidence: evidences(:forno_conferido),
          documents:, win:, impact: IMPACT, prov: "doc", source: "SRC-0904")
      end
    end
end
