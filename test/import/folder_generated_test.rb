require "test_helper"
require_relative "import_test_helper"
require_relative "../support/generated"

# A Brain 2 folder that is not as Brain 2 leaves one, under generated input (P10-01b, spec/09): lines cut, values of another type or size,
# codes twice or in a circle, other encodings, links, files that are empty, binary or folders. It ends in an import or in a refusal said in
# words, with nothing of it here and his folder as it was.
class Brain2Import::FolderGeneratedTest < ActiveSupport::TestCase
  include ImportTestHelper, DiskFixtures, Generated, MachineZone

  LEDGER, PLAN, LOG, BRAIN, WATCH = Brain2Import::Folder::PARTS.values_at(:ledger, :plan, :plan_log, :brain, :watch)
  RAW = "vault/RAW/2026/11/meetings"
  # What a path may be in place of a file. `Data`, so that shrinking leaves it whole.
  Odd = Data.define(:kind, :to)

  # One of each event a record is made of.
  EVENTS = [
    [ "person.added", "voce", { "name" => "Você (demo)", "role" => "sócio-padeiro" } ], [ "person.added", "marina-demo", { "name" => "Marina (demo)", "aliases" => [ "Mari-demo" ] } ],
    [ "person.added", "heitor-demo", { "name" => "Heitor (demo)", "email" => "heitor-demo@example.com" } ], [ "person.updated", "heitor-demo", { "role" => "padeiro-chefe", "aliases_add" => [ "Tor-demo" ] } ],
    [ "person.merged", "heitor-demo", { "into" => "marina-demo", "reason" => "a mesma pessoa" } ], [ "area.added", "producao", { "name" => "Produção", "aliases" => [ "forno" ] } ],
    [ "area.updated", "producao", { "note" => "a cozinha" } ], [ "artifact.added", "PROCESSED/2026/11/ata.md", { "title" => "Ata", "kind" => "reuniao", "raw" => "RAW/2026/11/meetings/ata.md", "people" => [ "voce" ], "projects" => [ "PROJ-1" ], "summary" => "Forno" } ],
    [ "action.opened", "TASK-0001", { "title" => "Orçar o forno", "owner" => "voce", "due" => "2026-12-20", "due_suggested" => true, "due_reason" => "a feira", "effort_min" => 90, "deliverable" => "PROJ-1.1", "people" => [ "marina-demo" ] } ],
    [ "action.opened", "A-0002", { "title" => "Mandar a lista", "owner" => "marina-demo", "list" => "waiting", "blocked_by" => [ "TASK-0001" ], "priority" => "alta" } ],
    [ "action.updated", "TASK-0001", { "unblocks" => [ "TASK-0002" ], "note" => "Ligar cedo", "clear" => [ "due" ], "not_dup_add" => [ "TASK-0002" ] } ], [ "action.closed", "TASK-0001", { "how" => "feito", "outcome" => "ok" } ],
    [ "action.reopened", "TASK-0001", { "reason" => "faltou" } ], [ "action.dropped", "TASK-0002", { "reason" => "repetida", "duplicate_of" => "TASK-0001" } ],
    [ "decision.made", "DEC-0001", { "title" => "Forno a gás", "decided_by" => [ "voce" ], "project" => "PROJ-1", "context" => "preço" } ], [ "decision.made", "DEC-0002", { "title" => "Forno a lenha", "supersedes" => "DEC-0001" } ],
    [ "decision.superseded", "DEC-0002", { "reason" => "fumaça" } ], [ "delivery.recorded", "WIN-0001", { "title" => "Forno no lugar", "ref" => "TASK-0001" } ],
    [ "proposal.opened", "PROP-0001", { "kind" => "fechar-acao", "summary" => "Fechar", "target" => "TASK-0001" } ], [ "proposal.accepted", "PROP-0001", { "quote" => "pode" } ],
    [ "question.asked", "ASK-0001", { "text" => "Quem assina?", "options" => [ "Eu", "Marina-demo" ], "context" => [ "TASK-0001" ] } ], [ "question.answered", "ASK-0001", { "answer" => "Eu" } ],
    [ "progress.declared", "PROJ-1", { "pct" => 40, "note" => "obra" } ], [ "plan.changed", nil, { "diff" => "+ PROJ-1.1 Projeto executivo", "reason" => "entra", "approval" => "ok" } ],
    [ "process.added", "PROC-0001", { "title" => "Fornada", "area" => "producao", "owner" => "voce", "per_month" => 20, "duration_min" => "2h", "maturity" => 3, "executors" => [ "marina-demo" ], "tools" => [ "forno" ] } ],
    [ "process.updated", "PROC-0001", { "pains_add" => [ "calor" ], "note" => "de manhã" } ], [ "opportunity.added", "OPP-0001", { "title" => "Medir", "area" => "producao", "process" => "PROC-0001", "hours_saved" => 4, "people" => [ "voce" ] } ],
    [ "opportunity.scored", "OPP-0001", { "impact" => 4, "confidence" => 3, "ease" => 4, "ice_suggested" => true, "reason" => "simples" } ], [ "opportunity.evidence", "OPP-0001", { "source" => "chat" } ],
    [ "opportunity.promoted", "OPP-0001", { "goal" => "GOAL-1", "project" => "PROJ-1" } ], [ "doc.linked", "PROC-0001", { "target" => "PROC-0001", "kind" => "playbook", "ref" => "https://example.com/playbook", "watch" => true } ],
    [ "message.drafted", "MSG-0001", { "to" => "marina-demo", "text" => "Oi" } ], [ "deliverable.updated", "PROJ-1.1", { "state" => "feito", "evidence" => "foto" } ]
  ].each_with_index.map { |(type, id, data), at| Brain2Folder.event(at + 1, type, id:, data:, by: at.odd? ? "agent" : "owner") }.freeze

  FILES = {
    LEDGER => EVENTS, PLAN => "#{Brain2Folder::GOALS}    - [x] PROJ-1.2 Obra · feito: 2026-11-10\n<!-- removidos: PROJ-9 -->\n", LOG => "# Registro\n\n2026-11-20 · PROJ-1 mudou de nome\n",
    BRAIN => "#{Brain2Folder::BRAIN_TOML}[work]\ndays = [1, 2]\nstart = \"08:00\"\nend = \"17:00\"\nlunch = \"12:00-13:00\"\n[runner]\nschedule = \"06:30\"\n[backup]\nweekday = 5\nkeep = 4\n", WATCH => Brain2Folder::WATCH_TOML,
    "vault/PROFILE/sobre.md" => "Padeiro.\n", "vault/FRESH/todo.md" => "- [x] TASK-0001 Orçar\n", "vault/FRESH/records/actions/TASK-0002.md" => "status: aberta\n", "vault/FRESH/.render-state.json" => "{\"todo\":{\"TASK-0001\":false},\"records\":{}}",
    "#{RAW}/ata.md" => "# Ata\n", "#{RAW}/copia.md" => "# Ata\n", "brainlib/__init__.py" => "__version__ = \"2.63.4\"\n"
  }.freeze

  VALUES = [ nil, true, false, 0, -1, 1.5, 10**30, Float::NAN, -Float::INFINITY, "", " ", "x" * 20_000, [], {}, [ nil ], [ [ 1 ] ], [ {} ], { "a" => [ 1 ] }, "voce", "marina-demo", "TASK-0001", "TASK-0002", "A-1", "GOAL-1", "PROJ-1", "PROJ-1.1",
    "PROJ-1.99999999999999999999999", "TASK-99999999999999999999999", "DEC-0001", "OPP-0001", "PROC-0001", "2026-02-30", "0000-00-00", "9999-12-31", "9" * 400, "feita", "aberta", "https://example.com/a b", "../../etc" ].freeze
  LINES = [ "## GOAL-1 — Outra vez", "## GOAL-0 — Zero", "### PROJ-1 — De novo", "### P2 — Sem meta", "- [ ] PROJ-1.1 Repetido", "- [x] PROJ-2.1 · feito: ontem · peso: #{"9" * 60}", "- status: #{"x" * 3_000}", "- dono: ninguém", "- horizonte: 9999-99-99", "<!--", "-->", "```",
    "[owner]", "[[source]]", "[source]", "[work]", "id = \"\"", "id = 7", "name = []", "days = [9, \"x\"]", "key = \"\\uD800\"", "key = \"\\UFFFFFFFF\"", "keep = 1e999", "keep = 1__0", "root.x = 1", "enabled = nao", "window = \"-3d\"", "x = [[[[[[", "a.b.c = {d = 1, e = [2,]}", "schedule = \"25:00\"",
    "2026-11-20 · GOAL-1 · · ·", "9999-99-99 · PROJ-1", "- [x] TASK-0001 A-0002", "status: \"feita\"", "[]", "{", "null" ].freeze

  test "brings the whole folder, before anything is wrong with it" do
    with_folder(FILES) { |folder| assert_equal FILES[LEDGER].size, looked(folder)["events"] and bring(folder) }

    assert_operator rows, :>, FILES[LEDGER].size
  end

  test "ends in an import or in a refusal in words, whatever the folder holds, and never touches it" do
    for_generated(25, method(:odd_folder), within: 20) do |files|
      with_folder(files) do |folder|
        before = picture_of(folder)
        assert_brought_or_refused folder
        assert_equal before, picture_of(folder)
      end
    end
  end

  test "looks at any folder and says what is there, or why not" do
    for_generated(120, method(:odd_folder), within: 5) do |files|
      with_folder(files) { |folder| looked(folder) }
    end
  end

  test "brings nothing of a folder that changes after he saw it" do
    from = ->(random) { [ FILES.keys.excluding("vault/FRESH/todo.md", "brainlib/__init__.py").reject { it.include?("FRESH") }.map { Pathname(it) }.sample(random:), random.rand(3) ] }

    for_generated(8, from, within: 20) do |path, how|
      with_folder(FILES) do |folder|
        found = look(folder)
        change = ->(*) { how.zero? ? folder.join(path).delete : folder.join(path).open("ab") { it.write("\n") } }
        how == 2 ? just_before(Brain::Extensions::CoreImport, :finish, &change) : change.call

        assert_nothing_here do
          assert_raises(Brain::Extensions::Refused) { brought(folder, found) }
          assert_equal 0, rows
        end
      end
    end
  end

  private
    # The bakery's folder with a few things wrong in it.
    def odd_folder(random)
      files = FILES.dup
      random.rand(1..4).times { spoil(files, random) }
      files
    end

    def spoil(files, random)
      path = files.keys.sample(random:)
      case random.rand(12)
      when 0..5 then files[LEDGER] = spoiled(files[LEDGER], random) if files[LEDGER].is_a?(Array)
      when 6 then files[path] = [ "", "\0" * 99, "\xFF\xFE\x00", "\uFEFF", strange_text(random, LINES), Odd.new(kind: :folder, to: nil), Odd.new(kind: :pipe, to: nil), Odd.new(kind: :link, to: [ "/etc/hosts", ".", "ata.md", "nada" ].sample(random:)) ].sample(random:)
      when 7 then files.delete(path)
      when 8 then files["#{RAW}/#{strange_text(random, %w[ ata .md .pdf 2026 ], most: 4).scrub.delete("/\0").first(40)}.md"] = "x"
      else files[path] = with_other_lines(files[path], random) if files[path].is_a?(String)
      end
    end

    def spoiled(events, random)
      at = random.rand(events.size.clamp(1..))
      event = events[at]
      return events unless event.is_a?(Hash)

      case random.rand(8)
      when 0 then events.dup.insert(random.rand(events.size), event)
      when 1 then events.shuffle(random:)
      when 2 then events.dup.tap { it.delete_at(at) }
      when 3 then changed(events, at, JSON.generate(event).then { |line| line.byteslice(0, random.rand(line.bytesize)) + [ "", "\xFF", "\"}", "}" ].sample(random:) })
      when 4 then changed(events, at, event.merge(event.keys.sample(random:) => value(random)))
      else changed(events, at, event.merge("data" => event["data"].is_a?(Hash) && event["data"].any? ? event["data"].merge(event["data"].keys.sample(random:) => value(random)) : value(random)))
      end
    end

    def changed(events, at, event) = [ *events[0...at], event, *events[at + 1..] ]
    def value(random) = random.rand(4).zero? ? strange_text(random, [ "forno", "TASK-0001" ], most: 5).scrub : VALUES.sample(random:)

    def with_other_lines(text, random)
      lines = text.b.split("\n")
      at = random.rand(lines.size + 1)
      case random.rand(3)
      when 0 then lines.insert(at, (random.rand(3).zero? ? strange_text(random, LINES, most: 4) : LINES.sample(random:)).b)
      when 1 then lines[at] = lines[at].to_s.byteslice(0, random.rand(20)).to_s
      else lines.delete_at(at)
      end
      lines.join("\n")
    end

    def with_folder(files)
      root = Pathname(@instances).join("padaria").tap(&:mkpath)
      root.join("vault").mkpath
      files.each do |path, content|
        path = root.join(path)
        path.dirname.mkpath
        case content
        when Odd then { folder: -> { path.mkpath }, pipe: -> { File.mkfifo(path) }, link: -> { path.make_symlink(content.to) } }.fetch(content.kind).call
        when Array then path.binwrite(content.map { it.is_a?(String) ? it.b : JSON.generate(it, allow_nan: true).b }.join("\n"))
        else path.binwrite(content)
        end
      rescue Errno::EILSEQ
        nil # a name this computer's disk does not take
      end
      yield root
    ensure
      FileUtils.rm_rf(root)
    end

    # What the owner is told, when it is a refusal of the importer's; anything else falls.
    def looked(folder)
      look(folder).tap { assert it.to_json }
    rescue Brain::Extensions::Refused => refusal
      assert refusal.message.valid_encoding? && refusal.message.present?
      nil
    end

    def assert_brought_or_refused(folder)
      found = looked(folder) or return

      assert_nothing_here do
        brought(folder, found)
      rescue Brain::Extensions::Refused, ActiveRecord::RecordInvalid => refusal
        assert refusal.message.present?
        assert_equal 0, rows, "half an import"
      end
    end

    def brought(folder, found)
      acting_as(:owner) { Brain2Import::Arrival.bring(folder.to_s, fingerprint: found["fingerprint"]) { assert it.to_json } }
    end

    # Runs the block and takes back what it wrote: what is there after it is what an import that failed left, on the disk too.
    def assert_nothing_here(&)
      ActiveRecord::Base.transaction(joinable: false) do
        yield
        raise ActiveRecord::Rollback
      end
    ensure
      FileUtils.rm_rf(Dir.children(ActiveStorage::Blob.service.root).map { File.join(ActiveStorage::Blob.service.root, it) })
    end

    def rows = [ *Brain2::Import::MODELS.call, Event, PlanChange, DocLink ].sum(&:count)
end
