require "test_helper"

# Catalog parity (F-01, M-02, spec/03 §7): every command has a route, a summary, an HTML control (or the reason it has none) and a
# JSON success on the demo fixtures, and every write the owner's pages make is either a command or on a list that says why it is
# not, so a new write cannot slip in uncounted. The official extensions with commands are on, whichever they are, and the
# test-only one too, so their commands take every check the Core's do. What each command undoes is UndoRoundTripTest's, who may
# call it PresenceWordsTest's, and its key KeysEqualControlsTest's.
class CatalogParityTest < ActionDispatch::IntegrationTest
  include TestExtension, CommandControls, SweepMemoryRuns

  # The writes behind ApplicationController that are not commands yet: the owner's pages make them, with no JSON face.
  # Each Phase 3 task that declares one removes it here (the test below fails while it is on both), so the list only
  # shrinks.
  # P5-10b took the screen's new writes (`memory.sync`, `memory.rebuild`, `memory.repair`) and P5-10f the three
  # P5-10a left (`memory.mode_set`, `memory.provider_set` with the pasted key, `memory.slot_test` —
  # docs/plan/checklists/P5-10.md); P5-10h took Atualizar (`memory.update`): every write of the screen is a command.
  # The ones left are the row P3-16b of the plan, each with who may do it today.
  NOT_YET_COMMANDS = {
    "configurations/extensions/activations#create" => "an extension's switch, with its doors' consent: an owner act",
    "configurations/extensions/deactivations#create" => "an extension's switch: an owner act",
    "configurations/native_extensions#create" => "a native local extension's switch, on Modo desenvolvedor: an owner act",
    "configurations/native_extensions#destroy" => "a native local extension's switch, on Modo desenvolvedor: an owner act",
    "configurations/update_checks#create" => "Procurar atualização: it only looks", "configurations/update_installations#create" => "Atualizar agora: an owner act",
    "configurations/health_checks#create" => "Checar de novo: it only looks", "configurations/health_fixes#create" => "one check's fix: an owner act, with its undo",
    "configurations/safe_health_fixes#create" => "the fixes marked safe: an owner act", "configurations/support_bundles#create" => "a file the browser downloads, with no data in it"
  }.freeze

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
    opportunity_drive.make_missing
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
  # Showing an original in its folder opens a window on his screen, as a copy of the backup does (ADR-0002, P3-16's amendment), and
  # Desinstalar has no other face by its own rule (spec/08 §9).
  # Whether Brain opens at login, and the wizard's check of the computer, are his at the screen as well (P8-04f, ADR-0031): the
  # first changes the computer, and both speak of one that an agent elsewhere cannot see.
  # So is an extension's own network, with its key (P7-03b, ADR-0030 item 31): a skill of the package may be what asks the agent.
  # So are installing an extension and reading the catalog for it (P7-06): what a stranger wrote comes in by his own press on what he read.
  # So is removing one (P7-06e), with the export of its records: the skill that asks an agent for it may be another extension's.
  # So is naming the folder or the address one comes from (P7-06b): a skill of the package may be what asks the agent.
  # So is the folder a goal's exports go to (P6-04), and the one they go to when a goal has none (P6-08): an agent names no folder of his computer.
  # So is the temporary copy of his Brain 2 that an import kept (P9-01d): an agent neither reads where it is nor takes it away.
  # So is the demo, a program on his computer that he alone opens, enters and closes (P-17, P8-04l).
  OWNER_IN_PERSON = %w[
    configurations/access_tokens#create configurations/access_tokens#destroy configurations/agent_authorizations#create
    configurations/agent_connections#create configurations/agent_connections#destroy configurations/agent_probes#create
    configurations/agent_config_folders#update configurations/agent_scopes#update configurations/connection_probes#create
    configurations/backup#update configurations/backup_reveals#create configurations/restores#create configurations/restores#destroy configurations/imports#create configurations/import_keys#create configurations/import_copies#destroy
    configurations/extension_store_readings#create configurations/extensions/installations#create
    configurations/extension_offers#create configurations/extension_offers/installations#create
    configurations/extension_drafts/previews#create configurations/extension_drafts/previews#destroy configurations/extension_drafts/removals#create configurations/extensions/removals#create
    configurations/extensions/networks#create configurations/extensions/networks#destroy configurations/extensions/credentials#update configurations/extensions/credentials#destroy
    documents/rereadings#create documents/reveals#create configurations/uninstalls#create setup/introductions#create setup/answers#create setup/skips#create setup/agents#create setup/extension_choices#create setup/source_choices#create setup/trees#create setup/plan_drafts#create setup/plan_drafts#update setup/plan_drafts#destroy
    setup/plan_draft_acceptances#create setup/login_starts#update setup/machine_checks#create
    setup/demos#create setup/demos#destroy setup/demo_entries#create
    setup/memories#create setup/memory_installs#create goals/export_folders#update configurations/export_folders#update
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

  setup do
    CommandProbeStore.reset!
    turn_on_test_extension
    # An extension's commands are served while it is on, so they take every check below too.
    serve_every_command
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

    assert_empty writes - commands - NOT_YET_COMMANDS.keys - OWNER_IN_PERSON, "a write that is neither a command nor listed in NOT_YET_COMMANDS"
    assert_empty OWNER_IN_PERSON - writes, "listed in OWNER_IN_PERSON but not a route any more"
    assert_empty OWNER_IN_PERSON & commands, "a write the owner makes in person only became a command"
    assert_empty NOT_YET_COMMANDS.keys - writes, "listed in NOT_YET_COMMANDS but not a route any more"
    assert_empty NOT_YET_COMMANDS.keys & commands, "a command still listed in NOT_YET_COMMANDS: take it off"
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
        path_for(entry)
        get READ_ELSEWHERE.fetch(entry.name) { path_for(entry) }
        assert_response :success, "#{entry.name} promises an HTML face"
        assert_select "a[download][data-command=?]", entry.name.tr(".", "-") if READ_ELSEWHERE.key?(entry.name)
      else
        page = page_with_control(entry)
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
      drain_sends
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
    def app_routes
      Rails.application.routes.routes.select do |route|
        route.defaults[:controller] && "#{route.defaults[:controller].camelize}Controller".safe_constantize.then { it && it < ApplicationController }
      end
    end

    def endpoint(route)
      route.defaults.values_at(:controller, :action).join("#")
    end
end
