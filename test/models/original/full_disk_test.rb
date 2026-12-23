require "test_helper"

# A disk that fills while SQLite itself is writing (apps/brain #109). SQLite then ends the transaction on its own, and
# Rails' rollback used to fail on it: the saved file stayed with no row, and the page answered an error page. SQLite says
# the same "database or disk is full" for a database that may not grow, so no disk has to be filled here.
class Original::FullDiskTest < ActiveSupport::TestCase
  include ChildBrain

  FULL = <<~'RUBY'
    folder = File.dirname(ENV.fetch("CHILD_FILES")) + "/dono"
    FileUtils.mkdir_p(folder)
    base = ApplicationRecord.lease_connection
    grow = ->(pages) { base.execute("PRAGMA max_page_count = #{pages}") }
    full = -> { grow.(base.select_value("PRAGMA page_count")) }
    # The write that finds no room, of the kind SQLite answers by ending the whole transaction.
    base.execute("CREATE TABLE lastro (x)")
    more = -> { base.execute("INSERT INTO lastro VALUES (zeroblob(900000))") }
    room = -> { grow.(1_000_000) }
    owner = ->(&act) { Current.set(presence: "owner", &act) }
    files = -> { Dir.glob(ENV.fetch("CHILD_FILES") + "/**/*", File::FNM_DOTMATCH).select { File.file?(it) }.map { File.basename(it) } }
    # A write the system refuses only at the COMMIT, as a full disk does: no file may grow past the log's size.
    trap("XFSZ", "IGNORE")
    log = ENV.fetch("CHILD_FILES").sub(/files\z/, "brain.sqlite3-wal")
    limited = lambda do |&act|
      Process.setrlimit(:FSIZE, File.size(log), Process::RLIM_INFINITY)
      act.()
    ensure
      Process.setrlimit(:FSIZE, Process::RLIM_INFINITY)
    end
    raised = ->(&act) { act.() && "nothing" rescue Brain::DiskRefusal === $! ? "refused" : "#{$!.class}: #{$!.message}" }
  RUBY

  test "a capture, a snapshot, a copy and a move that SQLite has no room for leave no file, no row and no lock, and are stored once there is room" do
    found = child_result(FULL + <<~'RUBY')
      File.write(folder + "/longo.md", "um contrato")
      File.write(folder + "/levar.md", "um contrato que sai do lugar")
      saves = {
        capture: ->(name) { Original.capture(io: StringIO.new(name), filename: "ata.md") },
        snapshot: ->(name) { Original.snapshot(key: "slack-obra", content: name) },
        copy: ->(_) { Original.drop(paths: [ folder + "/longo.md" ]) },
        move: ->(_) { Original.drop(paths: [ folder + "/levar.md" ], move: true) }
      }
      # Whether SQLite's write lock is held at each delete of a placed file, as another connection finds it.
      locks = []
      other = SQLite3::Database.new(log.delete_suffix("-wal"))
      asked = lambda do
        other.execute("BEGIN IMMEDIATE") && other.execute("ROLLBACK") && "free"
      rescue SQLite3::BusyException
        "held"
      end
      File.singleton_class.prepend(Module.new do
        define_method(:delete) do |*paths|
          locks << asked.() if paths.first.to_s.match?(%r{files/\d})
          super(*paths)
        end
      end)
      fails = {
        "whole" => ->(save) { ApplicationRecord.transaction { save.("um") && more.() } },
        "part" => ->(save) { ApplicationRecord.transaction { ApplicationRecord.transaction(requires_new: true) { save.("dois") && more.() } } },
        "commit" => ->(save) { room.() && limited.() { save.("três") } }
      }
      answers = saves.keys.product(fails.keys).to_h do |save, way|
        rows = Original.count
        full.()
        said = raised.() { owner.() { fails[way].(saves[save]) } }
        room.()
        [ "#{save} #{way}", [ said, Original.count - rows, files.() ] ]
      end
      kept = File.read(folder + "/levar.md")
      owner.() { saves.each { |name, save| save.(name.to_s) } }
      puts "RESULT#{JSON.generate(answers:, whole: Original.last(4).map(&:file_whole?), files: files.().size, locks:, kept:, left: Dir.children(folder))}"
    RUBY

    assert_equal [ [ "refused", 0, [] ] ], found["answers"].values.uniq, found["answers"]
    assert_equal [ [ true ] * 4, 4, "um contrato que sai do lugar", [ "longo.md" ] ], found.values_at("whole", "files", "kept", "left")
    assert_equal [ "held" ] * 12, found["locks"], "taken back under the lock, a savepoint's too"
  end

  # The drop's page, a command whose page has no words of its own for a refusal, and a form, which keeps what he typed;
  # then the JSON face of each.
  test "a full disk is said in words on both faces, by any command, and is never an error page" do
    found = child_result(FULL + <<~'RUBY')
      event = owner.() { Original.capture(io: StringIO.new("x"), filename: "x.md") }.events.sole.id
      page = ActionDispatch::Integration::Session.new(Rails.application).tap { it.host!("127.0.0.1") && it.get("/dev/session") }
      paths = Array.new(50) { |n| folder + "/#{n}.md" }.each { File.write(it, it) }
      # Every event, whatever recorded it, finds no room.
      base.execute("CREATE TRIGGER sem_espaco AFTER INSERT ON events BEGIN INSERT INTO lastro VALUES (zeroblob(900000)); END")
      full.()

      asks = {
        drop: [ "/documentos/capturas", { document: { paths: } } ],
        undo: [ "/eventos/#{event}/desfazer", { reason: "teste" } ],
        open: [ "/tarefas", { task: { title: "Conferir o forno novo" } } ]
      }
      answers = asks.transform_values do |(path, params)|
        page.post path, params: params
        html = [ page.response.status, page.flash[:alert] || page.response.body[/O disco recusou[^<]*/] ]
        page.post path + ".json", params: (params[:document] || params[:task] || params).to_json, headers: { "Content-Type" => "application/json" }
        html + [ page.response.status, page.response.parsed_body.dig("error", "code"), page.response.parsed_body.dig("error", "message") ]
      end
      puts "RESULT#{JSON.generate(answers:, files: files.().size, rows: Original.where(origin: "copiado").count, typed: page.tap { it.post("/tarefas", params: asks[:open].last) }.response.body.include?("Conferir o forno novo"))}"
    RUBY

    words = "O disco recusou a gravação. Confira o espaço livre neste computador e tente de novo."
    assert_equal({ "drop" => [ 303, words, 422, "validation", words ], "undo" => [ 303, words, 422, "validation", words ],
      "open" => [ 422, words, 422, "validation", words ] }, found["answers"])
    assert_equal [ 1, 0, true ], found.values_at("files", "rows", "typed")
  end

  # The row commits, and only then has the search index no room. Pressing again on a refusal recorded the decision twice.
  test "a command recorded before the search index found no room answers what it recorded, on the page, JSON and MCP" do
    found = child_result(FULL + <<~'RUBY')
      token = owner.() { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }.token
      File.write(folder + "/levar.md", "um contrato que sai do lugar")
      base.execute("CREATE TRIGGER sem_espaco BEFORE INSERT ON search_records BEGIN INSERT INTO lastro VALUES (zeroblob(900000)); END")
      full.()
      grow.(base.select_value("PRAGMA page_count") + 40)
      moved = owner.() { Original.drop(paths: [ folder + "/levar.md" ], move: true) }.then { [ it.captured.size, it.left_behind ] }

      page = ActionDispatch::Integration::Session.new(Rails.application).tap { it.host!("127.0.0.1") && it.get("/dev/session") }
      json = { "Content-Type" => "application/json" }
      rows = Decision.count
      page.post "/decisoes", params: { decision: { title: "Pela página" } }
      said = [ page.flash[:notice] ]
      page.post "/decisoes.json", params: { title: "Pelo JSON" }.to_json, headers: json
      said << page.response.parsed_body["ok"]
      call = { name: "brain_tasks", arguments: { action: "open", params: { title: "Pedir farinha pelo MCP", prov: "observado", source: "conversa" } } }
      page.post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: call }.to_json,
        headers: json.merge("Accept" => "application/json, text/event-stream", "Authorization" => "Bearer #{token}")
      said << JSON.parse(page.response.parsed_body.dig("result", "content", 0, "text"))["ok"]

      recorded = [ *Decision.order(:id).last(2), Task.order(:id).last ]
      indexed = Search::Record.where(searchable_id: recorded.map(&:id), searchable_type: %w[ Decision Task ]).count { |row| recorded.any? { it.class.name == row.searchable_type && it.id.to_s == row.searchable_id } }
      puts "RESULT#{JSON.generate(said:, moved:, titles: recorded.map(&:title), rows: Decision.count - rows, indexed:, left: Dir.children(folder), locks: Dir.glob(ENV.fetch("CHILD_FILES") + "/.entrada/travas/*").size)}"
    RUBY

    assert_match(/\ADecisão DEC-\d+ registrada/, found["said"].first)
    assert_equal [ true, true, [ 1, [] ] ], [ *found["said"].drop(1), found["moved"] ]
    assert_equal [ [ "Pela página", "Pelo JSON", "Pedir farinha pelo MCP" ], 2, 0 ], found.values_at("titles", "rows", "indexed")
    assert_equal [ [], 0 ], found.values_at("left", "locks"), "and a moved file has left"
  end
end
