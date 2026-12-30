require "test_helper"
require_relative "../support/leaving"
require_relative "../support/package_fixtures"

# With every extension off, zero requests leave (R4, J-07, spec/11 §6, P7-03): over every page he can open, every command of
# the catalog, every job and the whole schedule. And with one on, an extension's own purpose is closed in every state it can
# be in but one, with his yes to its hosts in force (P7-03b).
class ExtensionsOffTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, CatalogSamples, PackageFixtures, DiskFixtures, Leaving

  # The one purpose that is no door and no extension's: Brain's own daily look for a newer release (B-08). It is the only
  # thing that leaves, by its own job and by the step of Auto-sync's round that does the same.
  LOOKS = %w[ Update::CheckJob Run::ExecutionJob ].freeze
  UPDATE = [ [ "request", "api.github.com" ], [ "update.check", "api.github.com" ] ].freeze

  # What each job is given. One that is not here fails the test, until somebody says what it takes, or why it is not run.
  JOBS = {
    "Extension::NativesJob" => [], "Extension::NativeUnloadJob" => [], "Extension::CatalogJob" => [], "Memory::UsageFoldJob" => [], "Memory::UsageCatchUpJob" => [], "Memory::SyncJob" => [ "sem-pedido" ],
    "Update::CheckJob" => [], "Search::RebuildJob" => [], "Search::RepairJob" => [], "Search::NamesJob" => [ "marina-demo" ],
    "Harness::DriftCheckJob" => [], "AutoSync::TickJob" => [], "Export::FinishJob" => [], "Backup::TickJob" => [], "Services::WatchJob" => [], "Phone::WatchJob" => [],
    "Conversation::PurgeJob" => -> { [ conversations(:forno) ] }, "Run::ExecutionJob" => -> { [ AutoSync.start_now ] }
  }.freeze
  # Those not run here, each with why.
  NOT_RUN = {
    "Update::ApplyJob" => "his own act, which downloads the release he saw: Outbound::UpdatePolicyTest holds its hosts",
    "Backup::RestoreJob" => "puts another Brain's database in place of the test's; it reads one folder of this machine",
    "Backup::SettleRestoreJob" => "the second half of the same",
    "Conversation::TruncateLogJob" => "cuts SQLite's log, which it cannot inside the test's transaction"
  }.freeze

  # The kinds of live job, each started by the command that starts it, or with what it is given; one that is not here is started
  # with nothing. A new kind is run, and one that only breaks is refused, until somebody says what it takes or why it is not run.
  STARTED_BY = { "backup" => "doors.backup", "inbox_dump" => "inbox.agent_run", "memory_repair" => "memory.repair", "question_resume" => "questions.resume" }.freeze
  # Memory's own job, which no command starts with its extension off: one that waited in the queue as the extension went off.
  SET_BEFORE = { "memory_apply" => -> { MemorySetup.current.configure(mode: "embed") } }.freeze
  KINDS_NOT_RUN = {
    "memory_install" => "his own press on Memória, which downloads the programs it names, from the hosts Memory::Runtime::InstallerTest holds",
    "calendar_send" => "a door's, on his yes to the exact item, sent by his agent: ExtensionDoorTest; ZeroEgressTest has every door off",
    "export_send" => "the same",
    "folder_send" => "a door's, on his yes to the exact item, sent by his agent: OpportunityFoldersTest; ZeroEgressTest has every door off",
    "page_send" => "the same: OpportunityOnePagersTest",
    "copy_send" => "the same: OpportunityCopiesTest",
    "harness_connect" => "his own press on Agentes, which writes the agent's own files and starts it",
    "harness_test" => "the same press, on an agent connected before",
    "setup_draft" => "his own press in the setup, which hands his text to the agent he connected"
  }.freeze
  # The addresses of what is off, which answer that it is.
  OFF_PAGES = %w[ /foco /foco/FOCUS-0901 /portfolio /portfolio/OPP-0092 /portfolio/pastas /portfolio/pastas/OPP-0091 /portfolio/processos /portfolio/processos/PROC-0091 /relatorios ].freeze

  setup do
    MemorySetup.create!(mode: "none")
    get dev_session_path
    everything_off
  end

  test "opens every page with nothing leaving" do
    assert_empty Extension.on
    pages = RoutePages.all
    assert_operator pages.size, :>, 60

    left = leaving do
      pages.each do |path|
        get path
        assert_equal (OFF_PAGES.include?(path) ? 404 : 200), response.status, path
      end
    end

    assert_empty left
  end

  test "runs every command of the catalog with nothing leaving" do
    answered = 0
    entries = Brain::Commands::Catalog.entries

    entries.each do |entry|
      path = "#{path_for(entry)}.json"
      body = example_for(entry)
      started_before = Run.maximum(:id).to_i
      everything_off

      left = leaving do
        body = body.merge(gate_answer(entry, always: false).deep_stringify_keys) unless entry.gate == "none" || entry.verb == "GET"
        call(entry, path, body)
      end
      # Procurar atualização is that one look, asked for now (P3-16e).
      entry.name == "settings.update_check" ? assert_equal(UPDATE, left.uniq, entry.name) : assert_empty(left, entry.name)
      answered += 1 if response.successful?
      drain_memory_runs(started_before)
    end

    # What needs an extension or the memory answers that it is off; most of the catalog is the Core's, and works.
    assert_operator answered, :>, entries.size * 2 / 3
  end

  test "runs every job, and with them the whole schedule, with nothing leaving but Brain's own look for a release" do
    jobs = Rails.root.glob("app/jobs/**/*_job.rb").map { it.relative_path_from(Rails.root.join("app/jobs")).to_s.delete_suffix(".rb").camelize } - %w[ ApplicationJob ]
    assert_equal jobs.sort, (JOBS.keys + NOT_RUN.keys).sort, "say what a new job is given, or why it is not run"
    schedule = YAML.load_file(Rails.root.join("config/recurring.yml")).fetch("production").values.filter_map { it["class"] }
    assert_empty schedule - JOBS.keys

    Memory::Runtime.machine = machine = FakeRuntimeMachine.new
    JOBS.each do |name, given|
      arguments = given.is_a?(Proc) ? acting_as(:owner) { instance_exec(&given) } : given
      left = leaving { name.constantize.perform_now(*Array(arguments)) }

      LOOKS.include?(name) ? assert_equal(UPDATE, left.uniq, name) : assert_empty(left, name)
    end
    assert_empty machine.calls
  end

  test "runs every kind of live job with nothing leaving but the same look, by the round" do
    kinds = Run.kinds.keys.reject { it.start_with?("test_") }
    assert_empty (STARTED_BY.keys + KINDS_NOT_RUN.keys) - kinds

    (kinds - KINDS_NOT_RUN.keys).each do |kind|
      Memory::Runtime.machine = machine = FakeRuntimeMachine.new
      everything_off
      run = nil
      left = leaving do
        run = STARTED_BY.key?(kind) ? started_by(STARTED_BY[kind]) : acting_as(:owner) { SET_BEFORE[kind]&.call; Run.start(kind) }
        assert_equal kind, run.kind
        Run::ExecutionJob.perform_now(run)
      end

      kind == AutoSync::KIND ? assert_equal(UPDATE, left.uniq, kind) : assert_empty(left, kind)
      assert_empty machine.calls, kind
      assert_not_includes Run::STATUSES.values_at(:queued, :running), run.reload.status, kind
      assert_not_includes run.steps.map(&:message), I18n.t("runs.failures.unexpected"), "#{kind} only broke: say what it is given"
    end
  end

  test "catches a program however it is started, and the one a shell is told to run" do
    quiet = { out: File::NULL, close_others: true }
    git = %w[ git --version ]
    { "system" => -> { system(*git, **quiet) }, "Kernel.system" => -> { Kernel.system(git.join(" "), **quiet) }, "backticks" => -> { `git --version` },
      "IO.popen" => -> { IO.popen(git, close_others: true, &:read) }, "IO.popen, a line" => -> { IO.popen([ { "A" => "1" }, *git ], close_others: true, &:read) },
      "Open3" => -> { Open3.capture2(*git) }, "spawn" => -> { Process.wait(spawn(*git, **quiet)) }, "Process.spawn" => -> { Process.wait(Process.spawn({ "A" => "1" }, %w[ git git ], "--version", **quiet)) },
      "a shell" => -> { Process.wait(Process.spawn("/bin/sh", "-c", git.join(" "), **quiet)) }, "env" => -> { Process.wait(Process.spawn("/usr/bin/env", "A=1", *git, **quiet)) }
    }.each { |way, start| assert_equal [ [ "program", "git" ] ], leaving(&start), way }
    assert_empty leaving { IO.popen(%w[ ps -o pid= -p 1 ], close_others: true, &:read) }
  end

  test "catches a request planted in a page, in a command and in a job, one the policy refuses and one whose error is swallowed" do
    direct = ->(*) { Net::HTTP.get_response(URI("https://plantada.example/pao")) rescue nil }
    refused = ->(*) { Outbound.request("extension.plantada", "https://plantada.example/pao", payload_class: "none") rescue nil }

    { direct => [ "request", "plantada.example" ], refused => [ "extension.plantada", "plantada.example" ] }.each do |call, trace|
      just_before(Preference, :current, &call)
      assert_equal [ trace ], leaving { get "/tarefas" }.uniq, "a page"
      just_before(Task, :open, &call)
      assert_equal [ trace ], leaving { post "/tarefas.json", params: { title: "Assar o pão" }.to_json, headers: { "Content-Type" => "application/json" } }.uniq, "a command"
      just_before(Search, :rebuild, &call)
      assert_equal [ trace ], leaving { Search::RebuildJob.perform_now }.uniq, "a job"
    end
  end

  test "keeps an extension's own purpose closed in every state it can be in, and its pages send nothing" do
    write_screens
    HostNames.leads = { "api.forno-demo.com" => HostNames::PUBLIC }
    urls = [ "https://api.forno-demo.com/pedidos", "https://plantada.example/", "https://#{[ 192, 168, 0, 20 ].join(".")}/" ]
    closed = -> do
      urls.each { |url| assert_raises(Outbound::Refused, url) { Outbound.request("extension.pedidos_demo", url, payload_class: "owner_text") } }
      assert_equal :outbound_undeclared, assert_raises(Brain::Extensions::Refused) { Brain::Extensions.request("pedidos_demo", "extension.pedidos_demo", urls.first, payload_class: "none") }.reason
    end

    with_packages do
      closed.call
      turn_on_package
      closed.call
      assert_empty(leaving { get "/pedidos_demo"; assert_response :success })
      acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").turn_off }
      closed.call
    end
    write_screens(manifest: { "egress" => [ "api.forno-demo.com" ] })
    with_packages do |registry|
      assert_empty registry.broken
      ask = ->(url) { Outbound.request("extension.pedidos_demo", url, payload_class: "none") rescue nil }
      goes = ->(when_) { leaving { urls.each(&ask) }.count { it.first == "request" }.tap { |count| assert_equal (when_ == "given" ? 1 : 0), count, when_ } }
      extension = Extension.find_by!(name: "pedidos_demo")

      goes.call "off, and no yes"
      in_person { extension.allow_network }
      goes.call "off, with his yes"
      turn_on_package
      goes.call "given"
      assert_equal [ [ "request", "api.forno-demo.com" ], [ "extension.pedidos_demo", "api.forno-demo.com" ] ], leaving { ask.call(urls.first) }
      acting_as(:owner) { extension.close_network }
      goes.call "taken back"
    end
  end

  private
    def everything_off
      Extension.update_all(enabled: false)
      MemorySetup.current.update!(mode: "none")
      DoorSetting.update_all(enabled: false)
    end

    # The run a command of the catalog starts, by its own example.
    def started_by(name)
      entry, before = Brain::Commands::Catalog.entries.find { it.name == name }, Run.maximum(:id).to_i
      path, body = "#{path_for(entry)}.json", example_for(entry)
      body = body.merge(gate_answer(entry, always: false).deep_stringify_keys) unless entry.gate == "none"
      call(entry, path, body)
      Run.where("id > ?", before).sole
    end

    def call(entry, path, body)
      headers = { "Content-Type" => "application/json" }
      headers["Authorization"] = "Bearer #{acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }.token}" if entry.declaration.agent_only?

      entry.verb == "GET" ? get(path, params: entry.example) : process(entry.verb.downcase.to_sym, path, params: body.to_json, headers:)
    end
end
