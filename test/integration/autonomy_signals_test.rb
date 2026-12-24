require "test_helper"

# The policy table of D-01 through the command layer (ADR-0003, P4-09): an autonomous change × who speaks × the hard
# signal it names. The close is the class 2 command; the deliverable's done mark is a fact any presence records, which a
# signal puts in "O que o agente fez sozinho" (D-03). The owner's statement comes only from his voice. A refusal records
# nothing: neither the change nor the signal.
class AutonomySignalsTest < ActionDispatch::IntegrationTest
  include TaskTestHelper

  QUOTE = "ok"
  PROVENANCE = { prov: "observado", source: "SRC-0001" }.freeze

  CALLERS = {
    owner: nil,
    relay: { scopes: %w[ read write relay ], quote: QUOTE },
    agent: { scopes: %w[ read write ] },
    unattended: { scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  # Each signal as a command names it (Evidence::PARAMS), the bakery's own. A PR or a commit named only by its number is
  # local git Brain reads itself: an agent names the snapshot it saved (`pr_saved`, `commit_saved`).
  SIGNALS = {
    none: {},
    tracker_done: { signal: "tracker_done", signal_original: "SRC-0904", signal_card: "OBRA-12" },
    pr_saved: { signal: "pr_merged", signal_original: "SRC-0902", signal_pr: "receitas-demo#7" },
    commit_saved: { signal: "pr_merged", signal_original: "SRC-0902", signal_commit: "9b2e4d1" },
    pr_number_only: { signal: "pr_merged", signal_pr: "receitas-demo#7" },
    commit_number_only: { signal: "pr_merged", signal_commit: "9b2e4d1" },
    meeting_happened: { signal: "meeting_happened", signal_original: "SRC-0901" },
    owner_said: { signal: "owner_said", signal_quote: "pode fechar, o cardápio saiu" }
  }.freeze

  HARD = %i[ tracker_done pr_saved commit_saved meeting_happened ].freeze
  UNSAVED = %i[ pr_number_only commit_number_only ].freeze

  COMMANDS = {
    "actions.close" => { path: "/tarefas/TASK-0908/conclusao", body: { how: "cardápio impresso", outcome: "cardápio na vitrine" },
      done: -> { Task.find_by_code!("TASK-0908").closed? } },
    "plan.set_deliverable" => { verb: :patch, path: "/planejamento/PROJ-92.2/estado", body: { state: "feito" },
      done: -> { Deliverable.find_by_code!("PROJ-92.2").done? } }
  }.freeze

  # What each caller gets, per signal: the voice its event speaks with, or the exact refusal.
  TABLE = {
    "actions.close" => {
      owner: SIGNALS.keys.index_with("owner"),
      relay: SIGNALS.keys.index_with("agent"),
      agent: { none: "gate_required", **HARD.index_with("agent"), **UNSAVED.index_with("validation"), owner_said: "gate_required" },
      unattended: { none: "gate_required", **HARD.index_with("unattended"), **UNSAVED.index_with("validation"), owner_said: "forbidden_presence" }
    },
    "plan.set_deliverable" => {
      owner: SIGNALS.keys.index_with("owner"),
      relay: SIGNALS.keys.index_with("agent"),
      agent: { none: "agent", **HARD.index_with("agent"), **UNSAVED.index_with("validation"), owner_said: "gate_required" },
      unattended: { none: "unattended", **HARD.index_with("unattended"), **UNSAVED.index_with("validation"), owner_said: "forbidden_presence" }
    }
  }.freeze

  TABLE.each do |name, callers|
    callers.each do |who, signals|
      signals.each do |signal, expected|
        test "answers #{expected} to #{who} calling #{name} on #{signal}" do
          row = COMMANDS.fetch(name)
          before, last_id = [ Event.count, Evidence.count ], Event.maximum(:id).to_i
          call row, who, SIGNALS.fetch(signal)

          if expected.in?(%w[ owner agent unattended ])
            assert_response :success, response.body
            assert row[:done].(), "#{name} happened"
            event = Event.where("id > ?", last_id).order(:id).last
            assert_equal [ expected, (QUOTE if who == :relay) ], [ event.presence, event.quote ]
            assert_signal event, signal, alone: who.in?(%i[ agent unattended ])
          else
            assert_response Brain::Error.for(expected).status
            assert_equal expected, response.parsed_body.dig("error", "code"), response.body
            assert_not row[:done].(), "#{name} did not happen"
            assert_equal before, [ Event.count, Evidence.count ], "nothing recorded, the signal included"
          end
        end
      end
    end
  end

  test "refuses a signal outside the closed list, too long a quote, and what only a signal says without its kind, recording nothing" do
    [ [ { signal: "palpite" }, "usage", "signal" ], [ { signal: "owner_said", signal_quote: "a" * 2_001 }, "usage", "signal_quote" ],
      [ { signal_card: "OBRA-12" }, "validation", "signal" ], [ { signal: "tracker_done" }, "validation", "original" ],
      [ SIGNALS[:commit_number_only], "validation", "signal_original" ] ].each do |params, code, field|
      assert_no_difference %w[ Event.count Evidence.count ] do
        call COMMANDS.fetch("actions.close"), :agent, params
      end
      assert_equal [ code, field ], response.parsed_body["error"].values_at("code", "field"), params.inspect
    end
  end

  test "closes richly through the command layer: documents, the win with its impact, and the signal, in one call" do
    call COMMANDS.fetch("actions.close"), :agent, { **SIGNALS[:pr_saved], documents: %w[ SRC-0903 ], win: "Cardápio de Natal publicado",
      impact: "As encomendas de Natal abrem uma semana antes" }

    assert_response :success, response.body
    task = Task.find_by_code!("TASK-0908")
    win = task.wins.sole
    assert_equal [ "Cardápio de Natal publicado", "cardápio na vitrine", "As encomendas de Natal abrem uma semana antes", "SRC-0902, SRC-0903" ],
      [ win.title, win.result, win.impact, win.evidence ]
    closed = task.events.find_by!(action: "task_closed")
    assert_equal [ %w[ SRC-0903 ], win.code ], closed.particulars.values_at("documents", "win")
    assert_equal %w[ evidence_recorded win_recorded task_closed ], Event.order(:id).last(3).map(&:action)
  end

  # G-10 through the command layer: a hard signal does not let an agent alone or an unattended run close a watched task.
  test "refuses to close a watched task alone, even on a hard signal, and closes it for the relay" do
    watched = { path: "/tarefas/TASK-0904/conclusao", body: { how: "o contador confirmou" } }

    %i[ agent unattended ].each do |who|
      assert_no_difference %w[ Event.count Evidence.count ] do
        call watched, who, SIGNALS[:meeting_happened]
      end
      assert_response Brain::Error.for("validation").status
      assert_equal "validation", response.parsed_body.dig("error", "code"), who.to_s
      assert_not Task.find_by_code!("TASK-0904").closed?
    end

    call watched, :relay, SIGNALS[:meeting_happened]
    assert_response :success, response.body
    assert Task.find_by_code!("TASK-0904").closed?
  end

  # An hourly Auto-sync sees the same merged PR again: a done mark that changes nothing records nothing, its signal included.
  test "records no signal for a done mark that changes nothing" do
    row = COMMANDS.fetch("plan.set_deliverable")
    call row, :unattended, SIGNALS[:pr_saved]
    assert_response :success, response.body

    assert_no_difference %w[ Event.count Evidence.count ] do
      call row, :unattended, SIGNALS[:pr_saved]
    end
    assert_response :success, response.body
    assert row[:done].()
  end

  test "keeps the owner's Concluir dialog to how and outcome" do
    get "/dev/session"
    get "/tarefas/TASK-0908/conclusao/nova"

    assert_select "dialog#form-dialog[data-form-dialog='actions.close']" do
      assert_select "[name^='task[signal']", 0
      assert_select "[name='task[win]'], [name='task[impact]'], [name^='task[documents]']", 0
      assert_select "[name='task[how]']"
    end
  end

  # P4-09 part B: the rich done mark through the command layer — how, outcome and win with the signal, in one call —
  # and the owner's Estado form without any of them.
  test "marks a deliverable richly through the command layer, and keeps the owner's Estado form to state, day and evidence" do
    row = COMMANDS.fetch("plan.set_deliverable")
    call row, :agent, { **SIGNALS[:pr_saved], how: "o PR do manual foi mesclado", outcome: "manual publicado", win: "Manual de rotinas v1" }

    assert_response :success, response.body
    deliverable = Deliverable.find_by_code!("PROJ-92.2")
    assert deliverable.done?
    marked = deliverable.events.find_by!(action: "deliverable_marked")
    win = deliverable.wins.sole
    assert_equal [ "o PR do manual foi mesclado", "manual publicado", win.code ], marked.particulars.values_at("how", "outcome", "win")
    assert_equal [ "Manual de rotinas v1", "manual publicado", deliverable ], [ win.title, win.result, win.ref ]
    assert_equal %w[ evidence_recorded win_recorded deliverable_marked ], Event.order(:id).last(3).map(&:action)

    get "/dev/session"
    get "/planejamento/PROJ-92.2/estado/mudar"

    assert_select "dialog#form-dialog[data-form-dialog='plan.set_deliverable']" do
      assert_select "[name='deliverable[how]'], [name='deliverable[outcome]'], [name='deliverable[win]'], [name^='deliverable[signal']", 0
      assert_select "[name='deliverable[state]']"
    end
  end

  private
    def assert_signal(event, signal, alone:)
      if signal == :none
        assert_nil event.particulars["evidence_id"]
      else
        evidence = Evidence.find(event.particulars["evidence_id"])
        assert_equal SIGNALS.dig(signal, :signal), evidence.kind
        assert_equal alone, Event.done_alone.include?(event), "listed in «O que o agente fez sozinho» only when the agent acted alone"
      end
    end

    def call(row, who, signal)
      verb = row.fetch(:verb, :post)
      caller = CALLERS.fetch(who)
      body = row[:body].merge(signal)

      if caller.nil?
        get "/dev/session"
        process verb, "#{row[:path]}.json", params: body.to_json, headers: { "Content-Type" => "application/json" }
      else
        body = body.merge(who.in?(%i[ agent unattended ]) ? PROVENANCE : {}).merge(caller[:quote] ? { quote: caller[:quote] } : {})
        Brain::BearerAuth.with_tokens("t" => { scopes: caller[:scopes], presence: caller.fetch(:presence, "agent") }) do
          process verb, "#{row[:path]}.json", params: body.to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
        end
      end
    end
end
