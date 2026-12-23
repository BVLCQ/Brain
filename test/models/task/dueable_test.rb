require "test_helper"

# Due dates (G-09): a firm due, or the agent's suggestion with its reason, purple until the owner confirms it.
class Task::DueableTest < ActiveSupport::TestCase
  include TaskTestHelper, UndoVoice

  test "sets a firm due from the owner, whatever was there" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) { task.set_due("sex") }

    assert_equal [ Date.new(2026, 12, 18), false, nil ], [ task.due_on, task.due_suggested, task.due_reason ]
    event = task.events.sole
    assert_equal "task_due_set", event.action
    assert_equal({ "due_on" => "2026-12-16", "due_suggested" => true, "due_reason" => "Caio-demo prometeu o orçamento na reunião de 10/12" },
      event.particulars["before"])
    assert_equal({ "due_on" => "2026-12-18", "due_suggested" => false, "due_reason" => nil }, event.particulars["after"])
  end

  # "Any owner due is firm": the owner's word, typed or relayed, is a declaration.
  test "makes every due the owner gives firm, at opening too" do
    { owner: "Assar o pão de queijo", relay: "Assar a broa de milho" }.each do |who, title|
      task = acting_as(who) { Task.open(title:, due_on: "amanhã") }

      assert_equal [ Date.new(2026, 12, 15), false ], [ task.due_on, task.due_suggested ], who
    end
  end

  test "lets the agent suggest a due with the reason it rests on" do
    task = tasks(:orcamento_forno)
    acting_as(:agent) { task.suggest_due("2026-12-17", reason: "o bombeiro visita no dia 18", prov: "doc", source: "SRC-0003") }

    assert_equal [ Date.new(2026, 12, 17), true, "o bombeiro visita no dia 18" ], [ task.due_on, task.due_suggested, task.due_reason ]
    assert task.due_suggested?
    assert_equal "task_due_suggested", task.events.sole.action
  end

  # #69: whatever the caller says of it, the due nobody's word stands behind is a suggestion.
  test "makes every due an agent alone or an unattended run opens a task with a suggestion" do
    { agent: "Pedir lenha", unattended: "Assar a broa de milho" }.each do |who, title|
      task = acting_as(who) { Task.open(title:, due_on: "+3d", due_reason: "o estoque acaba na quinta", **provenance_of(who)) }

      assert_equal [ Date.new(2026, 12, 17), true, "o estoque acaba na quinta" ], [ task.due_on, task.due_suggested, task.due_reason ], who
    end
  end

  # G-09: suggested only when there is context to base it on.
  test "refuses a suggestion without a reason, or a reason without a suggestion" do
    task = tasks(:orcamento_forno)
    %i[ agent unattended ].each do |who|
      [ nil, "", "\u2028\u2029\u0085" ].each do |reason|
        [ -> { task.suggest_due("2026-12-17", reason:, **provenance_of(who)) }, -> { task.revise({ due: "2026-12-17", due_reason: reason }, **provenance_of(who)) },
          -> { Task.open(title: "Pedir lenha", due_on: "2026-12-17", due_reason: reason, **provenance_of(who)) } ].each do |call|
          error = assert_raises(Brain::Error::Validation, "#{who} #{reason.inspect}") { acting_as(who, &call) }
          assert_equal "due_reason", error.details[:field]
          assert_match "repasse a fala literal dele (quote)", error.message
        end
      end
    end

    { agent: [ nil, "" ], owner: [ nil, "2026-12-17" ], relay: [ "", "2026-12-17" ] }.each do |who, dues|
      dues.each do |due|
        [ -> { task.revise({ due:, due_reason: "o estoque acaba" }, **provenance_of(who)) },
          -> { Task.open(title: "Pedir lenha", due_on: due, due_reason: "o estoque acaba", **provenance_of(who)) } ].each do |call|
          error = assert_raises(Brain::Error::Validation, "#{who} #{due.inspect}") { acting_as(who, &call) }
          assert_equal "due_reason", error.details[:field]
        end
      end
    end
    assert_empty Event.all
  end

  # #69: sending the suggested date again is no yes of the owner's.
  test "never makes a suggestion firm when it is sent again, and keeps a new reason for it" do
    task = tasks(:orcamento_forno)
    before = task.due_state

    %i[ agent unattended ].each do |who|
      [ {}, { due_reason: "" }, { due_reason: before[:due_reason].upcase } ].each do |reason|
        acting_as(who) { task.revise({ due: "2026-12-16", **reason }, **provenance_of(who)) }
      end
    end
    assert_equal before, task.reload.due_state
    assert_empty task.events

    acting_as(:unattended) { task.revise({ due: "2026-12-16", due_reason: "o Caio-demo confirmou por e-mail" }, **provenance_of(:unattended)) }
    assert_equal [ Date.new(2026, 12, 16), true, "o Caio-demo confirmou por e-mail" ], task.reload.due_state.values
  end

  test "keeps a firm due as it is, and an agent's date waits beside it as a proposal the owner accepts" do
    %i[ agent unattended ].zip(%w[ 2026-12-21 2026-12-22 ]).each do |who, on|
      task = tasks(:forno)
      acting_as(who) { task.revise({ title: "Conferir o forno (#{who})", due: on, due_reason: "a lenha chega antes, #{who}" }, **provenance_of(who)) }

      assert_equal [ Date.new(2026, 12, 18), false, nil ], task.reload.due_state.values, who
      assert_equal "Conferir o forno (#{who})", task.title, "the rest of the edit is written"
      proposal = task.due_proposals.sole
      assert_equal [ "mudar-prazo", Date.iso8601(on), "a lenha chega antes, #{who}" ], [ proposal.kind, proposal.due_on, proposal.evidence ]
      assert_equal "Mudar o prazo de TASK-0901 para #{Date.iso8601(on).strftime("%d/%m/%Y")}, no lugar de 18/12/2026 · TASK-0901 (Conferir o forno (#{who}))", proposal.effect
      assert_predicate proposal.review_item, :batch_acceptable
    end
    assert_equal %w[ aberta obsoleta ], tasks(:forno).proposals.where(kind: "mudar-prazo").pluck(:status).sort, "the newer date took the place of the older"

    %i[ agent unattended ].each { |who| assert_raises(Brain::Error) { acting_as(who) { tasks(:forno).due_proposals.sole.accept } } }
    acting_as(:owner) { tasks(:forno).due_proposals.sole.accept }
    assert_equal [ Date.new(2026, 12, 22), false, nil ], tasks(:forno).reload.due_state.values
    assert_empty tasks(:forno).due_proposals
  end

  test "records nothing for the firm date sent again, nor for the proposed one" do
    acting_as(:agent) do
      tasks(:forno).revise({ due: "2026-12-18" }, **provenance_of(:agent))
      assert_empty Event.all

      2.times { tasks(:forno).revise({ due: "2026-12-21", due_reason: "a lenha chega" }, **provenance_of(:agent)) }
    end
    assert_equal %w[ proposal_opened ], Event.pluck(:action)
  end

  test "puts a new reason for the waiting date in the place of the old one" do
    [ "a lenha chega", "o fornecedor confirmou a lenha" ].each { |reason| acting_as(:agent) { tasks(:forno).suggest_due("2026-12-21", reason:, **provenance_of(:agent)) } }

    assert_equal "o fornecedor confirmou a lenha", tasks(:forno).due_proposals.sole.evidence
  end

  test "refuses an agent alone and an unattended run a firm due of theirs, and taking off the owner's" do
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      [ -> { tasks(:forno).clear_due(**provenance_of(who)) }, -> { tasks(:forno).revise({ due: "", title: "Outro" }, **provenance_of(who)) },
        -> { tasks(:forno).set_due("2026-12-21", **provenance_of(who)) }, -> { tasks(:orcamento_forno).set_due("2026-12-16", **provenance_of(who)) } ].each do |call|
        error = assert_raises(refusal, who.to_s) { acting_as(who, &call) }
        assert_match(/sugira .* com o motivo \(due_reason\)/, error.message)
      end
    end
    assert_empty Event.all
    assert_equal [ Date.new(2026, 12, 18), "Conferir o forno a lenha" ], tasks(:forno).reload.then { [ it.due_on, it.title ] }
  end

  # His ruling of 2026-12-22: what he turned down does not come back for the same reason; a new one may be put to him.
  test "refuses the date and the reason the owner turned down, and takes them with a new reason" do
    task, reason = tasks(:orcamento_forno), tasks(:orcamento_forno).due_reason
    again = ->(who, text) { acting_as(who) { task.reload.revise({ due: "2026-12-16", due_reason: text }, **provenance_of(who)) } }

    acting_as(:relay) { task.clear_due }
    %i[ agent unattended ].each { |who| assert_raises(Brain::Error::Validation, who.to_s) { again.(who, " #{reason.upcase} ") } }
    acting_as(:agent) { task.reload.suggest_due("2026-12-19", reason: "a loja abre", **provenance_of(:agent)) }
    assert_raises(Brain::Error::Validation, "another suggestion in between changes nothing") { again.(:agent, reason) }

    acting_as(:owner) { task.reload.set_due("2026-12-23") }
    assert_raises(Brain::Error::Validation, "nor does it come back as a proposal") { again.(:agent, reason) }
    again.(:agent, "o Caio-demo adiantou")
    waiting = task.due_proposals.sole
    acting_as(:owner) { waiting.reject(reason: "prefiro o dia 23") }
    assert_raises(Brain::Error::Validation) { again.(:agent, "o Caio-demo adiantou") }
  end

  test "refuses again a proposed date the owner accepted and then changed" do
    suggest = -> { acting_as(:agent) { tasks(:forno).reload.suggest_due("2026-12-21", reason: "a lenha chega", **provenance_of(:agent)) } }
    suggest.()
    acting_as(:owner) { tasks(:forno).due_proposals.sole.accept }
    suggest.()
    acting_as(:owner) { tasks(:forno).reload.set_due("2026-12-23") }

    assert_raises(Brain::Error::Validation) { suggest.() }
    assert_empty tasks(:forno).due_proposals
  end

  # The rule by itself, whatever path a date takes: the date and the reason he turned down are refused from any source, in
  # any punctuation, on any way back; another date, or another reason, may be put to him.
  TURNED_DOWN = {
    "rejected" => ->(task) { task.due_proposals.sole.reject(reason: "não") },
    "rejected, then his date taken off" => ->(task) { task.due_proposals.sole.reject(reason: "não"); task.clear_due },
    "answered with another date" => ->(task) { task.set_due("2026-12-23") },
    "answered with another date, then taken off" => ->(task) { task.set_due("2026-12-23"); task.clear_due },
    "answered by taking his own off" => ->(task) { task.clear_due },
    "accepted, then changed" => ->(task) { task.due_proposals.sole.accept; task.reload.set_due("2026-12-23") },
    "its opening undone by him" => ->(task) { task.due_proposals.sole.events.sole.undo },
    "taken off the task" => ->(task) { task.clear_due },
    "confirmed, then taken off" => ->(task) { task.confirm_due; task.clear_due }
  }.freeze

  TURNED_DOWN.each do |name, act|
    test "a date turned down (#{name}) comes back only as another date or for another reason" do
      on_task = name.in?([ "taken off the task", "confirmed, then taken off" ])
      acting_as(:owner) { tasks(:forno).clear_due } if on_task
      suggest(:agent, "2026-12-21", "A lenha chega na 2ª", "SRC-0001")
      acting_as(:owner) { act.(tasks(:forno).reload) }

      %i[ agent unattended ].product(%w[ SRC-0001 SRC-0002 ], [ "2026-12-21", "2026-12-28" ],
        [ "A lenha chega na 2ª", "a lenha, chega na 2ª...", " «A LENHA\u2028chega\u200B na 2ª!» ", "o forno esfriou" ]).each do |who, source, on, reason|
        Task.transaction do
          call = -> { suggest(who, on, reason, source) }

          if on == "2026-12-21" && reason != "o forno esfriou"
            assert_equal "due_reason", assert_raises(Brain::Error::Validation, [ who, source, reason ].inspect, &call).details[:field]
          else
            call.()
            task = tasks(:forno).reload
            assert_includes [ (task.due_on if task.due_suggested?), *task.due_proposals.map(&:due_on) ], Date.iso8601(on), [ who, source, reason ].inspect
          end
          raise ActiveRecord::Rollback
        end
      end
    end
  end

  # The undo of an agent's own older step is a way back too.
  %i[ agent unattended ].each do |who|
    test "keeps #{who} from bringing back what he turned down by undoing an older step of its own" do
      task = tasks(:orcamento_forno)
      acting_as(:owner) { task.clear_due }
      [ [ "2026-12-21", "a lenha chega" ], [ "2026-12-28", "o fornecedor adiou" ], [ "2026-12-21", "A lenha chega." ] ].each do |on, reason|
        acting_as(who) { task.suggest_due(on, reason:, **provenance_of(who)) }
      end
      first, older, last = task.events.where(action: "task_due_suggested").order(:id).to_a
      acting_as(:owner) { last.undo }
      before = task.reload.due_state

      error = assert_raises(Brain::Error::Validation) { acting_as(who) { older.undo(**provenance_of(who)) } }
      assert_match "o dono já não quis 21/12/2026 por este motivo", error.message
      assert_equal before, task.reload.due_state

      acting_as(:owner) { older.undo }
      assert_equal Date.new(2026, 12, 21), task.reload.due_on, "he brings back what he likes"
      acting_as(who) { first.undo(**provenance_of(who)) }
      assert_nil task.reload.due_on
    end
  end

  test "tells reasons apart by a symbol or the sign of a number, and by no other punctuation" do
    { "abaixo de -5 graus" => "abaixo de 5 graus", "forno > 200" => "forno < 200", "deu 👍" => "deu 👎", "custa R$ 5" => "custa US$ 5" }.each do |one, other|
      assert_not tasks(:forno).send(:same_reason?, one, other), one
    end
    { "abaixo de -5 graus" => "Abaixo de –5 graus!", "de 10-12 sacos" => "de 10, 12 sacos", "a lenha - 21/12" => "a lenha: 21.12" }.each do |one, other|
      assert tasks(:forno).send(:same_reason?, one, other), one
    end
  end

  test "does not take for turned down a waiting date swept by the close, though he changes his own date afterwards" do
    [ false, true ].each do |put_back|
      Task.transaction do
        suggest(:agent, "2026-12-21", "a lenha chega")
        if put_back
          acting_as(:owner) { tasks(:forno).due_proposals.sole.then { it.reject(reason: "não") && it.reopen(reason: "talvez") } }
        end
        acting_as(:owner) { Task.find(tasks(:forno).id).then { it.close && it.reopen(reason: "faltou a chaminé") && it.set_due("2026-12-23") } }
        suggest(:agent, "2026-12-21", "a lenha chega")

        assert_equal Date.new(2026, 12, 21), tasks(:forno).due_proposals.sole.due_on
        raise ActiveRecord::Rollback
      end
    end
  end

  # Review of PR #132. An agent's merge moved a firm date before #70, on the decider's yes, and its events are still read.
  YES = Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "a mesma", provider: "local", model: "m")

  {
    "an agent's merge of before #70 moved it" => [ :agent, ->(dup, keep, p) { dup.send(:merge_into, keep, title: nil, reason: nil, occurred_on: nil, verdict: YES, **p) }, false ],
    "his own merge moved it" => [ :owner, ->(dup, keep, _) { dup.merge(into: keep) }, true ],
    "he gave another date" => [ :owner, ->(_, keep, _) { keep.set_due("2026-12-15") }, true ]
  }.each do |name, (who, move, turned_down)|
    test "reads a date he accepted as #{"not " unless turned_down}turned down when #{name}" do
      dup, keep = tasks(:forno_novo), tasks(:forno)
      suggest(:agent, "2026-12-21", "a lenha chega")
      acting_as(:owner) { keep.due_proposals.sole.accept }
      acting_as(:owner) { dup.set_due("2026-12-15") }

      # Since #70 an agent's merge leaves two firm dates that differ to him.
      proposal = acting_as(:agent) { dup.merge_or_propose(into: keep.reload, **provenance_of(:agent)) }
      assert_equal [ "unificar-acao", Date.new(2026, 12, 21) ], [ proposal.kind, keep.reload.due_on ]

      acting_as(who) { move.(dup.reload, keep, provenance_of(who)) }
      assert_equal Date.new(2026, 12, 15), keep.reload.due_on

      again = -> { suggest(:agent, "2026-12-21", "a lenha chega") }
      if turned_down
        assert_match "o dono já não quis 21/12/2026", assert_raises(Brain::Error::Validation, &again).message
      else
        again.()
        assert_equal Date.new(2026, 12, 21), Task.find(keep.id).due_proposals.sole.due_on
      end
    end
  end

  test "does not take for turned down a date an agent replaced, nor one swept because the task closed" do
    suggest(:agent, "2026-12-21", "a lenha chega")
    suggest(:agent, "2026-12-22", "a lenha atrasou")
    suggest(:agent, "2026-12-21", "a lenha chega")
    acting_as(:owner) { tasks(:forno).reload.then { it.close && it.reopen(reason: "faltou a chaminé") } }
    suggest(:agent, "2026-12-21", "a lenha chega")

    assert_equal Date.new(2026, 12, 21), tasks(:forno).due_proposals.sole.due_on
  end

  test "takes a suggestion back after the owner undid his own clearing of it" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) { task.clear_due }
    acting_as(:owner) { task.events.last.undo }
    acting_as(:agent) { task.reload.clear_due(**provenance_of(:agent)) }
    acting_as(:agent) { task.suggest_due("2026-12-16", reason: "Caio-demo prometeu o orçamento na reunião de 10/12", **provenance_of(:agent)) }

    assert_equal [ Date.new(2026, 12, 16), true ], [ task.reload.due_on, task.due_suggested ]
  end

  test "settles the waiting date when the owner changes the date or closes the task, and by nothing else" do
    { "aceita" => ->(task) { task.set_due("2026-12-21") }, "rejeitada" => ->(task) { task.set_due("2026-12-20") },
      "aberta" => ->(task) { task.add_note("falta a chaminé") } }.each do |status, act|
      Task.transaction do
        task = Task.find(tasks(:forno).id)
        acting_as(:agent) { task.suggest_due("2026-12-21", reason: "a lenha chega", **provenance_of(:agent)) }
        proposal = task.due_proposals.sole
        acting_as(:owner) { act.(task) }

        assert_equal status, proposal.reload.status
        raise ActiveRecord::Rollback
      end
    end
  end

  test "keeps in the queue a date the owner put back there, when a newer one arrives" do
    suggest = ->(on) { acting_as(:agent) { tasks(:forno).suggest_due(on, reason: "a lenha chega #{on}", **provenance_of(:agent)) } }
    suggest.("2026-12-21")
    back = tasks(:forno).due_proposals.sole
    acting_as(:owner) { back.reject(reason: "não") && back.reopen(reason: "pensando melhor") }
    suggest.("2026-12-22")

    assert_equal [ Date.new(2026, 12, 21), Date.new(2026, 12, 22) ], tasks(:forno).due_proposals.map(&:due_on)
  end

  # schema.py: only the agent suggests a due; the owner's due is a declaration.
  test "refuses a suggestion from the owner" do
    [ :owner, :relay, :system ].each do |who|
      error = assert_raises(Brain::Error::Validation, who.inspect) { acting_as(who) { tasks(:forno).suggest_due("2026-12-17", reason: "acho") } }
      assert_equal "task_due_suggested: só o agente sugere prazo; prazo do dono é declaração, firme", error.message

      assert_raises(Brain::Error::Validation, who.inspect) do
        acting_as(who) { Task.open(title: "Pedir lenha", due_on: "2026-12-17", due_suggested: true, due_reason: "acho") }
      end
    end
  end

  test "confirms the suggested due, which turns firm and keeps its reason" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) { task.confirm_due }

    assert_equal [ Date.new(2026, 12, 16), false, "Caio-demo prometeu o orçamento na reunião de 10/12" ],
      [ task.due_on, task.due_suggested, task.due_reason ]
    assert_equal "task_due_confirmed", task.events.sole.action
  end

  test "refuses to confirm a date other than the one suggested now" do
    [ "2026-12-17", "", nil, "não sei" ].each do |seen|
      assert_raises(Brain::Error::Validation, seen.inspect) { acting_as(:owner) { tasks(:orcamento_forno).confirm_due(seen:) } }
    end
    acting_as(:relay) { tasks(:orcamento_forno).confirm_due(seen: "16/12") }
    assert_not tasks(:orcamento_forno).reload.due_suggested?
  end

  test "refuses to confirm a due that is not a pending suggestion" do
    [ :forno, :das ].each do |name|
      error = assert_raises(Brain::Error::Validation, name.inspect) { acting_as(:owner) { tasks(name).confirm_due } }

      assert_equal "task_due_confirmed: confirmar o prazo é só do dono e só vale com prazo sugerido pendente", error.message
    end
  end

  # test_brain.py::LedgerTests::test_clear_due (R01-07): a due is cleared on purpose, never by sending an empty one.
  test "clears the due and its suggestion" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) { task.clear_due }

    assert_equal [ nil, false, nil ], [ task.due_on, task.due_suggested, task.due_reason ]
    assert_equal "task_due_cleared", task.events.sole.action
  end

  test "refuses an empty due instead of clearing it" do
    acting_as(:owner) do
      [ nil, "", " " ].each { |on| assert_raises(Brain::Error::Validation, on.inspect) { tasks(:forno).set_due(on) } }
    end
    assert_equal Date.new(2026, 12, 18), tasks(:forno).reload.due_on
  end

  test "restores the due an event changed" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) do
      task.confirm_due
      task.restore_due(task.events.last)
    end

    assert_equal [ Date.new(2026, 12, 16), true ], [ task.due_on, task.due_suggested ]
    assert_equal %w[ task_due_confirmed task_due_restored ], task.events.order(:id).pluck(:action)
  end

  # #55: a firm due, taken away or brought back, needs the owner's voice whichever side of the change holds it.
  {
    "his confirmation" => [ :orcamento_forno, [ ->(it) { it.confirm_due } ] ],
    "his undo of his confirmation" => [ :orcamento_forno, [ ->(it) { it.confirm_due }, ->(it) { it.events.last.undo } ] ],
    "the due he set where there was none" => [ :das, [ ->(it) { it.clear_due if it.due_on }, ->(it) { it.set_due("2026-12-20") } ] ],
    "the due he set over a suggestion" => [ :orcamento_forno, [ ->(it) { it.set_due("2026-12-20") } ] ],
    "his clearing of a suggestion" => [ :orcamento_forno, [ ->(it) { it.clear_due } ] ],
    "his clearing of a firm due" => [ :forno, [ ->(it) { it.clear_due } ] ]
  }.each do |name, (fixture, acts)|
    test "refuses an agent alone and an unattended run the undo of #{name}, and lets the owner and his relay both ways" do
      task = tasks(fixture)
      acts.each { |act| acting_as(:owner) { act.call(task.reload) } }

      assert_owner_undoes_alone task
    end
  end

  test "lets an agent alone and an unattended run undo a suggestion that replaced none, or another suggestion" do
    task = tasks(:forno)
    acting_as(:owner) { task.clear_due }
    %w[ 2026-12-17 2026-12-19 ].each { |on| acting_as(:agent) { task.suggest_due(on, reason: "o bombeiro visita", **provenance_of(:agent)) } }
    first, second = task.events.where(action: "task_due_suggested").order(:id).to_a

    acting_as(:agent) { second.undo(**provenance_of(:agent)) }
    assert_equal [ Date.new(2026, 12, 17), true ], [ task.reload.due_on, task.due_suggested ]
    acting_as(:unattended) { first.undo(**provenance_of(:unattended)) }
    assert_equal [ nil, false ], [ task.reload.due_on, task.due_suggested ]
  end

  # Taking the suggestion back would leave the due firm, with nobody confirming it.
  test "refuses an agent the undo of its own suggestion when a firm due would come back" do
    # As it was recorded before #69, when an agent's suggestion took a firm due's place.
    task = tasks(:forno)
    acting_as(:agent) { task.send(:change_due, :due_suggested, { due_on: "2026-12-17", due_suggested: true, due_reason: "o bombeiro visita" }, **provenance_of(:agent)) }

    assert_refuses_undo task, task.events.sole
    assert task.reload.due_suggested
  end

  test "restores only the due changes of the same task" do
    acting_as(:owner) do
      tasks(:forno).park
      tasks(:cardapio).set_due("2026-12-19")

      assert_raises(ArgumentError) { tasks(:forno).restore_due(tasks(:forno).events.sole) }
      assert_raises(ArgumentError) { tasks(:forno).restore_due(tasks(:cardapio).events.sole) }
    end
  end

  private
    def suggest(who, on, reason, source = "SRC-0001")
      acting_as(who) { tasks(:forno).reload.suggest_due(on, reason:, prov: "observado", source:) }
    end
end
