require "test_helper"

# Dispatch parity (F-01, ADR-0002, spec/03 §5 and §7, P4-03): a tool call is an internal request to the command's own
# controller action, with the caller's token, so every command answers MCP what it answers the JSON face: the same
# envelope, the same refusals, the same events, told apart only by how the call came in (`via: mcp`, never `cli`). No
# tool reaches the domain any other way: a code that tries another path, an action the token may not call and a param
# the schema refuses all stop where the JSON face stops them.
class McpDispatchParityTest < ActionDispatch::IntegrationTest
  include SweepMemoryRuns
  include DropFixtures, McpCalls, FullMemory, CatalogSamples

  setup :let_agents_bring_all

  # The owner's literal yes: a relayed owner act whose gate takes the owner's answer needs one (P3-04).
  QUOTE = "ok"

  # A path's record, for the commands whose route names one: the params, or a call that makes the record (an agent's
  # fact, which an agent may undo).
  SAMPLES = {
    "actions.update" => { "id" => "TASK-0902" },
    # A task's writes (P3-07), each on its own fixture task; both faces run rolled back, so they meet the same state.
    "actions.close" => { "task_id" => "TASK-0901" }, "actions.move" => -> { acting_as(:owner) { Task.open(title: "Lavar as assadeiras grandes") }.then { { "task_id" => it.code } } }, "actions.reopen" => { "task_id" => "TASK-0906" },
    "actions.drop" => { "task_id" => "TASK-0904" }, "actions.unpark" => { "task_id" => "TASK-0905" },
    # Its own task: Revisão's merge below takes TASK-0908 out of the open tasks.
    "actions.park" => -> { acting_as(:owner) { Task.open(title: "Afiar as facas de pão") }.then { { "task_id" => it.code } } },
    "actions.confirm_due" => { "task_id" => "TASK-0903" },
    "plan.add_deliverable" => { "project_id" => "PROJ-91" },
    "plan.revise_deliverable" => { "id" => "PROJ-91.2" }, "plan.set_deliverable" => { "deliverable_id" => "PROJ-92.1" },
    "plan.revise_goal" => { "id" => "GOAL-92" }, "plan.close_goal" => { "goal_id" => "GOAL-91" }, "plan.add_project" => { "goal_id" => "GOAL-92" },
    "plan.revise_project" => { "id" => "PROJ-92" }, "plan.close_project" => { "project_id" => "PROJ-93" },
    "plan.declare_progress" => { "node_id" => "GOAL-92" }, "plan.retract_progress" => { "node_id" => "GOAL-91" },
    # A removal takes a node nothing refers to: the frozen goal (with its project), and a project made by the owner.
    "plan.remove_goal" => { "id" => "GOAL-93" },
    "plan.remove_project" => -> { { "id" => acting_as(:owner) { goals(:produtores).add_project(title: "Feira de produtores em janeiro") }.code } },
    "people.update" => { "id" => "sonia-demo" }, "people.alias" => { "person_id" => "caio-demo" },
    "people.merge" => -> { { "person_id" => acting_as(:owner) { Person.add(name: "Heitor-demo", slug: "heitor-demo-2") }.slug } },
    "decisions.supersede" => { "decision_id" => "DEC-0903" }, "deliveries.revise" => { "id" => "WIN-0901" },
    "memory.conversation_rename" => { "id" => 9102 }, "memory.conversation_delete" => { "id" => 9101 },
    "memory.model_show" => { "id" => "mm-proj-91" },
    "runs.show" => { "id" => 9102 }, "runs.retry" => { "run_id" => 9101 }, "runs.resume" => { "run_id" => 9103 }, "runs.cancel" => { "run_id" => 9104 },
    "events.undo" => -> { acting_as(:agent) { tasks(:forno).add_note("Pedir lenha.", prov: "observado", source: "SRC-0001") }.then { { "event_id" => Event.order(:id).last.id } } },
    # Revisão's writes (P3-08), each on a record no other example takes: the relay test runs them one after another.
    "actions.merge" => { "task_id" => "TASK-0908" }, "actions.not_dup" => { "task_id" => "TASK-0908" },
    "proposals.accept" => { "proposal_id" => "PROP-0901" },
    "proposals.reject" => -> { { "proposal_id" => acting_as(:agent) { Proposal.propose(kind: "outro", summary: "Trocar a lenha de fornecedor", prov: "observado", source: "SRC-0001") }.code } },
    "questions.answer" => { "question_id" => "ASK-0901" }, "questions.drop" => { "question_id" => "ASK-0902" },
    "questions.reply" => { "question_id" => "ASK-0901" }, "questions.retract_answer" => { "question_id" => "ASK-0901" },
    "questions.applied" => { "question_id" => "ASK-0905" }, "questions.resume" => { "question_id" => "ASK-0904" },
    # An export he asked to send to Drive (P6-03d), one of its own for each; the relay's yes names what he was shown.
    **%w[ doors.export_send doors.export_drop doors.export_show ].index_with do |name|
      -> { acting_as(:owner) { export_to_drive }.then { { (name.end_with?("show") ? "id" : "export_id") => it.code, **(name.end_with?("send") ? { "digest" => it.drive.digest } : {}) } } }
    end,
    # The pipeline's (P4-06): the artifact on the inbox's Slack snapshot, the discard on its manual, and the archive on an
    # original of its own whose artifact is written.
    "inbox.extract_text" => { "document_id" => "SRC-0905" }, "inbox.artifact_write" => { "document_id" => "SRC-0904" },
    "inbox.discard" => { "document_id" => "SRC-0905" },
    "inbox.note_update" => -> { acting_as(:owner) { InboxDump.active&.cancel }; { "document_id" => quick_note.code } },
    # The mark of "visto" (P3-12b) on an original of its own, which nothing has seen yet; both faces run rolled back.
    "inbox.seen" => -> {
      acting_as(:agent) do
        original = Original.snapshot(key: "slack-amostra-visto", content: "marina-demo: a amostra da marca de visto.", prov: "doc", source: "slack-amostra-visto")
        { "document_id" => original.code }
      end
    },
    "inbox.archive" => -> {
      acting_as(:agent) do
        original = Original.snapshot(key: "slack-entregas", content: "sonia-demo: a nota fiscal da farinha chegou.", prov: "doc", source: "slack-entregas")
        Artifact.write(original:, kind: "conector", title: "Slack: a nota da farinha", prov: "doc", source: original.code)
        { "document_id" => original.code }
      end
    },
    # The extensions' switches (P3-16b), as CatalogSamples has them.
    "settings.extension_on" => -> { Extension.find_or_create_by!(name: "granola") { it.version = "1.0.0" }.update_columns(enabled: false); { "extension_name" => "granola" } },
    "settings.extension_off" => -> { Extension.find_or_create_by!(name: "jira") { it.version = "1.0.0" }.update_columns(enabled: true); { "extension_name" => "jira" } },
    "settings.native_off" => -> {
      Extension.find_or_create_by!(name: "forno_painel") { it.kind, it.version, it.source = Extension::Native::KIND, "1.0.0", "extensions-dev" }.update_columns(enabled: true)
      { "name" => "forno_painel" }
    },
    # Saúde's fix (P3-16e), of a data folder that others may read.
    "health.fix" => -> { @health_machine.mode = 0o755; { "finding_check" => "instance" } },
    # Configurações' writes (P3-13): a page whose key the owner set, so a reset gives it back, and a memory slot whose
    # vendor takes a key (the demo's memory runs locally).
    "settings.area_update" => { "slug" => "producao" }, "settings.number_key_set" => { "page" => "decisoes" },
    "settings.number_key_reset" => -> { acting_as(:owner) { Preference.current.set_number_key("pessoas", "9") }; { "page" => "pessoas" } },
    "settings.credential_set" => -> {
      acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "openai", "key" => "chave-demo-antes" } }) }
      { "slot" => "llm" }
    },
    # Rotina, Fontes, Repositórios and Portas (P3-13), each on a record made by the owner for the test.
    "settings.shift_remove" => -> { { "id" => acting_as(:owner) { Shift.add(days: "7", start_time: "09:00", end_time: "12:00") }.sole.id } },
    "settings.source_update" => -> { { "id" => slack_source("slack-amostra-edicao").id } },
    "settings.source_remove" => -> { { "id" => slack_source("slack-amostra-tirar").id } },
    "settings.repository_remove" => -> { { "id" => Repository.create!(path: Dir.mktmpdir("repo-amostra")).id } },
    "settings.door_on" => { "door" => "backup" },
    "settings.rule_withdraw" => -> { Harness.of("claude-code").rules_file.add("Bash(git:*)"); { "agent" => "claude-code" } },
    "settings.door_off" => -> { acting_as(:owner) { Extension.turn_on("focus"); DoorSetting.of([ "focus" ]).sole.turn_on }; { "door" => "focus" } },
    # Auto-sync's times (P4-11a): the time is in the body, so the path names no record; the owner sets one first, unless the
    # add's example already did.
    "settings.auto_sync_time_remove" => -> {
      acting_as(:owner) { Preference.current.add_auto_sync_time("07:40") } unless AutoSync::Settings.current.times.include?("07:40")
      {}
    }
  }.freeze

  # A body other than the command's own example, for a command whose example names something only the owner's machine
  # has: the repository's folder, a clone made for the test.
  BODIES = {
    "settings.repository_add" => -> { { "path" => clone_folder("forno-e-farinha") } },
    # The drop's two (P3-12c): a file of its own on this machine, which the copy captures and the move takes away.
    "inbox.capture" => -> { { "paths" => [ sample_file("amostra-mcp-captura.txt") ] } },
    "inbox.move" => -> { { "paths" => [ sample_file("amostra-mcp-movimento.txt") ] } }
  }.freeze

  # What a command acts on that its path does not name: the profile, which the demo's fixtures leave out, and the change
  # an agent proposed to it (C-10), made again before each command that takes it, as the relay test applies one and
  # discards the next.
  SETUPS = {
    "settings.update_check" => -> { stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]") },
    "health.fix_safe" => -> { @health_machine.mode = 0o755 },
    "settings.profile_update" => -> { profile }, "settings.profile_propose" => -> { profile },
    "settings.profile_apply" => -> { proposed_profile }, "settings.profile_discard" => -> { proposed_profile },
    "settings.source_add" => -> { turn_on "slack" },
    # A read is reported for a listed source of an extension that is on (P4-07): the bakery's Slack channel.
    "sources.report" => -> { slack_source },
    # The fetch runs while git_repos is on (P4-07 part B); the demo follows no repository, so it fetches none.
    "sources.repos_fetch" => -> { Extension.find_or_create_by!(name: "git_repos") { it.version = "1.0.0" }.update!(enabled: true) },
    # Reflect and the mental models run in full mode only (P5-07), on the fake Hindsight, whose pages outlive the rolled
    # back faces: the catalog is synced first, so both faces' sync keeps what the other met.
    "memory.mental_models_set" => -> { full_memory }, "memory.reflect" => -> { full_memory }, "memory.models_list" => -> { full_memory(synced: true) },
    "memory.models_sync" => -> { full_memory(synced: true) }, "memory.model_show" => -> { full_memory(synced: true) },
    "memory.models_refresh" => -> { full_memory(synced: true) },
    # The memory server's update (P5-10h) starts only where there is one to make: the state naming another image,
    # and the fake Hindsight answering (SweepMemoryRuns).
    "memory.update" => -> { an_update_to_make },
    # The doc links' target is a process (P3-11c): the processes' extension is on for the Core's two examples, and the
    # unlink's needs the link: the one the relay's example just made, else one of the agent's, which it may lift alone
    # (the owner's it may not, #71).
    "docs.link" => -> { acting_as(:owner) { extensions(:processes).turn_on } },
    "docs.unlink" => -> {
      acting_as(:owner) { extensions(:processes).turn_on }
      acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: "https://docs.google.com/document/d/1AbCdEfGhI/edit", **provenance_of(:agent)) } if DocLink.none?
    }
  }.freeze

  setup do
    CommandProbeStore.reset!
    BrainMcp::Endpoint.reset!
  end

  # What a face takes from the disk, which no rollback gives back: put there again before the other face.
  ON_DISK = { "settings.rule_withdraw" => -> { Harness.of("claude-code").rules_file.add("Bash(git:*)") },
    "settings.update_check" => -> { FileUtils.rm_f(Update.state.path) }, # a look under a minute old would answer
    **%w[ health.fix health.fix_safe ].index_with { -> { @health_machine.mode = 0o755 } } }.freeze

  test "answers every Core command's example the same by MCP as by the JSON face, events included" do
    token = mcp_token(:write)
    freeze_time # the answers carry the time they were made (Saúde's checked_at)

    each_core_entry do |entry, group, action|
      params = example_of(entry)
      json = by_json_face(entry, params, token)
      ON_DISK[entry.name]&.then { instance_exec(&it) }
      mcp = by_mcp(group, action, params, token)

      assert_equal json[:body]["ok"], mcp[:body]["ok"], "#{entry.name}: #{json[:body]} vs #{mcp[:body]}"
      assert_equal without_via(json[:body]), without_via(mcp[:body]), entry.name
      assert_equal json[:events], mcp[:events], "#{entry.name}: #{json[:events]} vs #{mcp[:events]}"
      assert_equal json[:body]["ok"] != true, mcp[:error], entry.name
    end
  end

  test "succeeds by MCP on every Core command's example for a relay token quoting the owner, owner acts included" do
    token = mcp_token(:relay)

    each_core_entry do |entry, group, action|
      # A command only an agent may call refuses a relay as it refuses the owner (Declaration `agent_only`): the write
      # token's test above covers both of its faces.
      next if entry.declaration.agent_only?

      arguments = { action:, params: example_of(entry) }
      arguments[:quote] = QUOTE unless entry.declaration.read?
      last = Event.maximum(:id).to_i
      runs_before = Run.maximum(:id).to_i
      body, error = mcp_call(group, arguments, token:)
      CommandProbeStore.reset!

      assert_equal true, body["ok"], "#{entry.name}: #{body}"
      assert_not error, entry.name
      # A relayed event says how the owner's words came in; it keeps them, except where the record's text must not
      # outlive it (an /ask conversation, P-14), whose events keep no quote at all.
      relayed = Event.where("id > ?", last).select { it.presence == "agent" && (it.quote.present? || it.particulars["via"] == "mcp") }
      assert relayed.all? { it.quote.in?([ QUOTE, nil ]) && it.particulars["via"] == "mcp" }, entry.name
      assert relayed.none? { it.quote.present? && it.eventable_type == "Conversation" }, entry.name
      assert relayed.any?, "#{entry.name} recorded no relayed event" if entry.kind == "owner_act"

      # The Memória screen is one live job at a time, and a relayed owner act of it starts one that never performs
      # here: cancelled under the sweep's four bounds (SweepMemoryRuns), so the next owner act is not refused busy.
      drain_memory_runs(runs_before)
    end
  end

  test "refuses by MCP exactly as the JSON face refuses" do
    read, write = mcp_token(:read), mcp_token(:write)
    long = "a" * (Brain::Commands::Declaration::MAX_LENGTH + 1)

    [
      [ "people.add", { "name" => "Fulana", "source" => "conversa" }, read, "forbidden_presence" ],
      [ "actions.open", { "title" => "Ligar", "progress" => 1 }, write, "usage" ],
      [ "actions.open", { "title" => long }, write, "usage" ],
      [ "actions.open", { "title" => "Ligar", "prov" => "palpite" }, write, "usage" ],
      [ "probes.list", { "limit" => 2 }, write, "usage" ],
      [ "probes.create", { "title" => "   " }, write, "validation" ],
      [ "actions.update", { "id" => "TASK-9999", "due" => "sex" }, write, "not_found" ],
      [ "forms.preview", { "kind" => "due", "text" => "sex", "quote" => QUOTE }, write, "usage" ]
    ].each do |name, params, token, code|
      entry = Brain::Commands::Catalog.find(name)
      group, action = group_of(entry)
      json = by_json_face(entry, params, token)
      mcp = by_mcp(group, action, params, token)

      assert_equal code, json[:body].dig("error", "code"), "#{name}: #{json[:body]}"
      assert_equal json[:body], mcp[:body], name
      assert mcp[:error], name
      assert_empty mcp[:events], name
    end
  end

  test "records a relayed act with the owner's words and via mcp, and drops the quote of a token that may not relay" do
    relay, write = mcp_token(:relay), mcp_token(:write)

    body, = mcp_call("brain_tasks", { action: "open", params: { title: "Ligar para a farinheira", prov: "declarado", source: "conversa" }, quote: QUOTE }, token: relay)
    assert body["ok"], body.inspect
    relayed = Event.order(:id).last
    assert_equal [ QUOTE, "mcp", "claude-code" ], [ relayed.quote, relayed.particulars["via"], relayed.actor_name ]

    body, = mcp_call("brain_tasks", { action: "open", params: { title: "Conferir o forno", prov: "declarado", source: "conversa", quote: QUOTE } }, token: relay)
    assert body["ok"], body.inspect
    assert_equal [ QUOTE, "mcp" ], Event.order(:id).last.then { [ it.quote, it.particulars["via"] ] }

    body, = mcp_call("brain_tasks", { action: "open", params: { title: "Encomendar fermento", prov: "declarado", source: "conversa" }, quote: QUOTE }, token: write)
    assert body["ok"], body.inspect
    assert_equal [ nil, nil, "agent" ], Event.order(:id).last.then { [ it.quote, it.particulars["via"], it.presence ] }

    body, error = mcp_call("brain_tasks", { action: "open", params: { title: "Separar o sal", quote: "outra" }, quote: QUOTE }, token: relay)
    assert error
    assert_equal [ "usage", "quote" ], body["error"].values_at("code", "field")
  end

  test "refuses a code that tries to reach another path, and dispatches nothing" do
    token = mcp_token(:write)
    before = tasks(:forno).reload.updated_at

    [ "../pessoas", "TASK-0902/../TASK-0901", "TASK-0902?due=sex", "TASK-0902#x", "TASK-0902%2F", "", ".", "..", "TASK-0902..json",
      "TASK 0902", "TASK-0902 ", 12.5, nil, [ "TASK-0902" ], { "id" => "TASK-0902" } ].each do |id|
      body, error = mcp_call("brain_tasks", { action: "update", params: { id:, due: "sex" } }, token:)

      assert error, id.inspect
      assert_includes %w[ usage not_found ], body.dig("error", "code"), id.inspect
    end
    body, = mcp_call("brain_tasks", { action: "update", params: { id: "PROJ-91", due: "sex" } }, token:)
    assert_equal "not_found", body.dig("error", "code")
    body, = mcp_call("brain_tasks", { action: "update", params: { due: "sex" } }, token:)
    assert_equal [ "usage", "id" ], body["error"].values_at("code", "field")

    assert_equal before, tasks(:forno).reload.updated_at
  end

  test "refuses a call whose path would reach another controller action than its command's" do
    entry = Brain::Commands::Catalog.find("probes.create")
    astray = entry.with(declaration: entry.declaration.with(action: "index"))
    access = BrainMcp::Access.new(token: mcp_token(:write), scopes: %w[ read write ], presence: "agent")

    response = BrainMcp::Group.new("brain_probes", [ astray ]).call(access, { action: "create", params: { title: "Desviado" } })

    assert response.error?
    assert_equal "not_found", JSON.parse(response.content.first[:text]).dig("error", "code")
    assert CommandProbeStore.list.none? { it[:title] == "Desviado" }
  end

  test "refuses a call that is not an action and its params" do
    token = mcp_token(:write)

    [
      [ { action: "close", params: {} }, "not_found" ],
      [ { action: "open; drop", params: {} }, "not_found" ],
      [ { action: 1 }, "usage" ],
      [ { params: {} }, "usage" ],
      [ { action: "list", params: [ 1 ] }, "usage" ],
      [ { action: "list", params: "x" }, "usage" ],
      [ { action: "list", extra: 1 }, "usage" ]
    ].each do |arguments, code|
      body, error = mcp_call("brain_probes", arguments, token:)

      assert error, arguments.inspect
      assert_equal code, body.dig("error", "code"), arguments.inspect
    end

    mcp_rpc "tools/call", { name: "brain_nada", arguments: { action: "describe" } }, token:, id: 9
    assert response.parsed_body["error"], response.body
  end

  test "dispatches an action a token cannot see to the command layer, which refuses it" do
    body, error = mcp_call("brain_people", { action: "add", params: { name: "Fulana", source: "conversa" } }, token: mcp_token(:read))

    assert error
    assert_equal "forbidden_presence", body.dig("error", "code")
    assert_equal I18n.t("brain.errors.scope_required", needed: "write"), body.dig("error", "message")
  end

  # Issue #80: a title or a document can carry words no screen shows (U+E0000 and on), and the model that reads the answer
  # would read them. They come written out, whichever tool answers, and the data is the same.
  test "writes out what a reader cannot see, in a command's answer, a read tool's and a document's text" do
    hidden = "forno\u200B\u{E0061}\u{E0062}\u202E"
    tasks(:forno).update_column(:title, hidden)
    originals(:reuniao_obra).update_column(:extracted_text, hidden)
    token = mcp_token(:read)

    [ [ "brain_memory", { action: "recall", params: { question: "como está a TASK-0901?" } } ], [ "brain_actions", {} ],
      [ "brain_inbox", { action: "extract_text", params: { document_id: originals(:reuniao_obra).code } } ] ].each do |tool, arguments|
      body, error = mcp_call(tool, arguments, token:)
      text = response.parsed_body.dig("result", "content", 0, "text")

      assert_not error, text
      assert strings_in(body).any? { it.to_s.include?(hidden) }, tool
      assert_no_match Brain::Invisible::HIDDEN, text, tool
      assert_includes text, 'forno\\u200b\\udb40\\udc61\\udb40\\udc62\\u202e', tool
    end
  end

  test "writes it out on the JSON face read directly too, an answer's and an error's" do
    hidden = "Conferir o forno a lenha\u200B\u{E0061}"
    tasks(:forno).update_column(:title, hidden)

    get memory_recall_path(format: :json, question: "como está a TASK-0901?"), headers: { "Authorization" => "Bearer #{mcp_token(:read)}" }
    answers = [ response ]
    post tasks_path(format: :json), params: { title: "Conferir o forno a lenha", prov: "observado", source: "SRC-0001" }.to_json,
      headers: { "Authorization" => "Bearer #{mcp_token(:write)}", "Content-Type" => "application/json" }
    answers << response

    assert_equal [ 200, 409 ], answers.map(&:status)
    answers.each do |answer|
      assert_includes answer.body, 'lenha\\u200b\\udb40\\udc61'
      assert_no_match Brain::Invisible::HIDDEN, answer.body
      assert strings_in(answer.parsed_body).any? { it.to_s.include?(hidden) }
    end
  end

  test "carries agent text whole, escaped so no control character reaches a terminal" do
    token = mcp_token(:write)
    note = "\e[31mvermelho\e[0m linha parágrafo\u0085nel\u009b2J\u007f"

    body, = mcp_call("brain_probes", { action: "create", params: { title: "Forno \e]0;título\a", note: } }, token:)
    assert body["ok"], body.inspect

    mcp_rpc "tools/call", { name: "brain_probes", arguments: { action: "list" } }, token:, id: 4
    raw = response.body
    [ "\e", "\a", " ", " ", "\u0085", "\u009b", "\u007f" ].each { assert_not_includes raw, it }
    text = response.parsed_body.dig("result", "content", 0, "text")
    [ "\e", " ", "\u0085", "\u009b", "\u007f" ].each { assert_not_includes text, it }
    listed = JSON.parse(text).dig("data", "items").last
    assert_equal note, listed["note"]
    assert_equal "Forno \e]0;título\a", listed["title"]
  end

  test "answers each call with a fresh Current, so one call's voice and quote never reach the next" do
    token = mcp_token(:relay)
    Current.presence, Current.quote = "owner", "não repasse"

    result = BrainMcp::InternalDispatch.call(method: :post, path: "/tarefas.json", token:,
      params: { title: "Assar a broa", prov: "declarado", source: "conversa" })

    assert_equal 201, result[:status], result[:body].inspect
    assert_equal [ "agent", nil ], Event.order(:id).last.then { [ it.presence, it.quote ] }
    assert_equal [ "owner", "não repasse" ], [ Current.presence, Current.quote ]
  ensure
    Current.reset
  end

  test "starts each dispatch with a fresh Current, so a voice the caller held never reaches the call's events" do
    token = mcp_token(:write)
    Current.actor_kind, Current.lent_voice, Current.command = "extension", "owner", "batches.bake"

    result = BrainMcp::InternalDispatch.call(method: :post, path: "/tarefas.json", token:,
      params: { title: "Assar a broa", prov: "declarado", source: "conversa" })

    assert_equal 201, result[:status], result[:body].inspect
    assert_equal [ "agent", "agent", nil ], Event.order(:id).last.then { [ it.presence, it.actor_kind, it.quote ] }
    assert_equal [ "extension", "owner", "batches.bake" ], [ Current.actor_kind, Current.lent_voice, Current.command ]
  ensure
    Current.reset
  end

  test "puts the caller's Current back when the dispatched action raises" do
    Current.presence, Current.quote = "owner", "não repasse"
    token = mcp_token(:read)
    routes = Rails.application.routes
    routes.define_singleton_method(:call) { |_env| Current.presence, Current.quote, Current.actor_kind = "agent", "vazou", "extension"; raise "o roteador caiu" }

    error = assert_raises(RuntimeError) { BrainMcp::InternalDispatch.call(method: :get, path: "/command_probes.json", token:) }
    assert_equal "o roteador caiu", error.message
    assert_equal [ "owner", "não repasse", "owner" ], [ Current.presence, Current.quote, Current.actor_kind ]
  ensure
    routes&.singleton_class&.send(:remove_method, :call) if routes&.singleton_methods&.include?(:call)
    Current.reset
  end

  test "refuses a quote on a read with the same words by MCP, at the top level or in the params, as on the JSON face" do
    token = mcp_token(:relay)
    get "/formularios/previa.json", params: { kind: "due", text: "sex", quote: QUOTE }, headers: { "Authorization" => "Bearer #{token}" }
    json = response.parsed_body

    assert_equal [ "usage", "quote" ], json["error"].values_at("code", "field")
    assert_equal I18n.t("brain.errors.quote_on_read", command: "forms.preview"), json.dig("error", "message")

    top, top_error = mcp_call("brain_forms", { action: "preview", params: { kind: "due", text: "sex" }, quote: QUOTE }, token:)
    inside, inside_error = mcp_call("brain_forms", { action: "preview", params: { kind: "due", text: "sex", quote: QUOTE } }, token:)

    assert_equal [ json, json ], [ top, inside ]
    assert top_error && inside_error
  end

  test "refuses a relayed quote past the length cap on both faces, and records nothing" do
    token = mcp_token(:relay)
    max = Brain::Commands::Declaration::MAX_LENGTH
    task = { title: "Conferir o forno", prov: "declarado", source: "conversa" }
    headers = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }

    assert_no_difference -> { Event.count } do
      post "/tarefas.json", params: task.merge(quote: "ç" * (max + 1)).to_json, headers: headers
      assert_response :bad_request
      json = response.parsed_body
      assert_equal [ "usage", "quote" ], json["error"].values_at("code", "field")
      assert_equal I18n.t("brain.errors.param_too_long", field: "quote", max:), json.dig("error", "message")

      body, error = mcp_call("brain_tasks", { action: "open", params: task, quote: "ç" * (max + 1) }, token:)
      assert error
      assert_equal json, body
    end

    body, = mcp_call("brain_tasks", { action: "open", params: task, quote: "ç" * max }, token:)
    assert body["ok"], body.inspect
    assert_equal max, Event.order(:id).last.quote.length
  end

  private
    # Every string of an answer, however deep.
    def strings_in(value)
      case value
      when Hash then strings_in(value.values)
      when Array then value.flat_map { strings_in(it) }
      else [ value ]
      end
    end

    def each_core_entry
      BrainMcp::Group.all.each do |group|
        group.actions.each { |action, entry| yield entry, group.name, action }
      end
    end

    def group_of(entry)
      group = BrainMcp::Group.all.find { it.actions.value?(entry) }
      [ group.name, group.actions.key(entry) ]
    end

    # A file on this machine for a drop's example, with bytes of its own.
    def sample_file(name)
      drop_file(drop_folder.join(name)).to_s
    end

    # The command's own example, with the record its path names and the provenance an agent's fact states (C-05).
    def example_of(entry)
      SETUPS[entry.name]&.then { instance_exec(&it) }
      params = (BODIES[entry.name] ? instance_exec(&BODIES[entry.name]) : entry.example).dup
      params["prov"] = "observado" if entry.schema["properties"].key?("prov")
      params["source"] ||= "SRC-0001" if entry.schema["properties"].key?("source")
      params.merge(sample(entry))
    end

    def sample(entry)
      return {} unless entry.path.include?(":")

      made = SAMPLES.fetch(entry.name) { flunk "#{entry.name}'s path names a record: add a sample to SAMPLES" }
      (@samples ||= {})[entry.name] ||= made.respond_to?(:call) ? instance_exec(&made) : made
    end

    def profile
      Profile.current.tap { |profile| acting_as(:owner) { profile.revise(name: "Você (demo)", role: "sócio-padeiro") } if profile.new_record? }
    end

    # A Slack channel of the bakery on Fontes, with the slack extension on.
    def slack_source(key = "slack-forno-e-farinha")
      turn_on "slack"
      Source.find_by(kind: "slack", key:) || acting_as(:owner) { Source.add(kind: "slack", key:, window: "2d") }
    end

    # Each proposal says something new: the one before may have been applied already.
    def proposed_profile
      profile.then do |profile|
        about = "Respondo pela abertura do segundo ponto (#{@proposals = @proposals.to_i + 1})."
        profile.proposal || acting_as(:agent) { profile.propose(about:, prov: "doc", source: "SRC-0001") }
      end
    end

    # The JSON face's answer, and the events it recorded, rolled back after, so MCP meets the same state.
    def by_json_face(entry, params, token)
      names = entry.path.scan(/:(\w+)/).flatten
      path = entry.path.gsub(/:(\w+)/) { params[$1].to_s } + ".json"
      rest = params.except(*names)
      headers = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }

      recorded(rollback: true) do
        if entry.verb == "GET"
          get path, params: rest, headers: headers.except("Content-Type")
        else
          process entry.verb.downcase.to_sym, path, params: rest.to_json, headers:
        end
        response.parsed_body
      end
    end

    def by_mcp(group, action, params, token)
      error = nil
      recorded(rollback: true) do
        body, error = mcp_call(group, { action:, params: }, token:)
        body
      end.merge(error:)
    end

    def recorded(rollback:)
      last = Event.maximum(:id).to_i
      outcome = nil
      # Not joinable, as a request's own is: a look for a release refuses to call out inside one of the app's.
      ActiveRecord::Base.transaction(requires_new: true, joinable: false) do
        body = yield
        events = Event.where("id > ?", last).order(:id).map { { "action" => it.action, "presence" => it.presence, "actor" => it.actor_name, "via" => it.particulars["via"], "quote" => it.quote } }
        outcome = { body:, events: }
        raise ActiveRecord::Rollback if rollback
      end
      CommandProbeStore.reset!
      outcome
    end

    def without_via(body)
      body.deep_dup.tap { it["data"]&.delete("via") if it["data"].is_a?(Hash) }
    end
end
