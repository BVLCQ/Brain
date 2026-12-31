require "test_helper"
require_relative "../support/calls_as_agent"

# What an agent may bring in the owner's name (D-14, P4-16), judged where every command passes: a yes of his whose switch is off is refused on every
# surface, whatever the way it comes by, and what the switch never changes stays as it was.
class AgentLimitsTest < ActionDispatch::IntegrationTest
  include CallsAsAgent

  Limits = Autonomy::Limits
  FINAL = "não deixa um agente trazer o sim dele"

  test "refuses a relayed act whose switch is off, in words that end it, and keeps what was brought" do
    limit "task_reopen", false

    assert_no_changes -> { tasks(:farinha).reload.status } do
      call(:relay, task_reopening_path("TASK-0906"))
    end
    assert_refused "task_reopen"
    assert_includes error["message"], "não me deixa trazer esse sim: você reabre na tarefa."
    kept = refusals.sole
    assert_equal({ "limit" => "task_reopen", "name" => "Reabrir uma tarefa", "command" => "actions.reopen", "code" => "TASK-0906", "said" => "pode ligar" }, kept.particulars)
    assert_equal [ "agent", nil, "sistema" ], [ kept.presence, kept.quote, kept.prov ]
    assert_not kept.by_owner?

    limit "task_reopen", true
    call(:relay, task_reopening_path("TASK-0906"))
    assert_response :success
  end

  test "an agent alone, and the owner, are told what they were told before" do
    call(:agent, task_reopening_path("TASK-0906"), **SOURCED)
    before = [ response.status, error ]
    limit "task_reopen", false
    call(:agent, task_reopening_path("TASK-0906"), **SOURCED)

    assert_equal before, [ response.status, error ]
    assert_empty refusals
    reset!
    sign_in_as_owner
    post task_reopening_path("TASK-0906", format: :json), as: :json
    assert_response :success
  end

  test "lets an agent go on alone with what needs no yes, without the words that were not heard" do
    limit "task_due", false
    call(:relay, tasks_path, title: "Conferir o fermento", list: "watching", **SOURCED)

    assert_response :success, response.body
    event = Event.where(action: "task_opened").last
    assert_equal [ nil, false ], [ event.quote, event.by_owner? ]
    assert_empty refusals
  end

  # Words that were not heard declare nothing, so neither does Brain for them: `declarado` and `chat` are of a relay he is heard through.
  { "deliveries.record" => [ "win_recorded", { title: "Fornada de sábado vendida" } ],
    "people.update" => [ "person_revised", { id: "sonia-demo", role: "contadora da padaria" } ] }.each do |command, (action, params)|
    test "with its switch off, #{command} says where it came from as an agent alone does, over JSON and MCP" do
      limit "owner_word_undo", false
      entry = Brain::Commands::Catalog.find(command)
      group = BrainMcp::Group.all.find { it.actions.value?(entry) }
      json = ->(who, **given) { call(who, entry.json_path(params.stringify_keys).delete_suffix(".json"), method: entry.verb.downcase, **params.except(:id), **given) && response.parsed_body }
      mcp = ->(who, **given) do
        reset!
        mcp_call(group.name, { action: group.actions.key(entry), params: params.merge(given), quote: ("pode registrar" if who == :relay) }.compact, token: mcp_token(who == :agent ? :write : who)).first
      end

      [ json, mcp ].each do |face|
        assert_no_difference(-> { Event.where(action:).count }) do
          alone = face.(:agent)["error"]
          assert_equal [ "validation", "prov" ], alone.values_at("code", "field")
          assert_equal alone, face.(:relay)["error"]
          assert_equal "prov", face.(:relay, source: "SRC-0001").dig("error", "field")
        end

        Event.transaction(requires_new: true, joinable: false) do
          answer = face.(:relay, **SOURCED)
          assert_equal true, answer["ok"], answer.to_s
          event = Event.where(action:).last
          assert_equal [ "observado", "SRC-0001", nil, false ], [ event.prov, event.source, event.quote, event.by_owner? ]
          raise ActiveRecord::Rollback
        end
      end

      limit "owner_word_undo", true
      assert_equal true, json.(:relay)["ok"], response.body
      assert_equal [ "declarado", "chat", "pode ligar", true ], Event.where(action:).last.then { [ it.prov, it.source, it.quote, it.by_owner? ] }
    end
  end

  test "refuses a close that rests on his words alone, and lets one on a hard signal by" do
    limit "task_close", false
    call(:relay, task_closure_path("TASK-0901"), **SOURCED)
    assert_refused "task_close"

    call(:relay, task_closure_path("TASK-0901"), signal: "owner_said", signal_quote: "já fiz", **SOURCED)
    assert_refused "task_close"
    assert_equal 1, refusals.count, "the same one again is kept once"
  end

  test "refuses to take back what he decided, by the undo's own switch and by that of the act" do
    sign_in_as_owner
    acting_as(:owner) { tasks(:farinha).reopen }
    his = Event.where(action: "task_reopened").last

    call(:relay, undo_path(his))
    assert_refused "owner_word_undo"
    limit "owner_word_undo", true
    limit "task_close", false
    call(:relay, undo_path(his))
    assert_refused "task_close"
    assert_not_equal "done", tasks(:farinha).reload.status

    limit "task_close", true
    call(:relay, undo_path(his))
    assert_response :success
  end

  test "an accepted proposal needs the switch of what it does as well" do
    limit "task_due", false
    call(:relay, proposal_acceptance_path("PROP-0901"), effort: "2h")
    assert_refused "task_due"
    assert_equal "aberta", proposals(:reestimar_forno_novo).reload.status

    limit "proposal_batch", true
    bring "ok", batch_acceptance_path, codes: [ "PROP-0901" ]
    assert_equal "aberta", proposals(:reestimar_forno_novo).reload.status
    limit "task_due", true
    bring "ok", proposal_acceptance_path("PROP-0901"), effort: "2h"
    assert_response :success, response.body
  end

  test "ending a goal by revising it needs the switch of closing it, and a move to Depois the one of putting off" do
    %w[ plan_revise plan_close ].each { limit it, it == "plan_revise" }
    call(:relay, goal_path("GOAL-91"), method: :patch, status: "finalizado", reason: "a obra acabou")
    assert_refused "plan_close"
    limit "plan_close", true
    limit "plan_revise", false
    call(:relay, goal_closure_path("GOAL-91"), reason: "a obra acabou")
    assert_equal "gate_required", error["code"], "the switch of closing is enough, and the gate asks for his ok as before"

    limit "owner_word_undo", true
    limit "task_park", false
    call(:relay, task_move_path("TASK-0901"), column: "depois", **SOURCED)
    assert_refused "task_park"
    assert_not tasks(:forno).reload.parked?
    call(:relay, task_move_path("TASK-0901"), column: "fazendo", **SOURCED)
    assert_response :success, response.body
    limit "task_park", true
    call(:relay, task_move_path("TASK-0901"), column: "depois", **SOURCED)
    assert_response :success, response.body
  end

  test "a task he only watches is closed by no agent, and one that brings his yes is told of the switch" do
    limit "task_close", false
    watched = Task.where(list: "watching").active.first
    call(:relay, task_closure_path(watched.code), how: "chegou", **SOURCED)
    assert_refused "task_close"
    call(:agent, task_closure_path(watched.code), how: "chegou", **SOURCED)
    assert_equal "validation", error["code"]
  end

  test "a yes in the batch, and one for a fact inside another command, are refused and kept too" do
    call(:relay, batch_acceptance_path, codes: [ "PROP-0901" ])
    assert_refused "proposal_batch"

    limit "task_due", false
    acting_as(:owner) { tasks(:forno).set_due("2026-12-20") }
    call(:relay, document_artifact_path("SRC-0904"), kind: "conector", title: "Forno", summary: "O forno fica para sexta.",
      facts: [ { command: "actions.update", params: { id: "TASK-0901", due: "2026-12-25" } } ], **SOURCED)
    assert_response :forbidden, response.body
    assert_equal [ "task_due", "facts/0" ], error.values_at("limit", "field")
    assert_equal [ [ "review.accept_batch", "proposal_batch" ], [ "actions.update", "task_due" ] ], refusals.order(:id).map { it.particulars.values_at("command", "limit") }
  end

  test "keeps the agent's words on one line, cut, with nothing hidden, and a day of them no longer than its most" do
    limit "task_reopen", false
    bring "pode\u202E \e[31m\n<script>" + "x" * 400, task_reopening_path("TASK-0906")
    said = refusals.sole.particulars["said"]
    assert_no_match(/[\u202E\e\n]/, said)
    assert_operator said.length, :<=, Preference::AgentLimits::WORDS_MAX

    acting_as(:relay) { (Preference::AgentLimits::REFUSED_MAX + 5).times { |n| Preference.current.keep_refused_yes(limit: nil, command: "actions.close", words: "sim #{n}") } }
    assert_equal Preference::AgentLimits::REFUSED_MAX, refusals.count
  end

  test "says the same over MCP" do
    limit "task_reopen", false
    answer, refused = mcp_call("brain_tasks", { action: "reopen", params: { task_id: "TASK-0906" }, quote: "pode reabrir" }, token: mcp_token(:relay))

    assert refused
    assert_includes answer.dig("error", "message"), FINAL
    assert_equal "pode reabrir", refusals.sole.particulars["said"]
  end

  test "a job is taken up again only with the switch of what it does" do
    failed = runs(:failed_demo).tap { it.update_columns(kind: "backup") }
    limit "backup_now", false

    assert_no_difference("Run.count") { call(:relay, run_retry_path(failed)) }
    assert_refused "backup_now"
    limit "backup_now", true
    limit "run_control", false
    call(:relay, run_retry_path(failed))
    assert_refused "run_control"
  end

  test "bringing back an extension with a door he had opened is told of its switch" do
    acting_as(:owner) { extensions(:processes).turn_on }
    acting_as(:owner) { extensions(:processes).turn_off }
    call(:relay, settings_extension_activation_path("processes"), **SOURCED)
    assert_refused "extension_on"
    limit "extension_on", true
    call(:relay, settings_extension_activation_path("processes"), **SOURCED)
    assert_response :success, response.body
  end

  test "a yes an agent relayed to its own question frees no act whose switch is off, and one he gave himself does" do
    yes = ->(who) do
      asked = acting_as(:agent) { Proposal.propose(kind: "outro", summary: "Pode reabrir a compra da farinha?", evidence: "acabou", prov: "observado", source: "SRC-0901") }
      acting_as(who) { asked.accept }
    end
    agreed = -> { Proposal.agreement("Pode reabrir a compra da farinha?") }

    yes.(:relay)
    assert agreed.()
    Current.set(limit: Limits.find("task_reopen")) { assert agreed.(), "on" }
    Current.set(limit: Limits.find("plan_add")) { assert_nil agreed.(), "off" }
    yes.(:owner)
    Current.set(limit: Limits.find("plan_add")) { assert agreed.() }
  end

  test "choices that nobody can read let nothing by, and he still sees and changes them" do
    limit "task_reopen", false
    [ "\"tudo\"", "{\"task_reopen\":\"sim\"}", "[]" ].each do |spoilt|
      Preference.update_all([ "export_defaults = json_object('agent_limits', json(?))", spoilt ])
      call(:relay, task_reopening_path("TASK-0906"))
      assert_refused "task_reopen"
      assert_equal 0, Limits.all.count(&:on?), spoilt
    end
    limit "task_reopen", true
    assert_equal %w[ task_reopen ], Limits.all.select(&:on?).map(&:key)
  end

  test "only he changes a switch, in his session at the computer" do
    %i[ agent relay unattended ].each do |voice|
      call(voice, settings_agent_limits_path, method: :patch, switch: "task_reopen", on: "false")
      assert_response :forbidden, voice.to_s
    end
    %i[ relay agent unattended system ].each do |who|
      acting_as(who) { assert_raises(Brain::Error, who.to_s) { Preference.current.change_agent_limits({ "task_reopen" => false }, name: "x") } }
    end
    assert_empty Preference.current.agent_limits

    limit "owner_word_undo", true
    changed = acting_as(:owner) { Preference.current.change_agent_limits({ "task_reopen" => false }, name: "Reabrir uma tarefa"); Event.where(action: "preference_agent_limits_changed").last }
    call(:relay, undo_path(changed))
    assert_response :forbidden, response.body
    assert_equal false, Preference.current.agent_limits["task_reopen"]
  end

  private
    # His words as the agent says them, where `call` always says the same.
    def bring(quote, path, **params)
      reset!
      post "#{path}.json", params: params.merge(quote:).to_json, headers: bearer(:relay).merge("Content-Type" => "application/json")
    end

    def limit(key, on) = acting_as(:owner) { Preference.current.change_agent_limits({ key => on }, name: "x") }
    def refusals = Event.where(action: "preference_agent_yes_refused")
    def error = response.parsed_body["error"]
    def undo_path(event) = event_undo_path(event)

    def assert_refused(key)
      assert_response :forbidden, response.body
      assert_equal [ "forbidden_presence", key ], error.values_at("code", "limit"), error["message"]
      assert_includes error["message"], FINAL
    end
end
