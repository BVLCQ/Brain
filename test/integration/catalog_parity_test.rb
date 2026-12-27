require "test_helper"

# Catalog parity (F-01, M-02, spec/03 §7), as a skeleton Phase 3 grows: every command has a route, a summary, an HTML
# control (or the reason it has none) and a JSON success on the demo fixtures, and every write the owner's pages make is
# either a command or on the list of those still to become one, so a new write cannot slip in uncounted. P3-16 completes
# it; the CLI's `--dry-run` and MCP's `describe` entries join it with Phase 4. The test-only extension is on, so its
# commands (P3-02) take every check the Core's do.
class CatalogParityTest < ActionDispatch::IntegrationTest
  include TestExtension, CatalogSamples, SweepMemoryRuns

  # The writes behind ApplicationController that are not commands yet: the owner's pages make them, with no JSON face.
  # Each Phase 3 task that declares one removes it here (the test below fails while it is on both), so the list only
  # shrinks.
  # P5-10b took the screen's new writes (`memory.sync`, `memory.rebuild`, `memory.repair`) and P5-10f the three
  # P5-10a left (`memory.mode_set`, `memory.provider_set` with the pasted key, `memory.slot_test` —
  # docs/plan/checklists/P5-10.md); P5-10h took Atualizar (`memory.update`): every write of the screen is a command.
  NOT_YET_COMMANDS = %w[
    configurations/native_extensions#create configurations/native_extensions#destroy
    configurations/extensions/activations#create configurations/extensions/deactivations#create
    configurations/uninstalls#create
    configurations/update_checks#create configurations/update_installations#create
    configurations/health_checks#create configurations/health_fixes#create configurations/safe_health_fixes#create
    configurations/support_bundles#create
    documents/reveals#create
  ].freeze

  # The one action every served extension command goes through (ExtensionCommandsController): a write route the catalog
  # lists as many commands, one per extension command that is on (P3-02), so it stands for them below.
  EXTENSION_DOOR = "extension_commands#call".freeze

  # The commands official extensions register and do not serve yet: they are in the registry for R5, with no route, so
  # they are not in the catalog. The phase task that serves each one takes it off this list (P3-11a took the processes';
  # P3-11b took the opportunities' but `opportunities.rubric`, whose read is the `brain://rubric/ice` resource the
  # extension serves itself, P4-12), and the list only shrinks. The routine commands of P4-12's test extensions
  # (`batches.count`, `encomendas.pack`), and Foco's (`focus.remove_closed`, P6-02f: what Auto-sync alone does, which nobody may ask for), are
  # the command the routine runs inside (R5): registered, never served.
  # `git_repos.fetch` is the one the Core's
  # `sources.repos_fetch` serves it (ADR-0019 item 7), until P4-12 gives the extension a group of its own.
  NOT_YET_SERVED = %w[
    batches.count encomendas.pack
    focus.remove_closed
    git_repos.fetch
    opportunities.rubric
  ].freeze

  # Opens the owner's session: its routes are not commands, whatever their verb.
  SIGN_IN = %w[ sessions#create dev/sessions#create ].freeze

  # The writes that never become commands, because they are the owner's in his own session by rule: issuing and revoking
  # a token, and authorizing the one a terminal asks for (spec/03 §3, P4-01). A command would open them to a token, and
  # no token may mint or widen one, not even one relaying the owner. Each is listed with that reason and stays a page's.
  #
  # Conectar issues an agent's token, a scope's switch issues a new one, and Desconectar revokes it, for the same reason;
  # Testar agora and an agent's config folder go with them, as they start a program or point Brain's writes in the
  # owner's home on his word alone (P4-08, ADR-0016 item 12). Where the backup's copies go, and showing one in its folder,
  # are of the same kind (P6-05a, ADR-0025): no agent names a folder, and none opens a window on his screen. Another Brain in
  # place of today's, and the end of one it kept, are the owner's in person too (P6-05c, P6-05d, ADR-0025 items 26 and
  # 29). So is reading again a PDF that broke the reader (ADR-0026): an agent would ask without end. The setup's own buttons are
  # his page's: who he is, what he answers there (an agent has `inbox.note` and `inbox.capture`), Pular (it has `actions.open`),
  # Continuar on Seu agente and on O que você quer usar, whose switches are Extensões' own, and the tree of his goals, approved
  # whole (it has `plan.add_goal`, `plan.add_project` and `plan.add_deliverable`, each with his words). So are Memória's Continuar and
  # Instalar a memória, which may make the system ask for his password on his screen (it has `memory.mode_set` and its kin).
  # Whether Brain opens at login, and the wizard's check of the computer, are his at the screen as well (P8-04f, ADR-0031): the
  # first changes the computer, and both speak of one that an agent elsewhere cannot see.
  # So is the folder a goal's exports go to (P6-04): an agent names no folder of his computer.
  # So is the demo, a program on his computer that he alone opens, enters and closes (P-17, P8-04l).
  OWNER_IN_PERSON = %w[
    configurations/access_tokens#create configurations/access_tokens#destroy configurations/agent_authorizations#create
    configurations/agent_connections#create configurations/agent_connections#destroy configurations/agent_probes#create
    configurations/agent_config_folders#update configurations/agent_scopes#update configurations/connection_probes#create
    configurations/backup#update configurations/backup_reveals#create configurations/restores#create configurations/restores#destroy configurations/imports#create configurations/import_keys#create
    documents/rereadings#create setup/introductions#create setup/answers#create setup/skips#create setup/agents#create setup/extension_choices#create setup/source_choices#create setup/trees#create setup/plan_drafts#create setup/plan_drafts#update setup/plan_drafts#destroy
    setup/plan_draft_acceptances#create setup/login_starts#update setup/machine_checks#create
    setup/demos#create setup/demos#destroy setup/demo_entries#create
    setup/memories#create setup/memory_installs#create goals/export_folders#update
  ].freeze

  # Development and test only (test/static/dev_routes_test.rb): writes for the people who build Brain, never the owner's.
  # The styleguide starts the fake live job (P3-06) through one.
  DEVELOPMENT = %w[ dev/runs#create ].freeze

  # The doors a program opens with a token Brain verifies itself, which never become commands and are no page's: the
  # recall hook (P5-06, spec/05 §5), which the script Conectar installs posts the agent's prompt to. It is in no catalog
  # because it answers the framed context as text, not the command envelope, and a prompt is no CLI flag (ADR-0023 item
  # 2); the owner's session is no way in (test/integration/recall_hook_test.rb). Each is listed with that reason and
  # stays a route: the test below holds each to both.
  TOKEN_DOORS = %w[ hooks/recalls#create ].freeze

  # A command whose page has one form for two, and a choice beside it that says where the form posts: Documentos' Copiar
  # and Mover (DocumentsWritesSystemTest presses each).
  CHOSEN = %w[ inbox.move ].freeze

  # Where the HTML face has the control that sends a command that writes: the page, and the form it posts.
  CONTROLS = {
    "probes.create" => "/command_probes",
    "actions.open" => "/tarefas/nova",
    "actions.update" => "/tarefas/TASK-0902/editar",
    "people.add" => "/pessoas/nova",
    "people.update" => "/pessoas/sonia-demo/editar",
    "people.alias" => "/pessoas/caio-demo/apelidos/editar",
    "people.merge" => "/pessoas/heitor-demo-2/unificacao/nova",
    "decisions.add" => "/decisoes/nova",
    "decisions.supersede" => "/decisoes/DEC-0903/substituicao/nova",
    "deliveries.revise" => "/conquistas/WIN-0901/editar",
    "plan.add_deliverable" => "/planejamento/PROJ-91/entregaveis/novo",
    "plan.revise_deliverable" => "/planejamento/PROJ-91.2/editar", "plan.set_deliverable" => "/planejamento/PROJ-92.1/estado/mudar",
    "plan.add_goal" => "/planejamento/novo-objetivo", "plan.revise_goal" => "/planejamento/GOAL-92/editar",
    "plan.close_goal" => "/planejamento/GOAL-91", "plan.remove_goal" => "/planejamento/GOAL-93",
    "plan.add_project" => "/planejamento/GOAL-92/projetos/novo", "plan.revise_project" => "/planejamento/PROJ-92/editar",
    "plan.close_project" => "/planejamento/PROJ-93",
    "plan.remove_project" => -> { "/planejamento/#{sample(Brain::Commands::Catalog.find("plan.remove_project"), "id")}" },
    "plan.declare_progress" => "/planejamento/GOAL-92/progresso/declarar", "plan.retract_progress" => "/planejamento/GOAL-91/progresso/declarar",
    "deliveries.record" => "/conquistas/nova",
    "events.undo" => "/atividade",
    "runs.retry" => "/execucoes/9101", "runs.resume" => "/execucoes/9103", "runs.cancel" => "/execucoes/9104",
    "settings.developer_mode_on" => "/configuracoes/extensoes/modo-desenvolvedor",
    "actions.close" => -> { "#{path_for(Brain::Commands::Catalog.find("actions.close"))}/nova" }, "actions.reopen" => "/tarefas/TASK-0906", "actions.drop" => "/tarefas/TASK-0904",
    "actions.park" => -> { path_for(Brain::Commands::Catalog.find("actions.park")).delete_suffix("/depois") },
    "actions.unpark" => "/tarefas/TASK-0905", "actions.confirm_due" => "/tarefas/TASK-0903",
    "actions.move" => "/tarefas",
    "inbox.capture" => "/documentos", "inbox.move" => "/documentos",
    # The writes of P3-12b: the note's form over Documentos, the marks on the reader and the caixa, the discard on the reader.
    "inbox.note" => "/documentos/notas/nova",
    "inbox.seen" => -> { "/documentos/#{sample(Brain::Commands::Catalog.find("inbox.seen"), "document_id")}" },
    "inbox.seen_all" => "/documentos", "inbox.discard" => -> { "/documentos/#{sample(Brain::Commands::Catalog.find("inbox.discard"), "document_id")}" },
    "settings.rule_withdraw" => -> { Harness.of("claude-code").rules_file.add("Bash(git:*)"); "/configuracoes/agentes?agente=claude-code" },
    "settings.developer_mode_off" => -> { acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }; "/configuracoes/extensoes/modo-desenvolvedor" },
    # Revisão's (P3-08): the open item's decision, a question's own page, and a duplicate pair, which a task like
    # TASK-0908 makes (the newer code leaves, the older stays).
    "actions.merge" => -> { duplicate_pair_page }, "actions.not_dup" => -> { duplicate_pair_page },
    "proposals.accept" => "/revisao/PROP-0901",
    "proposals.reject" => -> { "/revisao/#{sample(Brain::Commands::Catalog.find("proposals.reject"), "proposal_id")}" },
    "doors.export" => -> { acting_as(:owner) { extensions(:opportunities).turn_on }; "/portfolio?aba=mapa" },
    **%w[ doors.export_send doors.export_drop ].index_with { |name| -> { "/exportacoes/#{sample(Brain::Commands::Catalog.find(name), "export_id")}" } },
    "questions.answer" => "/revisao/ASK-0901", "questions.drop" => "/revisao/ASK-0902", "questions.reply" => "/revisao/ASK-0901",
    "questions.resume" => "/revisao/ASK-0904",
    "questions.retract_answer" => -> { acting_as(:owner) { questions(:empreiteiro).respond(answer: "caio-demo") }; "/revisao/ASK-0901" },
    "review.accept_batch" => "/revisao",
    "memory.ask" => "/perguntas/nova", "memory.conversation_rename" => "/perguntas/9101/renomear", "memory.conversation_delete" => "/perguntas/9102",
    # The Memória screen's writes (P5-10b, P5-10f, P5-10h): the mode cards' and the slots' forms, and the banks' and
    # server's buttons, on the screen; the rebuild's form is the dialog the preview frame draws (its own URL is where
    # the form is), and the update's is the gate's dialog over the screen (its button on the Servidor card).
    "memory.mode_set" => "/configuracoes/memoria", "memory.provider_set" => "/configuracoes/memoria",
    "memory.slot_test" => "/configuracoes/memoria",
    "memory.sync" => "/configuracoes/memoria",
    "memory.rebuild" => "/configuracoes/memoria/reconstrucao", "memory.repair" => "/configuracoes/memoria",
    "memory.update" => "/configuracoes/memoria",
    "settings.profile_update" => "/configuracoes/perfil/editar",
    "settings.profile_apply" => "/configuracoes/perfil",
    "settings.profile_discard" => "/configuracoes/perfil",
    "settings.area_add" => "/configuracoes/perfil/areas/nova",
    "settings.area_update" => "/configuracoes/perfil/areas/producao/editar",
    "settings.number_key_set" => "/configuracoes/atalhos",
    "settings.number_key_reset" => "/configuracoes/atalhos",
    "settings.credential_set" => "/configuracoes/memoria",
    "settings.shift_add" => "/configuracoes/rotina", "settings.shift_remove" => "/configuracoes/rotina",
    "settings.auto_sync_update" => "/configuracoes/rotina", "settings.auto_sync_time_add" => "/configuracoes/rotina", "settings.auto_sync_run" => "/configuracoes/rotina",
    "settings.auto_sync_time_remove" => -> { acting_as(:owner) { Preference.current.add_auto_sync_time("07:40") } unless AutoSync::Settings.current.times.include?("07:40"); "/configuracoes/rotina" },
    "settings.source_add" => "/configuracoes/fontes/nova", "settings.source_update" => "/configuracoes/fontes", "settings.source_remove" => "/configuracoes/fontes",
    "settings.repository_add" => "/configuracoes/repositorios", "settings.repository_remove" => "/configuracoes/repositorios",
    "inbox.agent_run" => "/documentos",
    "settings.door_on" => "/configuracoes/portas?porta=backup", "settings.door_off" => "/configuracoes/portas?porta=exports",
    "settings.theme_set" => "/configuracoes/aparencia",
    "doors.backup" => "/configuracoes/backup",
    # The `processes` extension's (P3-11a): each form over the extension's page, and the buttons of a process's page.
    "processes.add" => "/processes/add", "processes.update" => "/processes/update?code=PROC-0092",
    "processes.retire" => "/portfolio/processos/PROC-0091",
    "processes.reinstate" => -> { acting_as(:owner) { processes_processes(:caixa).retire(reason: "virou máquina") }; "/portfolio/processos/PROC-0092" },
    # The doc links' (P3-11c): the Core command's forms over the processes' record page; the Desligar needs the link
    # it lifts, made there once as the owner.
    "docs.link" => "/documentos/ligar/PROC-0091",
    "docs.unlink" => -> {
      acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: "https://example.com/amostra-do-desligar") }
      documents_doc_unlink_form_path(target: "PROC-0091", ref: "https://example.com/amostra-do-desligar")
    }
  }.freeze

  setup do
    CommandProbeStore.reset!
    turn_on_test_extension
    # The processes' commands are served while the extension is on (P3-11a), so they take every check below too.
    acting_as(:owner) { extensions(:processes).turn_on }
  end

  # The CLI's resolution (spec/03 §7, P4-02): the example `--help --agent` prints for each command, read back by the CLI
  # as a shell hands it the words, is the same call, with the same params, as the catalog declares.
  test "resolves every command's example on the CLI back to its method, path and params" do
    resolver = Brain::Cli::Resolver.new(JSON.parse(Brain::Commands::Catalog.as_json.to_json)["commands"])

    resolver.entries.each do |entry|
      values = resolver.path_params(entry).map { "x-#{it}" }
      # A secret comes through the standard input, never on the line (M-05).
      stdin = StringIO.new(resolver.secrets(entry).map { entry["example"][it] }.join("\n")) if resolver.secrets(entry).any?
      call = resolver.resolve(Brain::Cli::Help.example_argv(entry, values), stdin:)

      assert_equal [ entry["name"], entry["method"] ], [ call.name, call.method ]
      assert_equal entry["path"].gsub(/:(\w+)/) { "x-#{$1}" }, call.path, entry["name"]
      assert_equal entry["example"], call.params, entry["name"]
    end
    assert_includes resolver.entries.map { it["owner"] }, TestExtension::NAME, "the test extension's commands are resolved too"
  end

  # The CLI takes its own options (--url, --quote, --md…) and refuses secret ones (--token, --key…) wherever they stand,
  # so a param with one of those names could never be given on the CLI, and a `url` one would point the CLI elsewhere.
  # A secret param (`writeOnly`) is never a flag: the CLI reads it from the standard input, so its name may be one.
  test "names no command param like one of the CLI's own options or a secret it refuses as a flag" do
    clashes = Brain::Commands::Catalog.entries.flat_map do |entry|
      (entry.schema["properties"] || {}).reject { |_, spec| spec["writeOnly"] }.keys.filter_map do |param|
        flag = "--#{param.tr("_", "-")}"
        "#{entry.name} #{param}" if Brain::Cli::Arguments::OWN.include?(param.tr("-", "_")) || flag.match?(Brain::Cli::Arguments::SECRET)
      end
    end

    assert_empty clashes, "params the CLI cannot pass: rename them (spec/03 §4)"
  end

  test "serves every declared command with a route, under a unique name of the form area.verb" do
    assert_empty Brain::Commands::Catalog.orphans.map(&:name), "declared on an action no route serves"

    names = Brain::Commands::Catalog.entries.map(&:name)
    assert_equal names.uniq, names
    assert_operator names.size, :>=, 4
  end

  test "keeps the areas an extension may not be named after equal to the areas of the Core's commands" do
    core = Brain::Commands::Catalog.entries.select { it.owner == "core" }.map { it.name.split(".").first }.uniq.sort

    assert_equal core, Brain::Extensions::Points::CORE_COMMAND_AREAS.sort
  end

  test "refuses two controllers that declare the same command name, and counts an inherited declaration once" do
    declare = ->(controller_path) { Brain::Commands::Declaration.build("probes.list", controller_path:, action: :index, kind: :read, example: {}, ui: true) }
    one = declare.("command_probes")

    assert_equal [ one ], Brain::Commands::Catalog.unique([ one, one ])
    error = assert_raises(Brain::Commands::Catalog::DuplicateName) { Brain::Commands::Catalog.unique([ one, declare.("other_probes") ]) }
    assert_includes error.message, "probes.list"
  end

  test "words every entry's reasons and summary from the locale" do
    Brain::Commands::Catalog.entries.each do |entry|
      declaration = entry.declaration

      assert I18n.exists?(declaration.summary_locale), "#{entry.name}: no summary"
      assert I18n.exists?(declaration.irreversible_locale), "#{entry.name}: no reason it is irreversible" if declaration.irreversible
      assert I18n.exists?(declaration.no_ui_locale), "#{entry.name}: no reason it has no control" unless declaration.ui
    end
  end

  test "counts every write behind the owner's pages as a command or as one still to be" do
    commands = Brain::Commands::Catalog.declarations.map { "#{it.controller_path}##{it.action}" }
    writes = app_routes.reject { it.verb.in?(%w[ GET HEAD ]) }.map { endpoint(it) }.uniq - SIGN_IN - DEVELOPMENT - [ EXTENSION_DOOR ] - TOKEN_DOORS

    assert_empty writes - commands - NOT_YET_COMMANDS - OWNER_IN_PERSON, "a write that is neither a command nor listed in NOT_YET_COMMANDS"
    assert_empty OWNER_IN_PERSON - writes, "listed in OWNER_IN_PERSON but not a route any more"
    assert_empty OWNER_IN_PERSON & commands, "a write the owner makes in person only became a command"
    assert_empty NOT_YET_COMMANDS - writes, "listed in NOT_YET_COMMANDS but not a route any more"
    assert_empty NOT_YET_COMMANDS & commands, "a command still listed in NOT_YET_COMMANDS: take it off"
    assert_empty TOKEN_DOORS - app_routes.map { endpoint(it) }, "listed in TOKEN_DOORS but not a route any more"
    assert_empty TOKEN_DOORS & commands, "a program's door became a command: take it off TOKEN_DOORS"
  end

  test "lists an extension's commands, with their owner, only while it is on" do
    mine = ->(entries) { entries.select { it.name.start_with?("batches.") } }

    assert_equal %w[ batches.bake batches.discard batches.list ], mine.(Brain::Commands::Catalog.entries).map(&:name)
    assert_equal %w[ batches ], mine.(Brain::Commands::Catalog.entries).map(&:owner).uniq
    assert_equal %w[ batches ], Brain::Commands::Catalog.as_json["commands"].select { it["name"].start_with?("batches.") }.map { it["owner"] }.uniq

    turn_off_test_extension
    assert_empty mine.(Brain::Commands::Catalog.entries)
    assert_nil Brain::Commands::Catalog.find("batches.bake")

    turn_on_test_extension
    assert_equal %w[ batches.bake batches.discard batches.list ], mine.(Brain::Commands::Catalog.entries).map(&:name)
  end

  test "draws an extension's commands at their own addresses, with the verb its kind says, and no other catalog entry" do
    entries = Brain::Commands::Catalog.entries.select { it.owner == "batches" }.to_h { [ it.name, [ it.verb, it.path ] ] }

    assert_equal({ "batches.bake" => [ "POST", "/batches/bake" ], "batches.discard" => [ "POST", "/batches/discard" ], "batches.list" => [ "GET", "/batches/list" ] }, entries)
    assert_empty Brain::Commands::Catalog.orphans
  end

  test "serves every extension command that is in the catalog, and keeps the ones it cannot serve yet out of it" do
    assert_equal NOT_YET_SERVED, Brain::Commands::Catalog.unserved, "an extension command with no class to call: serve it, or list it in NOT_YET_SERVED"
    assert_empty Brain::Commands::Catalog.entries.map(&:name) & NOT_YET_SERVED
  end

  test "refuses a command name that a Core command and an extension's command both take" do
    core = Brain::Commands::Catalog.entries.find { it.owner == "core" }.declaration
    extension = Brain::Commands::Catalog.entries.find { it.owner == "batches" }.declaration.with(name: core.name)

    error = assert_raises(Brain::Commands::Catalog::DuplicateName) { Brain::Commands::Catalog.unique([ core, extension ]) }
    assert_includes error.message, core.name
    assert_includes error.message, "(batches)"
  end

  test "gives every command an HTML control, or the reason it has none" do
    get dev_session_path

    Brain::Commands::Catalog.entries.each do |entry|
      next unless entry.ui == true

      if entry.declaration.read?
        get path_for(entry)
        assert_response :success, "#{entry.name} promises an HTML face"
      else
        page = CONTROLS.fetch(entry.name) { flunk "#{entry.name} promises a control: say where in CONTROLS" }
        page = instance_exec(&page) if page.respond_to?(:call)
        action = path_for(entry)
        get page
        if CHOSEN.include?(entry.name)
          assert_select "input[type=radio][data-url=?]", action
        else
          assert_select "form[action=?][method=post]", action
          assert_select "form[action=?] [type=submit]", action
        end
      end
    end
  end

  # A command only an agent may call (Declaration `agent_only`: questions.ask, questions.applied) is called as one, with
  # a write token Brain issued; every other as the owner in his session.
  test "succeeds on the demo fixtures with its own example, by the JSON face" do
    get dev_session_path

    Brain::Commands::Catalog.entries.each do |entry|
      path = "#{path_for(entry)}.json"

      # The Memória screen is one live job at a time (spec/05 §7), and a queued job never runs in tests: the sweep
      # cancels, as the owner and through the model's own method, only the run the entry it just posted started
      # (by id, captured before), so the screen's own busy rule cannot fail the sweep's next write — and cannot hide
      # its loss either: the rule keeps its own tests in real use (MemoryScreenWritesTest, Memory::SetupJobsTest).
      started_before = Run.maximum(:id).to_i

      if entry.declaration.agent_only?
        token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }.token
        process entry.verb.downcase.to_sym, path, params: example_for(entry).to_json,
          headers: { "Content-Type" => "application/json", "Authorization" => "Bearer #{token}" }
      elsif entry.verb == "GET"
        get path, params: entry.example
      else
        body = entry.gate == "none" ? example_for(entry) : example_for(entry).merge(gate_answer(entry).deep_stringify_keys)
        process entry.verb.downcase.to_sym, path, params: body.to_json, headers: { "Content-Type" => "application/json" }
      end

      assert_response :success, "#{entry.name}: #{response.body}"
      assert_equal true, response.parsed_body["ok"], entry.name
      assert response.parsed_body["data"], entry.name

      acting_as(:owner) do
        drain_memory_runs(started_before)
      end
    end
  end

  # The rebuild's example is pinned to the demo corpus (the command's own example must succeed on the demo
  # fixtures, and the digest is the one argument a rebuild takes): the demo is fixed, and a corpus that ever
  # changes fails here, naming the re-pin.
  test "pins the rebuild's example digest to the demo corpus" do
    assert_equal Memory::Corpus.new.digest, Brain::Commands::Catalog.find("memory.rebuild").example["digest"],
      "memory.rebuild's example digest is not the demo corpus's: re-pin it from Memory::Corpus.new.digest on the fixtures"
  end

  private
    # What the owner answers a gated command's gate with (P3-04): the ticket of the dialog his page gets for the same
    # call, the typed "ok" and a reason. Every gated command takes them; test/integration/gates_test.rb tries each
    # refused without them.
    # The gate's two posts answer on the same payload: the ticket is minted from the body the act will carry, which
    # for a command whose example names this machine's things is the test's own sample (P3-12c).
    def gate_answer(entry)
      process entry.verb.downcase.to_sym, path_for(entry), params: example_for(entry), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
      assert_response :unprocessable_content, "#{entry.name}: the gate's dialog"
      ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
      # A batch's dialog carries one ticket per item (P3-08), each under its code.
      tickets = response.body.scan(/name="gate\[tickets\]\[([^\]]+)\]" value="([^"]+)"/).to_h

      { gate: { ticket:, tickets:, typed: Gate::TYPED_CONSENT }.compact_blank }.tap { it[:reason] = "conferido com o dono" if Gate::REASONED.include?(entry.gate) }
    end

    # Revisão with a duplicate pair open: a task like TASK-0908, opened once, makes it, and TASK-0908, the newer code,
    # is the one its Unir and Manter as duas act on.
    def duplicate_pair_page
      task = Task.find_by(title: "Imprimir o cardápio de Natal") || acting_as(:owner) { Task.open(title: "Imprimir o cardápio de Natal") }
      "/revisao?item=DUPE:#{task.code}:TASK-0908"
    end

    def app_routes
      Rails.application.routes.routes.select do |route|
        route.defaults[:controller] && "#{route.defaults[:controller].camelize}Controller".safe_constantize.then { it && it < ApplicationController }
      end
    end

    def endpoint(route)
      route.defaults.values_at(:controller, :action).join("#")
    end
end
