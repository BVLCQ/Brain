require "test_helper"
require_relative "../../support/brain2_folder"
require_relative "../../support/empty_brain"

# The import of a Brain 2 from Brain's page (P9-01b, spec/09 §3): who starts it, beside what, into what, and what is left of one
# that stopped in the middle.
class Brain2::ImportTest < ActiveSupport::TestCase
  include Brain2Folder, EmptyBrain, DiskFixtures, ActiveJob::TestHelper

  setup do
    empty_the_brain
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    @folders = Pathname(Dir.mktmpdir("brain2-folder-"))
    @folder = write_bakery(@folders.join("padaria"))
  end

  teardown { FileUtils.rm_rf(@folders) }

  test "imports in one job, turns on what holds his records, and keeps the report with it" do
    run = import

    assert_equal [ "concluido", %w[ feito feito feito ] ], [ run.status, run.steps.map(&:state) ]
    assert_equal [ 2, 2, 1, 3 ], [ Task.count, Person.count, Goal.count, Original.count ]
    assert Brain::Extensions.on?("processes")
    report = Brain2::Import.report
    assert_equal [ "left", 3 ], [ report.verdict, report.warnings ], "a link, a field of a source and a message"
    assert_predicate report, :files_add_up?
    assert_equal [ 9, 9, 7, 3, 1 ], [ report.events_read, report.events_here, *report.files.values_at("found", "copied"), report.files["repeated"]["count"] ]
    assert_equal({ "hidden" => 1, "secrets" => 1, "symlink" => 1 }, report.files["left_out"].transform_values { it["count"] })
    assert_equal 1, report.file_warnings, "a hidden file is none of his, and the keys are told on the page"
    assert_empty Brain2::Import::Journal.all
  end

  test "says until when something may have gone out that this Brain does not know, of what was there by then" do
    assert_nil Brain2::Import.came_since(nil)
    import

    said = Brain2::Import.report.at.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M")
    assert_equal [ said, said ], [ nil, Goal.first.created_at ].map { Brain2::Import.came_since(it) }
    assert_nil Brain2::Import.came_since(1.minute.from_now)
  end

  test "says what does not match, and what was adjusted" do
    @folder.join("vault/PROCESSED/_ledger/events.jsonl").open("a") do |ledger|
      ledger.puts event(10, "artifact.added", id: "PROCESSED/2026/11/sumiu.md", data: { "title" => "Sumiu", "kind" => "reuniao", "raw" => "RAW/2026/11/meetings/sumiu.md" }).to_json
      ledger.puts event(11, "action.opened", id: "TASK-0003", data: { "title" => "Sem dono", "owner" => "ninguem-demo" }).to_json
    end
    import

    report = Brain2::Import.report
    assert_not_predicate report, :match?
    assert_equal [ [ 2, 1 ], [ "RAW/2026/11/meetings/sumiu.md" ], [ "TASK-0003" ] ],
      [ report.records["artifacts"], report.files["missing"]["names"], report.adjusted["owner_unknown"]["names"] ]
    assert_equal [ "differs", 2, 3 ], [ report.verdict, report.file_warnings, report.record_warnings ], report.adjusted.inspect
  end

  test "says it matches only when all that was compared does, each on its own" do
    import
    whole = Run.find_by!(kind: Brain2::Import::KIND).arguments["report"]
    report = ->(**changed) { Brain2::Import::Report.new(whole.merge(changed.transform_keys(&:to_s)), at: Time.current) }

    assert_equal "left", report[].verdict
    nothing_left = { files: whole["files"].merge("left_out" => whole["files"]["left_out"].slice("hidden", "secrets"), "found" => 6), adjusted: whole["adjusted"].except("source_fields_left", "history_message") }
    assert_equal "uncompared", report[**nothing_left].verdict, "with no numbers of Brain 2's for the goals"
    nothing_left[:brain2] = { "goals" => whole["goals"] }
    assert_equal "match", report[**nothing_left].verdict
    { "a text the agent wrote" => "processed", "a note" => "notes", "something hidden among his documents" => "hidden_his", "a file it may not read" => "unreadable", "one of the profile's" => "profile", "one nobody knows" => "other" }.each do |what, reason|
      left_out = { "left_out" => nothing_left[:files]["left_out"].merge(reason => { "count" => 1, "names" => [ "x" ], "rest" => {} }), "found" => 7 }
      assert_equal [ "left", 1 ], report[**nothing_left, files: nothing_left[:files].merge(left_out)].then { [ it.verdict, it.warnings ] }, what
    end
    ran = { "history_run" => { "count" => 9, "names" => [ "evento 1" ], "rest" => {} } }
    assert_equal "match", report[**nothing_left, adjusted: ran].verdict, "what Brain 2 did by itself is named, and not counted"
    { "an event" => { events: { "action.opened" => [ 2, 1 ] } }, "a record" => { records: { "processes" => [ 1, 0 ] } }, "an open item" => { open: { "mine" => [ 2, 1 ] } },
      "a repeated code" => { conflicts: { "count" => 1, "names" => [ "TASK-0001" ], "rest" => {} } }, "a file nobody told apart" => { files: whole["files"].merge("found" => 9) } }.each do |what, changed|
      assert_equal "differs", report[**changed].verdict, what
    end
  end

  test "names the folder of the files past the ones it lists" do
    names = (1..Brain2::Import::Report::LISTED).map { "PROCESSED/2026/#{it}.md" } + %w[ reports/share/a/b.html reports/share/c.html solto.md ]

    listed = Brain2::Import::Report.listed(names)
    assert_equal [ names.size, Brain2::Import::Report::LISTED, { "reports/share" => 2, "solto.md" => 1 } ], [ listed["count"], listed["names"].size, listed["rest"] ]
  end

  # A reason with no words would reach him as a key, or stop the page.
  test "has words for every reason a thing stays out or changes" do
    settings = Brain2Import::Settings::TABLES.values.uniq + %w[ auto_sync_off ]
    source = Rails.root.glob("{app/models/brain2,extensions/brain2_import/app/models/brain2_import}/**/*.rb").map(&:read).join
    rules = source.scan(/(?:"rule" => |adjust\([^\n]*?, |leave\([^\n]*?, |rule: )"([a-z_]+)"/).flatten.uniq | Brain2Import::Ledger::HISTORY.values | settings
    reasons = Brain2Import::Folder::PLACES.values + %w[ symlink name hidden hidden_his not_a_file unreadable too_large other derived ]

    assert_equal I18n.t("imports.adjusted").keys.map(&:to_s).sort, rules.sort
    assert_empty settings.reject { I18n.exists?("imports.found.set_aside.#{it}") }
    assert_empty reasons.uniq.reject { I18n.exists?("imports.found.left_out.#{it}") && I18n.exists?("brain2_import.report.skip_reasons.#{it}") }
    assert_empty Brain2::Tally.kinds.reject { I18n.exists?("imports.records.#{it}") || Brain::Extensions.registry.manifest(it) }
  end

  test "says each kind of event that is no record in the gate too, and counts those that are his" do
    kinds = Brain2Import::Ledger::HISTORY.values

    assert_equal Brain2Import::Ledger::TYPES.select { |_, to| to == "history" }.keys.map { it.split(".").first }.uniq.sort, Brain2Import::Ledger::HISTORY.keys.sort
    assert_empty kinds.reject { I18n.exists?("imports.found.set_aside.#{it}.one") && I18n.exists?("imports.found.set_aside.#{it}.other") }
    assert_empty %w[ marks_uncollected marks_unsure event_fields ].reject { I18n.exists?("imports.found.set_aside.#{it}") }
    assert_empty Brain2::Import::Report::QUIET_RULES - kinds
    assert_empty %w[ history_message history_share history_focus history_feedback history_doc ] & Brain2::Import::Report::QUIET_RULES
  end

  test "names a record that does not fit by its code or its path, never by its title" do
    { "“TASK-0003”" => event(10, "action.opened", id: "TASK-0003", data: { "title" => "segredo-demo", "owner" => "voce", "list" => "talvez" }),
      "PROCESSED/2026/11/forno.md" => event(10, "artifact.added", id: "PROCESSED/2026/11/forno.md",
        data: { "title" => "segredo-demo", "kind" => "zebra", "raw" => "RAW/2026/11/meetings/orcamento-do-forno.md" }) }.each do |name, line|
      ledger = @folder.join("vault/PROCESSED/_ledger/events.jsonl")
      before = ledger.read
      ledger.write(before + line.to_json + "\n")
      run = import

      assert_stopped run, name
      assert_no_match "segredo-demo", run.steps.map(&:message).join
      ledger.write(before)
    end
  end

  # What was typed there may be a person's name, and an agent reads a run's messages.
  test "names the record and the field that hold what this Brain does not know, never what is written in them" do
    process = { "title" => "Fornada", "area" => "producao" }
    ledger = @folder.join("vault/PROCESSED/_ledger/events.jsonl")
    before = ledger.read
    { [ "PROC-0009", "Executores" ] => [ "process.added", process.merge("executors" => [ "Segredo Demo" ]) ], [ "PROC-0009", "Dono" ] => [ "process.added", process.merge("owner" => "Segredo Demo") ],
      [ "PROC-0009", "Área" ] => [ "process.added", process.merge("area" => "Segredo Demo") ], [ "OPP-0009", "Pessoas" ] => [ "opportunity.added", process.merge("people" => [ "Segredo Demo" ]) ],
      [ "OPP-0009", "Área" ] => [ "opportunity.added", process.merge("area" => "Segredo Demo") ], [ "OPP-0009", "tipo" ] => [ "opportunity.added", process.merge("kind" => "Segredo Demo") ],
      [ "TASK-0009", "lista" ] => [ "action.opened", { "title" => "Assar", "owner" => "voce", "list" => "Segredo Demo" } ],
      [ "TASK-0009", "prioridade" ] => [ "action.opened", { "title" => "Assar", "owner" => "voce", "priority" => "Segredo Demo" } ],
      [ "PROP-0009", "tipo" ] => [ "proposal.opened", { "summary" => "Assar", "kind" => "Segredo Demo" } ],
      [ "PROCESSED/2026/11/forno.md", "tipo" ] => [ "artifact.added", { "title" => "Forno", "kind" => "Segredo Demo", "raw" => "RAW/2026/11/meetings/orcamento-do-forno.md" } ] }.each do |(code, field), (type, data)|
      ledger.write([ before, event(10, "area.added", id: "producao", data: { "name" => "Produção" }).to_json, "\n", event(11, type, id: code, data:).to_json, "\n" ].join)
      run = import

      assert_stopped run, "“#{code}”"
      message = run.steps.map(&:message).join
      assert_includes message, "“#{field}”", code
      assert_no_match(/segredo/i, message)
    end
  end

  test "names a task whose status this Brain does not know, and two open questions that ask the same" do
    ledger = @folder.join("vault/PROCESSED/_ledger/events.jsonl")
    before = ledger.read
    asked = ->(seq, id) { event(seq, "question.asked", id:, by: "agent", data: { "text" => "Segredo demo?" }) }
    { [ event(10, "action.opened", id: "TASK-0009", data: { "title" => "Assar", "owner" => "voce" }), event(11, "action.updated", id: "TASK-0009", data: { "status" => "Segredo demo" }) ] => [ "“TASK-0009”", "“estado”" ],
      [ asked[10, "ASK-0001"], asked[11, "ASK-0002"] ] => [ "“ASK-0002”", "“ASK-0001”" ] }.each do |lines, names|
      ledger.write(before + lines.map(&:to_json).join("\n") + "\n")
      run = import

      names.each { assert_stopped run, it }
      assert_no_match(/segredo/i, run.steps.map(&:message).join)
    end

    ledger.write(before + [ asked[10, "ASK-0001"], asked[11, "ASK-0002"], event(12, "question.dropped", id: "ASK-0002", data: { "reason" => "passou" }) ].map(&:to_json).join("\n") + "\n")
    assert_predicate import, :succeeded?
  end

  test "is started by the owner in person alone" do
    looked = look

    %i[ agent relay unattended ].each do |presence|
      assert_raises(Brain::Error::ForbiddenPresence, Brain::Error::GateRequired, presence.to_s) { acting_as(presence) { Brain2::Import.start(**looked) } }
    end
    assert_empty Run.where(kind: Brain2::Import::KIND)
    assert_empty Brain::Commands::Catalog.entries.select { it.name.include?("brain2") }
  end

  test "goes beside no other import, copy, restore, update, send or round, and none of them beside it" do
    looked = look
    others = { running: Brain2::Import::KIND, copying: Backup::KIND, sending: Export::Drive::RUN, syncing: AutoSync::KIND }
    [ *others, [ :sending, Doors::Calendar::Sending::RUN ], [ :sending, Doors::Folder::Sending::RUN ] ].each do |reason, kind|
      waiting = acting_as(:owner) { Run.create!(kind:, arguments: {}, presence: "owner", actor_kind: "user") }
      assert_refused(reason) { Brain2::Import.start(**looked) }
      waiting.update!(status: "cancelado")
    end
    { restoring: [ Backup::Restore, :under_way?, true ], updating: [ Update, :job, Struct.new(:running?, :unsettled?).new(false, true) ] }.each do |reason, (object, method, answer)|
      answering(object, method, answer) { assert_refused(reason) { Brain2::Import.start(**looked) } }
    end

    start
    assert_equal I18n.t("backups.refusals.importing"), Backup.busy
    assert_equal I18n.t("exports.refusals.drive_importing"), Export::Drive.busy
    assert_equal I18n.t("doors.calendar.sending.importing"), Doors::Calendar::Sending.busy
    assert_equal I18n.t("doors.folder.sending.importing"), Doors::Folder::Sending.busy
    assert_equal I18n.t("auto_sync.refusals.importing"), Run.kinds.fetch(AutoSync::KIND).busy({})
    before = Run.count
    Backup::Schedule.tick(schedule: Struct.new(:settings) { def due?(_) = true }.new(Backup::Settings.current))
    assert_equal before, Run.count, "the weekly copy waits for the next look"
  end

  test "enters no Brain that has a record, whatever it is" do
    looked = look
    records = { "a person" => -> { Person.create!(slug: "marina-demo", name: "Marina (demo)") }, "an area" => -> { Area.create!(slug: "producao", name: "Produção") },
      "a shift" => -> { Shift.create!(weekday: 1, start_time: "08:00", end_time: "12:00") }, "a profile" => -> { Profile.create!(name: "Você (demo)") },
      "an extension's record" => -> { Processes::Process.create!(code: "PROC-0001", title: "Fornada", area_slug: "producao", status: "ativo", executor_slugs: [], tools: [], pains: [], notes: []) } }

    records.each do |what, make|
      Run.transaction(requires_new: true) do
        make.call
        assert_raises(Brain::Error::Validation, what) { acting_as(:owner) { Brain2::Import.start(**looked) } }
        raise ActiveRecord::Rollback
      end
    end

    run = start
    Area.create!(slug: "producao", name: "Produção")
    perform run
    assert_stopped run, "Este Brain já tem dados"
    assert_equal [ 1, 0 ], [ Area.count, Task.count ]
  end

  test "a crash in the middle leaves no record and a run to take up, which imports it whole" do
    run = start
    just_before(Brain::Extensions::CoreImport, :finish) { raise RunKinds::Crash }
    assert_raises(RunKinds::Crash) { perform run }

    assert_predicate run.reload, :interrupted?
    assert_nothing_here
    assert_equal 3, stored_files.size, "their files are still on the disk, and named"
    assert_equal 1, Brain2::Import::Journal.all.size

    acting_as(:owner) { assert run.resume }
    perform run
    assert_equal "concluido", run.reload.status
    assert_equal [ 3, 3 ], [ Original.count, stored_files.size ]
    assert_empty Brain2::Import::Journal.all
  end

  test "a crash after it committed is found done, and nothing comes twice" do
    run = start
    just_after(Brain::Extensions::CoreImport, :keep_files) { raise RunKinds::Crash }
    assert_raises(RunKinds::Crash) { perform run }
    assert_equal 2, Task.count

    Brain2::Import.sweep
    acting_as(:owner) { run.reload.resume }
    perform run
    assert_equal [ "concluido", 2, 3, 3 ], [ run.reload.status, Task.count, Original.count, stored_files.size ]
  end

  test "a worker that starts takes away the files a crash left, and no other" do
    stray = Pathname(ActiveStorage::Blob.service.path_for("2026/11/document/dele.md")).tap { it.dirname.mkpath }
    stray.write("do dono")
    run = start
    just_before(Brain::Extensions::CoreImport, :finish) { raise RunKinds::Crash }
    assert_raises(RunKinds::Crash) { perform run }

    Brain2::Import.sweep
    assert_equal [ stray.to_s ], stored_files
  end

  test "a full disk, a changed folder and a record that does not fit each stop it in words, with nothing kept" do
    { "O disco encheu" => -> { just_before(Brain::Extensions::CoreImport, :finish) { raise Errno::ENOSPC } },
      "mudou desde que você a conferiu" => -> { just_before(Brain::Extensions::CoreImport, :finish) { @folder.join("vault/RAW/nova.md").write("x") } },
      "erro que o Brain não esperava" => -> { just_before(Brain::Extensions::CoreImport, :finish) { raise "segredo-demo" } } }.each do |words, trouble|
      run = start
      trouble.call
      perform run
      assert_stopped run, words
      assert_not_includes run.steps.find(&:failed?).message, "segredo-demo"
      assert_nothing_here
      assert_empty stored_files
      assert_empty Brain2::Import::Journal.all
      @folder.join("vault/RAW/nova.md").delete if @folder.join("vault/RAW/nova.md").exist?
    end
  end

  test "names a disk with no room before it starts" do
    @health_machine.free_bytes = 10.megabytes

    assert_match(/Falta espaço no disco.*50.*10/, assert_raises(Brain::Error::Validation) { look }.message)
  end

  test "says what is wrong with an address, and reads none it was not given" do
    { "" => :folder_blank, "padaria" => :folder_relative, "/tmp/\u202Efoo" => :folder_invalid }.each do |typed, reason|
      assert_equal I18n.t(reason, scope: "imports.refusals"), assert_raises(Brain::Error::Validation) { Brain2::Import.look(typed) }.message
    end
  end

  test "is gone with its extension, and what it brought stays" do
    import
    acting_as(:owner) { extension("brain2_import").turn_off }

    assert_nil Brain2::Import.importer
    assert_equal 2, Task.count
  end

  private
    def look = acting_as(:owner) { Brain2::Import.look(@folder.to_s).symbolize_keys }
    def start = look.then { |looked| acting_as(:owner) { Brain2::Import.start(**looked) } }
    def perform(run) = Run.find(run.id).execute_now
    def import = start.tap { perform it }.reload
    def extension(name) = Extension.find_by!(name:)

    def assert_refused(reason, &)
      error = assert_raises(Brain::Error::Validation, reason.to_s) { acting_as(:owner, &) }
      assert_equal I18n.t(reason, scope: "imports.refusals"), error.message
    end

    def assert_stopped(run, words)
      assert_equal "falhou", run.reload.status
      message = run.steps.find(&:failed?).message
      assert_includes message, words
      assert_includes message, "Nada entrou neste Brain, e o Brain 2 não foi alterado."
    end

    def assert_nothing_here
      assert_equal [ 0 ] * 5, [ Person, Task, Original, ActiveStorage::Blob, Event.where("action LIKE 'v2%'") ].map(&:count)
      assert_nil Brain2::Import.report
    end

    # The originals filed by year and month, as an import files them; a fixture's file is under a random key.
    def stored_files = Dir.glob(File.join(ActiveStorage::Blob.service.root, "[0-9][0-9][0-9][0-9]/**/*")).select { File.file?(it) }

    def answering(object, method, answer)
      real = object.method(method)
      object.define_singleton_method(method) { |*| answer }
      yield
    ensure
      object.define_singleton_method(method, real)
    end
end
