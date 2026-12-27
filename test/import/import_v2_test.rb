require "test_helper"
require_relative "import_test_helper"
require "turbo/broadcastable/test_helper"

# Import::V2 (P1-20, spec/09, C-07, N-02): a Brain 2 instance, written by hand from the bakery's ledger lines, imported
# into a fresh database through the Core's import and the extensions' import entries, all in one transaction.
class Brain2Import::ImportV2Test < ActiveSupport::TestCase
  include ImportTestHelper
  include Turbo::Broadcastable::TestHelper

  # The import dates in the machine's zone (B-14), which Current reads from ENV["TZ"]: pinned, it dates the same way
  # wherever the suite runs (issue #226).
  include MachineZone

  test "imports the people, the plan, tasks and the portfolio, and keeps every event as v2_ history" do
    folder = instance([
      owner_added(1),
      event(2, "person.added", id: "marina-demo", data: { "name" => "Marina-demo", "role" => "sócia" }),
      event(3, "action.opened", id: "TASK-0001", data: { "title" => "Montar cardápio", "owner" => "voce", "deliverable" => "PROJ-1.1" }),
      event(4, "area.added", id: "producao", data: { "name" => "Produção" }),
      event(5, "process.added", id: "PROC-0001", data: { "title" => "Fornada da manhã", "area" => "producao", "owner" => "marina-demo",
        "recurrence" => "diaria", "duration_min" => 180 }),
      event(6, "opportunity.added", id: "OPP-0001", data: { "title" => "Registrar o rendimento", "area" => "producao", "process" => "PROC-0001" }),
      event(7, "opportunity.scored", id: "OPP-0001", by: "agent", data: { "impact" => 4, "confidence" => 3, "ease" => 4, "ice_suggested" => true,
        "reason" => "planilha simples" }),
      event(8, "doc.linked", id: "PROC-0001", data: { "target" => "PROC-0001", "kind" => "playbook", "ref" => "https://example.com/playbook" })
    ])

    streams = capture_turbo_stream_broadcasts(Event::Broadcastable::STREAM) { @result = import(folder).result }
    result = @result

    assert_equal [ "refresh" ], streams.map { it["action"] }, "the import's events keep quiet, and the open pages refresh once"
    assert_equal [ "voce", "marina-demo" ], Person.order(:id).pluck(:slug)
    assert Person.find_by!(slug: "voce").owner?
    assert_equal [ "PROJ-1", "PROJ-1.1" ], [ Task.sole.project.code, Task.sole.deliverable.code ]
    assert_equal [ "PROC-0001", 63.0 ], [ Processes::Process.sole.code, Processes::Process.sole.hours_per_month ]
    assert_equal [ true, "planilha simples" ], Opportunities::Opportunity.sole.attributes.values_at("ice_suggested", "ice_reason")
    assert_equal %w[ opportunities processes ], Extension.on.order(:name).pluck(:name)
    assert_equal "PROC-0001", DocLink.sole.target_code

    assert_equal 8, Event.where("action LIKE 'v2\\_%' ESCAPE '\\'").count
    assert Event.where("action LIKE 'v2\\_%' ESCAPE '\\'").all? { [ it.actor_kind, it.actor_name, it.presence ] == [ "import", "brain2_import", "owner" ] }
    assert_equal Task.sole, Event.find_by!(action: "v2_action_opened").eventable
    assert_equal Processes::Process.sole, Event.find_by!(action: "v2_process_added").eventable
    assert_equal 8, result[:events].values.sum
  end

  test "ties a watched link to the source Brain 2 kept for it, and holds what the owner linked and took off there" do
    playbook = "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOp/edit"
    watch = <<~TOML
      [[source]]
      key = "playbook-proc-0001"
      kind = "drive-doc"
    TOML
    import instance([
      owner_added, event(2, "area.added", id: "producao", data: { "name" => "Produção" }),
      event(3, "process.added", id: "PROC-0001", data: { "title" => "Fornada da manhã", "area" => "producao", "owner" => "voce", "recurrence" => "diaria" }),
      event(4, "doc.linked", id: "PROC-0001", data: { "target" => "PROC-0001", "kind" => "playbook", "ref" => playbook, "watch" => true }),
      event(5, "doc.linked", id: "PROC-0001", data: { "target" => "PROC-0001", "kind" => "outro", "ref" => "https://example.com/a" }),
      event(6, "doc.unlinked", id: "PROC-0001", data: { "target" => "PROC-0001", "ref" => "https://example.com/a" })
    ], watch_toml: watch)

    assert_equal [ Source.sole ], DocLink.watched.map(&:watched_source)
    [ playbook, "https://example.com/a/" ].each do |ref|
      assert_raises(Brain::Error::GateRequired, ref) { acting_as(:agent) { DocLink.link(target: "PROC-0001", kind: "outro", ref:, prov: "observado", source: "chat") } }
    end

    acting_as(:owner) { Source.sole.remove }
    assert_equal [ false, nil ], DocLink.sole.values_at(:watch, :watched_source_id)
    acting_as(:owner) { Event.where(action: "doc_linked").last.undo }
    assert_equal [ true, "playbook-proc-0001" ], [ DocLink.sole.watch, DocLink.sole.watched_source.key ]
    acting_as(:owner) { DocLink.sole.unlink }
    assert_equal "playbook-proc-0001", Source.sole.key, "no event says a link made it, so it is his"
  end

  # Brain 2 kept one source for a record's watched links of one kind, pointed at the newest.
  test "ties the source of two watched playbooks on one process to the newest, and lists no second one for it" do
    older, newer = %w[ 1AbCdEfGhIjKlMnOp 2BcDeFgHiJkLmNoP ].map { "https://docs.google.com/document/d/#{it}/edit" }
    watch = <<~TOML
      [[source]]
      key = "playbook-proc-0001"
      kind = "drive-doc"
    TOML
    link = ->(seq, ref) { event(seq, "doc.linked", id: "PROC-0001", data: { "target" => "PROC-0001", "kind" => "playbook", "ref" => ref, "watch" => true }) }
    import instance([
      owner_added, event(2, "area.added", id: "producao", data: { "name" => "Produção" }),
      event(3, "process.added", id: "PROC-0001", data: { "title" => "Fornada da manhã", "area" => "producao", "owner" => "voce", "recurrence" => "diaria" }),
      link[4, older], link[5, newer]
    ], watch_toml: watch)

    assert_equal [ [ older, nil ], [ newer, "playbook-proc-0001" ] ], DocLink.order(:id).map { [ it.ref, it.watched_source&.key ] }
    assert_equal [ [ older, false ], [ newer, true ] ], Brain::Extensions::Docs.of("PROC-0001").map { [ it.ref, it.watch ] }, "the page says watched of what a source reads"

    acting_as(:owner) { DocLink.find_by!(ref: newer).unlink }
    acting_as(:owner) { DocLink.link(target: "PROC-0001", kind: "playbook", ref: newer, watch: true) }
    assert_equal %w[ playbook-proc-0001 ], Source.where(kind: "drive-doc").pluck(:key)
    acting_as(:owner) { DocLink.link(target: "PROC-0001", kind: "playbook", ref: older, watch: true) }
    assert_equal %w[ 1AbCdEfGhIjKlMnOp playbook-proc-0001 ], Source.where(kind: "drive-doc").pluck(:key).sort
  end

  test "writes the artifacts on the originals copied from RAW, the profile and the plan changes, naming sources by the original" do
    folder = instance([
      owner_added,
      event(2, "artifact.added", id: "PROCESSED/2026/11/ata.md", by: "agent", source: "RAW/2026/11/meetings/ata.md",
        data: { "kind" => "reuniao", "title" => "Ata da fornada", "raw" => "RAW/2026/11/meetings/ata.md", "people" => [ "voce" ],
          "deliverable" => "PROJ-1.1", "summary" => "Forno a lenha na reforma." }),
      event(3, "action.opened", id: "TASK-0001", by: "agent", source: "PROCESSED/2026/11/ata.md",
        data: { "title" => "Orçar o duto do forno", "owner" => "voce" }),
      event(4, "plan.changed", data: { "diff" => "+ PROJ-1.1 Projeto executivo aprovado", "reason" => "entra no plano", "approval" => "ok" })
    ]) do |root|
      root.join("vault/RAW/2026/11/meetings").mkpath
      root.join("vault/RAW/2026/11/meetings/ata.md").write("# Ata da fornada\n")
      root.join("vault/PROFILE").mkpath
      root.join("vault/PROFILE/profile.md").write("# Perfil\n\nSócio-padeiro da Forno & Farinha.\n")
    end

    import folder

    artifact = Artifact.sole
    assert_equal [ "processed", "Ata da fornada", [ "PROJ-1" ], "PROJ-1.1", [ "voce" ] ],
      [ artifact.original.status, artifact.title, artifact.project_codes, artifact.deliverable_code, artifact.people.map(&:slug) ]
    assert_equal artifact.original.code, Task.sole.source
    assert_equal artifact, Event.find_by!(action: "v2_artifact_added").eventable
    assert_match "Sócio-padeiro da Forno & Farinha.", Profile.sole.about
    assert_equal [ "PROJ-1.1", "added", "owner" ], PlanChange.sole.attributes.values_at("node_code", "kind", "approval_presence")
  end

  test "drops unknown top-level keys and keeps unknown data keys in the envelope (L-20)" do
    opened = event(2, "action.opened", id: "TASK-0001", data: { "title" => "Pedir orçamento", "owner" => "voce", "forno" => { "lenha" => [ 2 ] } },
      "extra" => "descartado", "agent" => "claude-code")

    import instance([ owner_added, opened ])

    v2 = Event.find_by!(action: "v2_action_opened").particulars["v2"]
    assert_equal %w[ seq ts type id date by prov source data ], v2.keys
    assert_equal({ "lenha" => [ 2 ] }, v2.dig("data", "forno"))
    assert_not v2.key?("extra")
    assert_equal "Pedir orçamento", Task.sole.title
  end

  test "imports nothing when a line cannot be read" do
    folder = instance([ owner_added, event(2, "action.opened", id: "TASK-0001", data: { "title" => "Pedir orçamento", "owner" => "voce" }),
      "{\"seq\": 3, \"type\": \"action.closed\"", event(4, "run.completed", id: "run-1", data: { "ok" => true }) ]) do |root|
      root.join("vault/RAW/2026/11/meetings").mkpath
      root.join("vault/RAW/2026/11/meetings/ata.md").write("# Ata da fornada\n")
    end

    error = assert_raises(Brain::Extensions::Refused) { import(folder) }

    assert_equal :import_line_unreadable, error.reason
    assert_match "linha 3", error.message
    assert_nothing_imported
  end

  test "imports nothing when a record fails halfway, undoing what was written and the files copied" do
    folder = instance([ owner_added, event(2, "action.opened", id: "TASK-0001", data: { "title" => "Pedir orçamento", "owner" => "voce" }),
      event(3, "area.added", id: "producao", data: { "name" => "Produção" }),
      event(4, "process.added", id: "PROC-0001", data: { "title" => "Fornada", "area" => "atendimento" }) ]) do |root|
      root.join("vault/RAW/2026/11/meetings").mkpath
      root.join("vault/RAW/2026/11/meetings/ata.md").write("# Ata da fornada\n")
    end
    store = Pathname(@instances).join("store")

    with_file_store(store) do
      assert_no_turbo_stream_broadcasts(Event::Broadcastable::STREAM) do
        assert_raises(Brain::Extensions::Refused) { import(folder) }
      end
    end

    assert_nothing_imported
    assert_empty store.glob("**/*").select(&:file?), "the copied file is taken back out"
  end

  test "imports nothing when an event names a record the ledger never created" do
    error = assert_raises(Brain::Extensions::Refused) { import instance([ owner_added, event(2, "action.closed", id: "TASK-0009", data: { "how" => "ok" }) ]) }

    assert_equal :import_event_broken, error.reason
    assert_nothing_imported
  end

  test "reads legacy codes as the current ones and continues each sequence after Brain 2's highest (C-04)" do
    goals = GOALS.sub("## GOAL-1", "## G1").sub("### PROJ-1", "### P1").sub("PROJ-1.1", "P1.1") + "<!-- removidos: GOAL-7 · PROJ-8 -->\n"
    folder = instance([
      owner_added,
      event(2, "action.opened", id: "A-0001", data: { "title" => "Pedir orçamento", "owner" => "voce", "project" => "P1" }),
      event(3, "action.opened", id: "A-0012", data: { "title" => "Conferir forno", "owner" => "voce", "deliverable" => "P1.1" }),
      event(4, "action.updated", id: "A-0012", data: { "blocked_by" => [ "A-1" ] }),
      event(5, "decision.made", id: "D-0003", data: { "title" => "Forno a lenha", "decided_by" => [ "voce" ], "project" => "P1" }),
      event(6, "message.drafted", id: "M-0004", data: { "to" => "voce", "text" => "Oi" })
    ], goals:)

    import folder

    assert_equal %w[ TASK-0001 TASK-0012 ], Task.order(:code).pluck(:code)
    assert_equal [ "TASK-0001" ], Task.find_by_code!("A-0012").blocked_by.map(&:code)
    assert_equal [ "GOAL-1", "PROJ-1", "PROJ-1.1" ], [ Goal.sole.code, Project.sole.code, Deliverable.sole.code ]
    assert_equal "PROJ-1", Decision.find_by_code!("D-3").project.code
    assert_equal "TASK-0013", IdSequence.next_code("TASK")
    assert_equal "DEC-0004", IdSequence.next_code("DEC")
    assert_equal "MSG-0005", IdSequence.next_code("MSG"), "a message code is never handed out again, though messages are history only"
    assert_equal [ "GOAL-8", "PROJ-9" ], [ IdSequence.next_code("GOAL"), IdSequence.next_code("PROJ") ], "retired codes are never reused"
    assert_equal "M-0004", Event.find_by!(action: "v2_message_drafted").particulars.dig("v2", "id"), "history keeps the code as written"
    assert_equal "MSG-0004", Event.find_by!(action: "v2_message_drafted").code
  end

  test "keeps U+2028, U+2029, U+0085 and U+000C inside imported strings" do
    title = "Fornada\u2028de pão\u2029de queijo\u0085às 5h\u000Cno forno 2"
    import instance([ owner_added, event(2, "action.opened", id: "TASK-0001", data: { "title" => title, "owner" => "voce" }) ])

    assert_equal title, Task.sole.title
    assert_equal title, Event.find_by!(action: "v2_action_opened").particulars.dig("v2", "data", "title")
  end

  test "copies RAW files into Active Storage and skips every symlink under RAW/**" do
    outside = Pathname(@instances).join("fora.md").tap { it.write("# Fora da instância\n") }
    folder = instance([ owner_added ]) do |root|
      raw = root.join("vault/RAW/2026/11/meetings").tap(&:mkpath)
      raw.join("ata-da-fornada.md").write("# Ata da fornada\n")
      raw.join("link-para-fora.md").make_symlink(outside)
      root.join("vault/RAW/2026/11/documents").make_symlink(outside.dirname)
    end

    result = import(folder).result

    original = Original.sole
    assert_equal [ "meetings", "inbox", "# Ata da fornada\n" ], [ original.kind, original.status, original.file.download ]
    assert_equal Date.new(2026, 11, 1), original.captured_at.in_time_zone(Current.zone).to_date
    assert_equal %w[ RAW/2026/11/documents RAW/2026/11/meetings/link-para-fora.md ], result[:skipped_files].map { it["path"] }.sort
    assert result[:skipped_files].all? { it["reason"] == "symlink" }
  end

  # B-14 at the edge: noon of the 1st at UTC+14 is the 31st in UTC, so a day comes out of a capture time only in the
  # machine's zone. An artifact with no day of its own takes its original's (issue #226).
  test "dates an undated artifact and its original's folder on the capture day in the machine's zone, even at UTC+14" do
    added = event(2, "artifact.added", id: "PROCESSED/2026/11/ata.md", by: "agent", source: "RAW/2026/11/meetings/ata.md", date: nil,
      data: { "kind" => "reuniao", "title" => "Ata da fornada", "raw" => "RAW/2026/11/meetings/ata.md" }).except("ts")
    folder = instance([ owner_added, added ]) do |root|
      root.join("vault/RAW/2026/11/meetings").tap(&:mkpath).join("ata.md").write("# Ata da fornada\n")
    end

    in_machine_zone("Pacific/Kiritimati") { import folder }

    assert_equal Date.new(2026, 11, 1), Artifact.sole.occurred_on
    assert_equal "2026/11/meetings/ata.md", Original.sole.file.key
  end

  # P-05: the folder by year and month reads as Brain 2's RAW did, right after the import.
  test "imported RAW files keep year, month and kind" do
    folder = instance([ owner_added ]) do |root|
      root.join("vault/RAW/2025/03/meetings").tap(&:mkpath).join("ata.md").write("# Ata de marco\n")
      root.join("vault/RAW/2026/11/notes").tap(&:mkpath).join("lembrete.md").write("# Lembrete do forno\n")
      root.join("vault/RAW/2026/10/rascunhos").tap(&:mkpath).join("planta.pdf").write("%PDF planta")
    end

    import(folder)

    keys = Original.all.to_h { [ it.file.blob[:filename], it.file.key ] }
    assert_equal({ "ata.md" => "2025/03/meetings/ata.md", "lembrete.md" => "2026/11/notes/lembrete.md",
      "planta.pdf" => "2026/10/documents/planta.pdf" }, keys)
    keys.each_value { assert File.exist?(File.join(ActiveStorage::Blob.service.root, it)), it }
    assert_equal "# Ata de marco\n", Original.find_by!(kind: "meetings").file.download
  end

  test "maps work hours to shifts and watch.toml sources, reading enabled strictly, and turns on what reads them" do
    assert_empty Extension.on.where(name: %w[ slack jira granola google git_repos ])
    watch = <<~TOML
      [[source]]
      key = "gcal-agenda"
      kind = "gcal"
      window = "14d"

      [[source]]
      key = "slack-padaria"
      kind = "slack"
      window = "1d"
      enabled = false

      [[source]]
      key = "slack-forno"
      kind = "slack"
      window = "1d"
      enabled = "no"

      [[source]]
      key = "jira-reforma"
      kind = "jira"
      window = "auto"
      enabled = "sim"

      [[source]]
      key = "gmail-hoje"
      kind = "gmail"
      window = "1d"
      enabled = "talvez"

      [[source]]
      key = "drive-atas"
      kind = "drive"
      window = "1d"
      enabled = 1

      [[source]]
      key = "github-receitas"
      kind = "github"
      enabled = "off"

      [[source]]
      key = "granola-reunioes"
      kind = "granola"
      window = "1d"
      enabled = "disabled"
    TOML
    brain_toml = BRAIN_TOML + "\n[work]\ndays = [1, 2, 6]\nstart = \"04:00\"\nend = \"11:00\"\nlunch = \"07:30-08:00\"\n"

    import instance([ owner_added ], brain_toml:, watch_toml: watch)

    assert_equal({ "gcal-agenda" => true, "slack-padaria" => false, "slack-forno" => false, "jira-reforma" => true, "gmail-hoje" => false,
      "drive-atas" => true, "github-receitas" => false, "granola-reunioes" => false }, Source.order(:id).to_h { [ it.key, it.enabled ] })
    assert_equal %w[ git_repos google granola jira slack ], Extension.on.order(:name).pluck(:name), "N-09: what holds his data comes on"
    assert_equal [ [ "extension_enabled", "import", "sistema" ] ], Event.where(eventable: Extension.on).pluck(:action, :actor_kind, :prov).uniq
    assert_equal "1d", Source.find_by!(key: "jira-reforma").window, "a window Brain cannot read becomes a day, and the report says so"
    assert_equal [ [ 1, "04:00", "07:30" ], [ 1, "08:00", "11:00" ], [ 2, "04:00", "07:30" ], [ 2, "08:00", "11:00" ], [ 6, "04:00", "07:30" ],
      [ 6, "08:00", "11:00" ] ], Shift.ordered.pluck(:weekday, :start_time, :end_time)
    assert_equal "Você (demo)", Profile.sole.name
  end

  test "reads a window longer than Brain reaches as a day, and the report says so" do
    watch = <<~TOML
      [[source]]
      key = "gmail-mes"
      kind = "gmail"
      window = "30d"

      [[source]]
      key = "slack-semanas"
      kind = "slack"
      window = "3w"

      [[source]]
      key = "gcal-quinzena"
      kind = "gcal"
      window = "2w"
    TOML

    result = import(instance([ owner_added ], watch_toml: watch)).result

    assert_equal({ "gmail-mes" => "1d", "slack-semanas" => "1d", "gcal-quinzena" => "2w" }, Source.order(:id).to_h { [ it.key, it.window ] })
    assert_equal [ [ "gmail-mes", "30d" ], [ "slack-semanas", "3w" ] ],
      result.dig(:core, "adjusted").select { it["rule"] == "source_window" }.map { [ it["record"], it["window"] ] }
  end

  # P4-13d: what Brain 2 read in each source comes in one line, and the report names what did not come.
  test "brings what each source read, reports what it left, and switches off one that would be read wider than he wanted" do
    watch = <<~TOML
      [[source]]
      key = "slack-socios"
      kind = "slack"
      channel = "#socios-demo"
      user = "@marina-demo"
      note = "as decisões da reforma"
      exclude = ["U000001", "U000002"]

      [[source]]
      key = "jira-forno"
      kind = "jira"
      jql = "project = FORNO AND status != Done"

      [[source]]
      key = "gmail-longo"
      kind = "gmail"
      query = "from:sonia-demo"
      exclude = "#{"x" * 600}"

      [[source]]
      key = "jira-longo"
      kind = "jira"
      jql = "project = FORNO #{"AND project != REFORMA " * 30}"

      [[source]]
      key = "gmail-desconhecido"
      kind = "gmail"
      labels = "padaria"

      [[source]]
      key = "jira-desligado"
      kind = "jira"
      enabled = false
      jql = "#{"x" * 600}"

      [[source]]
      key = "github-receitas"
      kind = "github"
      path = "~/Receitas-demo/"

      [[source]]
      key = "gcal-agenda"
      kind = "gcal"
    TOML

    result = import(instance([ owner_added ], watch_toml: watch)).result

    assert_equal({ "slack-socios" => "canal #socios-demo; só de @marina-demo; não ler U000001, U000002", "jira-forno" => "JQL project = FORNO AND status != Done",
      "gmail-longo" => "busca from:sonia-demo", "jira-longo" => nil, "gmail-desconhecido" => nil, "jira-desligado" => nil, "github-receitas" => nil, "gcal-agenda" => nil }, Source.order(:id).to_h { [ it.key, it.target ] })
    assert_equal %w[ gmail-longo jira-longo gmail-desconhecido jira-desligado ], Source.where(enabled: false).order(:id).pluck(:key)
    assert_equal({ "gmail-longo" => %w[ exclude ], "jira-longo" => %w[ jql ], "gmail-desconhecido" => %w[ labels ] },
      result.dig(:core, "adjusted").select { it["rule"] == "source_switched_off" }.to_h { it.values_at("record", "fields") }, "the one he had off was not switched")
    assert_equal({ "slack-socios" => %w[ note ], "gmail-longo" => %w[ exclude ], "jira-longo" => %w[ jql ], "gmail-desconhecido" => %w[ labels ], "jira-desligado" => %w[ jql ], "github-receitas" => %w[ path ] },
      result.dig(:core, "adjusted").select { it["rule"] == "source_fields_left" }.to_h { it.values_at("record", "fields") })
  end

  test "reads enabled as Brain 2 does, whatever was typed" do
    { nil => true, true => true, false => false, "true" => true, "SIM" => true, " yes " => true, "no" => false, "off" => false,
      "disabled" => false, "false" => false, "talvez" => false, "" => false, 1 => true, 0 => false, 2 => false, 1.0 => false }.each do |value, on|
      source = value.nil? ? {} : { "enabled" => value }

      assert_equal on, Brain2Import::Settings.enabled?(source), value.inspect
    end
  end

  test "imports only into a fresh database" do
    folder = instance([ owner_added ])
    import folder

    error = assert_raises(Brain::Extensions::Refused) { import folder }
    assert_equal :import_not_fresh, error.reason
    assert_equal 1, Person.count
  end

  test "refuses an unattended import, writing nothing" do
    assert_raises(Brain::Error::ForbiddenPresence) { import instance([ owner_added ]), as: :unattended }

    assert_nothing_imported
  end

  test "refuses a folder that is no Brain 2 instance" do
    error = assert_raises(Brain::Extensions::Refused) { import @instances }

    assert_equal :import_folder_missing, error.reason
  end

  private
    def in_machine_zone(zone)
      pinned, ENV["TZ"] = ENV["TZ"], zone
      Current.reset
      yield
    ensure
      ENV["TZ"] = pinned
      Current.reset
    end

    def with_file_store(root)
      service = ActiveStorage::Blob.service
      ActiveStorage::Blob.service = ActiveStorage::Service::DiskService.new(root: root.to_s).tap { it.name = service.name }
      yield
    ensure
      ActiveStorage::Blob.service = service
    end

    def assert_nothing_imported
      assert_equal [ 0, 0, 0, 0, 0, 0 ], [ Person.count, Task.count, Event.count, Extension.count, Original.count, ActiveStorage::Blob.count ]
    end
end
