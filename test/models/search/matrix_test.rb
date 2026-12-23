require "test_helper"

# Issue #112, whole: what is broken in one place is said there and stops nothing else, and nothing is said of the search that a
# real look did not show. Each row breaks a Brain of its own, in a process of its own; each column is what he then meets.
# The owner's row in Saúde also has a folder open to others, which the bulk fix must put right whatever becomes of the search.
class Search::MatrixTest < ActiveSupport::TestCase
  include ChildBrain

  COLUMNS = %w[ word nowhere row counted pages button then_row then_word bulk job ].freeze
  BOTH, ALONE, REFUSED = "folder, search", "folder", "folder, search refused"

  #                                   word       nowhere    row          counted button      then: row    word       bulk     job: row
  ROWS = {
    "everything right"           => [ "found",   "none",    "ok",        true,   "nothing",  "ok",        "found",   ALONE,   "ok" ],
    "an entry missing"           => [ "out",     "out",     "out",       true,   "fixed",    "ok",        "found",   BOTH,    "ok" ],
    "an old text"                => [ "out",     "out",     "out",       true,   "fixed",    "ok",        "found",   BOTH,    "ok" ],
    "a text of another record"   => [ "found",   "out",     "out",       true,   "fixed",    "ok",        "found",   BOTH,    "ok" ],
    "a NUL in a text"            => [ "found",   "none",    "ok",        true,   "nothing",  "ok",        "found",   ALONE,   "ok" ],
    "a record it refuses"        => [ "out",     "out",     "out",       true,   "partly",   "out",       "found",   REFUSED, "out" ],
    "a bad page of decisions"    => [ "unknown", "unknown", "uncounted", nil,    "partly",   "uncounted", "found",   REFUSED, "uncounted" ],
    "a bad page of its records"  => [ "failed",  "none",    "damaged",   true,   "beyond",   "damaged",   "failed",  REFUSED, "damaged" ],
    "a bad page of its own"      => [ "failed",  "failed",  "damaged",   nil,    "beyond",   "damaged",   "failed",  REFUSED, "damaged" ],
    "its table dropped"          => [ "failed",  "failed",  "damaged",   nil,    "fixed",    "ok",        "found",   BOTH,    "ok" ],
    "its settings gone, started" => [ "failed",  "failed",  "damaged",   nil,    "fixed",    "ok",        "found",   BOTH,    "ok" ]
  }.freeze

  BRAIN = <<~'RUBY'
    require "action_dispatch/testing/integration"
    require Rails.root.join("test/support/fake_health_machine")
    file = Pathname(ActiveRecord::Base.connection_db_config.database)
    real = Health::Machine.new
    Health::Checks.machine = FakeHealthMachine.new(data_dir: file.dirname.join("health").tap(&:mkpath)).tap do |machine|
      machine.mode = 0o755
      %i[ search_damaged? search_standing quick_check databases ].each { |name| machine.define_singleton_method(name) { |*given| real.public_send(name, *given) } }
    end
    inside = ->(&act) { Rails.application.executor.wrap(&act) }
    owner = ->(&act) { Current.set(presence: "owner", &act) }
    closed = -> { ActiveRecord::Base.connection_handler.clear_all_connections!(:all) }
    zero = ->(table) do
      closed.()
      database = SQLite3::Database.new(file.to_s)
      page, size = database.get_first_value("SELECT rootpage FROM sqlite_master WHERE name = ?", [ table ]), database.get_first_value("PRAGMA page_size")
      database.close
      File.open(file, "r+b") { |io| io.seek((page - 1) * size); io.write("\0" * size) }
    end

    task = owner.() { Task.open(title: "Pintar a fachada farinhazul", owner: Person.where(owner: false).first.slug, prov: "declarado", source: "SRC-0901") }
    decision = Decision.last
    Search.repair
    breaks = {
      "everything right" => -> { },
      "an entry missing" => -> { Search.index.remove(task) },
      "an old text" => -> { Search.index.remove(task); Task.find(task.id).then { it.title = "Pintar a fachada"; Search.index.add(it) } },
      "a text of another record" => -> { owner.() { task.owner.revise(name: "Zuleica Prado") } },
      "a NUL in a text" => -> { owner.() { Decision.find(decision.id).update!(title: "Trocar o\0moinho") } },
      "a record it refuses" => -> { Search.index.remove(task); Search.index.remove(decision)
        Decision.prepend(Module.new { define_method(:search_document) { id == decision.id ? raise(ArgumentError, "no text") : super() } }) },
      "a bad page of decisions" => -> { Search.index.remove(task); zero.("decisions") },
      "a bad page of its records" => -> { zero.("search_records") },
      "a bad page of its own" => -> { zero.("search_records_fts_data") },
      "its table dropped" => -> { ActiveRecord::Base.connection.execute("DROP TABLE search_records_fts") },
      "its settings gone, started" => -> { ActiveRecord::Base.connection.execute("DELETE FROM search_records_fts_config"); closed.() }
    }

    said = ->(scope, *keys, **values) { keys.to_h { [ I18n.t(it, scope:, **values), it.to_s ] } }
    busca, folder = I18n.t("health.labels.search"), I18n.t("health.labels.instance")
    words = { **said.("configurations.health.notices", :fixed, :partly, :unchanged, check: busca), **said.("health.fixes", :beyond, :failed, :nothing, check: busca) }
    # The toast's two sentences: what was fixed, and what was not. (This Brain's originals have no files: they are never fixed.)
    bulk = ->(toast) do
      fixed, refused = toast.split(I18n.t("configurations.health.notices.safe_refused", checks: "|").split("|").first)
      [ ("folder" if fixed.include?(folder)), ("search" if fixed.include?(busca)), ("search refused" if refused.include?(busca)) ].compact.join(", ")
    end
    doubts = said.("search.doubts", :failed, :unknown)

    ask = ->(word) { Search::Query.new(word).then { |query| query.records.any? ? "found" : query.doubt.then { it ? doubts.fetch(it, "out") : "none" } } }
    row = -> { Health::Checks.search.then { it.level == "ok" ? "ok" : it.reason } }
    counted = -> { Search::Standing.new.out == Search.models.sum { |model| model.in_batches(of: 100).sum { Search::Standing.wrong(model, it.ids).size } } rescue nil }
    browser = -> { ActionDispatch::Integration::Session.new(Rails.application).tap { it.host! "127.0.0.1"; it.get "/dev/session" } }
    faults = ->(body) { body[/data-health-problems(.*?)data-health-in-order/m, 1].to_s.scan(/data-check="([^"]+)"/).flatten.sort }
    # Saúde and Configurações as he meets them: with no run kept (a first visit), and with the last run already cached in
    # a store that keeps it (every real Brain after that), where the one read of the database outside the checks' guards
    # would answer 500 (issue #112). Saúde says each fault the report says, each in its own row, and nothing fails to open.
    look = -> do
      browser.().then do |session|
        saude = session.get("/configuracoes/saude")
        said = faults.(session.response.body) == inside.() { Health::Report.current.problems.map(&:check).sort } ? "said" : "hidden"
        [ saude, said, session.get("/configuracoes") ]
      end
    end
    warm = ->(looked) do
      keep, Rails.cache = Rails.cache, ActiveSupport::Cache::MemoryStore.new
      inside.() { Health::Report.current }
      looked.().tap { Rails.cache = keep }
    end
    pages = -> { { "cold" => look.(), "warm" => warm.(look) } }
    press = ->(path) { browser.().then { |session| session.post(path); session.flash.to_h.values.join } }

    pages.()
    ActiveRecord::Base.connection.execute("VACUUM INTO '#{file}.whole'")
    closed.()
    apart = ->(broken, &look) do
      Dir["#{file}{,-wal,-shm}"].each { File.delete(it) }
      FileUtils.cp("#{file}.whole", file)
      reader, writer = IO.pipe
      child = fork do
        answer = begin; inside.(&broken); look.(); rescue Exception => error; { error: "#{error.class}: #{error.message.first(300)} #{error.backtrace.grep(%r{/(app|lib|extensions)/[a-z_/]+\.(rb|erb)}).grep_v(%r{/gems/}).first(4)}" }; end
        writer.write(JSON.generate(answer)); writer.close
        Process.exit!(0)
      end
      writer.close
      JSON.parse(reader.read).tap { Process.wait(child) }
    end

    met = breaks.transform_values do |broken|
      { **apart.(broken) { { **inside.() { { word: ask.("farinhazul"), nowhere: ask.("xyzzyq"), row: row.(), counted: counted.() } }, pages: pages.() } },
        **apart.(broken) { press.("/configuracoes/saude/checagens/search/conserto").then { |said| inside.() { { button: words.fetch(said, said), then_row: row.(), then_word: ask.("farinhazul") } } } },
        **apart.(broken) { press.("/configuracoes/saude/consertos-seguros").then { { bulk: bulk.(it) } } },
        **apart.(broken) { inside.() { Search::RepairJob.perform_now; { job: row.() } } } }
    end
    jump = -> { browser.().get("/ir-para?q=xyzzyq") }
    met["open"] = %w[ extensions harnesses memory_setups people preferences profiles proposals search_records_fts_config sources tasks ].to_h { |table| [ table, apart.(-> { zero.(table) }) { { "cold" => [ *look.(), jump.() ], "warm" => warm.(-> { [ *look.(), jump.() ] }) } } ] }
    puts "RESULT#{JSON.generate(met)}"
  RUBY

  test "says what is broken where it is, says nothing it did not look at, and stops nothing else" do
    met = child_result(BRAIN)

    ROWS.each do |broken, expected|
      expected = COLUMNS.zip(expected.dup.insert(4, { "cold" => [ 200, "said", 200 ], "warm" => [ 200, "said", 200 ] })).to_h
      assert_equal expected, met[broken], broken
    end
    assert_equal [ { "cold" => [ 200, "said", 200, 200 ], "warm" => [ 200, "said", 200, 200 ] } ], met["open"].values.uniq, "a page did not open, or hid a fault of its own row, with one of these tables damaged: #{met["open"]}"
  end
end
