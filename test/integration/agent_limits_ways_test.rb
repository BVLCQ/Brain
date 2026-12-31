require "test_helper"

# Limites dos agentes over everything there is to call (D-14, P4-16): the table of the policy for each switch, on and off, and each presence, and
# every act of his that a command does for a relay against the switch that answers for that act, so one command never does what another's
# switch refuses.
class AgentLimitsWaysTest < ActionDispatch::IntegrationTest
  include OwnerWordMatrix, TestExtension

  Limits = Autonomy::Limits

  # As the drawing has them (P-24), written out here: a switch that starts another way is a change of what he picked.
  STARTS_ON = %w[
    task_close task_due task_park task_drop task_reopen task_merge focus_arrange proposal_accept proposal_reject question_answer decision_replace
    plan_progress deliverable_change opportunity_stage opportunity_score process_retire file_copy inbox_read note_edit export_file shift_change
    auto_sync_now look_change conversation_rename memory_care run_control drive_later drive_folders_stop drive_give_up backup_now
  ].freeze

  # What a command does that another switch answers for, and asks: the call, or what makes it.
  CARRIED = {
    [ "events.undo", "task_park" ] => -> { tasks(:forno).park.then { { event_id: tasks(:forno).events.sole.id } } },
    [ "review.accept_batch", "proposal_accept" ] => { codes: %w[ PROP-0902 ] },
    [ "proposals.accept", "task_due" ] => { proposal_id: "PROP-0901", effort: "2h" },
    [ "questions.resume", "question_answer" ] => { question_id: "ASK-0904", answer: "não liberar" },
    [ "questions.resume", "rule_grant" ] => { question_id: "ASK-0904", answer: "liberar sempre" },
    [ "questions.answer", "rule_grant" ] => { question_id: "ASK-0904", answer: "liberar sempre" },
    [ "settings.extension_on", "door_open" ] => -> { foco_off_with_its_door_open },
    [ "plan.revise_goal", "plan_close" ] => { id: "GOAL-91", status: "finalizado", reason: "a obra acabou" }
  }.freeze

  # What a command records under another switch's name and does not ask, by why: it is the act its own switch names.
  ITS_OWN = {
    [ "opportunities.promote", "plan_add" ] => "to become a goal or a project is all that promoting is, its row says so, and both start off (ADR-0003)",
    [ "actions.merge", "task_drop" ] => "of two that are the same, one leaves",
    [ "plan.close_goal", "plan_revise" ] => "closing is recorded as the revision that ends it",
    [ "plan.close_project", "plan_revise" ] => "closing is recorded as the revision that ends it",
    [ "opportunity_drive.sync_stop", "owner_word_undo" ] => "stopping is to withdraw the yes he had given to it"
  }.freeze

  setup do
    turn_on_test_extension
    serve_every_command
  end

  test "judges each command by its switch, on and off, for each presence" do
    assert_equal STARTS_ON.sort, Limits::SWITCHES.select(&:starts_on?).map(&:key).sort
    writes = entries.values.map(&:declaration).reject(&:read?)
    assert_operator writes.size, :>, 120
    assert_includes writes.map(&:name), "batches.bake"

    [ nil, true, false ].each do |all|
      left(all)
      writes.each do |declaration|
        switch = Limits.of(declaration)
        on = switch.nil? || (all.nil? ? STARTS_ON.include?(switch.key) : all)
        about = "#{declaration.name}, #{all.nil? ? "as it starts" : (all ? "on" : "off")}"

        assert_equal relayed(declaration, switch, on), judged(:relay, declaration), about
        %i[ owner agent unattended ].each { |who| assert_equal unlimited(declaration, who), judged(who, declaration), "#{about}, #{who}" }
      end
    end
  end

  test "each act of his that a command's own example does answers to the command's switch, or to one asked besides" do
    let_agents_bring_all
    found = relayable.flat_map do |entry|
      path, body = path_for(entry), acting_as(:owner) { example_for(entry) }
      from, runs = Event.maximum(:id), Run.maximum(:id).to_i
      relay(entry.verb, path, body)
      assert_equal true, response.parsed_body["ok"], "#{entry.name}: #{response.body.first(300)}"

      switches = [ *acts_since(from), *Run.where(id: runs.succ..).filter_map { Limits.of_run(it) } ].map(&:key).uniq
      drain_memory_runs(runs)
      drain_sends
      CommandProbeStore.reset!
      switches.without(Limits.of(entry.declaration)&.key).map { [ entry.name, it ] }
    end

    assert_empty found - CARRIED.keys - ITS_OWN.keys, "ask it with Autonomy::Policy.authorize_carried, with a row in CARRIED"
    assert_empty ITS_OWN.keys - found, "it does so no more"
  end

  CARRIED.each do |(command, carried), given|
    test "refuses #{command} what #{carried} answers for, and does it with both on" do
      params = given.is_a?(Proc) ? acting_as(:owner) { instance_exec(&given) } : given
      left(true, except: carried)
      was = changes.where.not(action: "preference_agent_yes_refused").count
      call(:relay, command, params.merge(quote: "ok"))

      answer = response.parsed_body
      refusal = command == "review.accept_batch" ? answer.dig("data", "failed").sole["error"] : answer.dig("error", "message")
      assert_includes refusal.to_s, "«#{Limits.find(carried).name}» está desligada", response.body
      assert_equal was, changes.where.not(action: "preference_agent_yes_refused").count
      assert_equal [ carried ], Event.where(action: "preference_agent_yes_refused").map { it.particulars["limit"] }

      left(true)
      call(:relay, command, params.merge(quote: "ok"))
      assert_equal true, response.parsed_body["ok"], response.body
      assert_empty response.parsed_body.dig("data", "failed").to_a
      assert_operator changes.count, :>, was + 1
    end
  end

  test "a memory that starts again from nothing, by the update of its server, needs the switch of that" do
    an_update_to_make
    left(true, except: "memory_rebuild")
    relayed = ->(&act) { acting_as(:relay) { Current.set(limit: Limits.find("memory_update"), &act) } }

    error = relayed.() { assert_raises(Brain::Error::ForbiddenPresence) { Memory::SetupJobs.update(way: :renewal) } }
    assert_equal "memory_rebuild", error.details[:limit]
    assert_equal "memory_update", relayed.() { Memory::SetupJobs.update(way: :update) }.kind
  end

  test "as they start, an answer he gave in the conversation holds, and one that lets the agent do more is his to press" do
    call(:relay, "questions.answer", { question_id: "ASK-0901", answer: "caio-demo", quote: "ok" })
    assert_equal true, response.parsed_body["ok"], response.body
    assert_equal "caio-demo", questions(:empreiteiro).reload.answer

    rules = harnesses(:claude_code).allow_rules
    call(:relay, "questions.answer", { question_id: "ASK-0904", answer: "liberar sempre", quote: "ok" })
    assert_equal [ "forbidden_presence", "rule_grant" ], response.parsed_body["error"].values_at("code", "limit")
    assert_equal [ "aberta", rules ], [ questions(:github_issue).reload.status, harnesses(:claude_code).allow_rules ]

    call(:relay, "questions.answer", { question_id: "ASK-0904", answer: "não liberar", quote: "ok" })
    assert_equal true, response.parsed_body["ok"], response.body
  end

  test "the owner frees a command himself, whatever the switches say" do
    left(false)
    acting_as(:owner) { questions(:github_issue).respond(answer: Question::ALLOW_ALWAYS) }
    assert_includes harnesses(:claude_code).allow_rules, "mcp__github__get_issue"
  end

  # The registry takes any extension's word that its fact takes nothing back, or none at all: Brain asks him (`batches.bake` says nothing).
  test "a fact of an extension that is not Brain's has a switch, off, and discards nothing in his name" do
    bake = entries.fetch("batches.bake").declaration
    official = entries.fetch("opportunities.evidence").declaration
    assert_kind_of String, official.owner_word
    assert_nil Limits.of(official)
    assert_not_nil Limits.of(official.with(owner_word: nil)), "one that says nothing is asked"

    [ nil, "it only bakes", :guarded ].each { |claim| assert_not Limits.of(bake.with(owner_word: claim)).on?, claim.inspect }
    switch = Limits.of(bake)
    assert_equal [ :extensions, "“#{bake.summary.delete_suffix(".")}”" ], [ switch.group, switch.name ]

    get dev_session_path
    get settings_agent_limits_path
    assert_select "#limit-#{switch.key.parameterize}-name", switch.name
    assert_select "#limit-#{switch.key.parameterize}-switch[aria-checked=false]"
    reset!

    declared = Batches::Batch.declared_acts
    Batches::Batch.declared_acts = declared.merge("discarded" => Eventable::Act.new(kind: "owner_act", irreversible: "it is gone"))
    just_after(Batches::Batch, :bake) { Batches::Batch.find_by!(code: "BATCH-0001").discard(prov: "observado", source: "SRC-0001") }
    assert_no_difference(-> { Batches::Batch.count }) do
      call(:relay, "batches.bake", { title: "Broa", prov: "observado", source: "SRC-0001", quote: "ok" })
    end
    assert_equal [ "forbidden_presence", switch.key ], response.parsed_body["error"].values_at("code", "limit"), response.body

    call(:relay, "batches.bake", { title: "Broa", prov: "observado", source: "SRC-0001", quote: "ok" })
    assert_equal true, response.parsed_body["ok"], response.body
    assert_not Event.where(action: "batch_baked").last.by_owner?
  ensure
    Batches::Batch.declared_acts = declared if declared
  end

  private
    # Every switch on, or off, or as it starts (nil), but one.
    def left(way, except: nil)
      choices = way.nil? ? {} : Limits.all.to_h { [ it.key, it.key == except ? !way : way ] }
      preference = Preference.current
      preference.update!(export_defaults: preference.export_defaults.to_h.merge(Preference::AgentLimits::KEY => choices))
    end

    # What the command layer makes of who calls: the voice that goes on, and whether his words do; or the refusal, and the switch it names.
    def judged(who, declaration)
      acting_as(who) do
        Autonomy::Policy.authorize_voice(declaration.kind, action: declaration.name)
        Autonomy::Policy.authorize_relay(declaration)
        [ Current.voice, Current.quote.present? ]
      rescue Brain::Error => refused
        [ refused.code, refused.details[:limit] ]
      end
    end

    def relayed(declaration, switch, on)
      if on then [ "relay", true ]
      elsif declaration.kind.in?(%w[ fact autonomous ]) then [ "agent", false ]
      else [ "forbidden_presence", switch.key ]
      end
    end

    # The table without any switch, as it was before there were some.
    def unlimited(declaration, who)
      refused = { "owner_act" => { unattended: "forbidden_presence" }, "door" => { agent: "gate_required", unattended: "forbidden_presence" } }.dig(declaration.kind, who)
      refused ? [ refused, nil ] : [ who.to_s, false ]
    end

    def relayable = Brain::Commands::Catalog.entries.reject { it.declaration.read? || it.declaration.refused_voice("relay") }

    # The switches of what he did by it. The approval is his yes to the command itself.
    def acts_since(id)
      Event.where(id: id.succ..).where.not(action: "approval_granted").select(&:by_owner?).filter_map do |event|
        kind = event.declared_act&.kind
        Limits.of_act(event.action, kind:) if kind && kind != "fact"
      end
    end

    def relay(verb, path, body)
      Brain::BearerAuth.with_tokens("t" => CALLERS.fetch(:relay)) do
        process verb.downcase, "#{path}.json", params: body.merge("quote" => "ok").to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
      end
    end

    def foco_off_with_its_door_open
      DoorSetting.of(%w[ focus ]).sole.turn_on
      Extension.find_by!(name: "focus").turn_off
      { extension_name: "focus", prov: "observado", source: "SRC-0001" }
    end
end
