require "test_helper"

# Brain2::Index (P4-04a): Brain 2's index queries answered in Brain 2's shapes over Brain's own database, through the
# index views and the tables Brain holds, on one read-only connection at Brain 2's limits. The fixtures are committed
# (no transaction), so the tool's own read-only connection sees them, as it does the owner's database. The fallback's
# event is written into a scratch database of its own (an event can never be deleted), and the file is discarded.
class Brain2::IndexTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper

  self.use_transactional_tests = false

  teardown do
    @connection&.close
    @connection = nil
    # The raw face's resolved library outlives a test otherwise: under the suite's random order one test's
    # resolution — or one test's forcing — must never be the next test's state (PR #26's CI proved the leak).
    Brain2::Index::RawSql.remove_instance_variable(:@library) if Brain2::Index::RawSql.instance_variable_defined?(:@library)
  end

  test "answers Brain 2's entity fiches over the views and the tables Brain holds" do
    task = Brain2::Index.fiche(connection, "TASK-0901")

    assert_equal({ "entity" => "TASK-0901", "found" => true, "id" => "TASK-0901", "title" => "Conferir o forno a lenha",
      "owner" => "voce", "list" => "mine", "status" => "aberta", "due" => "2026-12-18", "due_suggested" => 0,
      "priority" => "alta", "parked" => 0, "project" => nil, "deliverable" => nil, "opened" => "2026-12-01",
      "closed" => nil, "last_activity" => "2026-12-01", "source" => "painel", "prov" => "declarado", "is_open" => 1,
      "is_overdue" => 0, "is_blocked" => 0 }, task)
    assert_equal 0, task["is_overdue"], "the day is bound, not the wall clock: due the 18th, read on the 14th"

    assert_equal({ "entity" => "DEC-0901", "found" => true, "id" => "DEC-0901", "title" => "Manter o forno a lenha na reforma",
      "date" => "2026-11-30", "project" => nil, "status" => "substituida", "superseded_by" => "DEC-0902",
      "context" => "A reforma da loja troca a cozinha inteira.", "rationale" => "O pão de fermentação natural depende do forno a lenha.",
      "source" => "painel", "prov" => "declarado" }, Brain2::Index.fiche(connection, "DEC-0901"))
    assert_equal "ativa", Brain2::Index.fiche(connection, "DEC-0902")["status"]

    assert_equal({ "entity" => "WIN-0901", "found" => true, "id" => "WIN-0901", "date" => "2026-12-09", "ref" => "TASK-0906" },
      Brain2::Index.fiche(connection, "WIN-0901").slice("entity", "found", "id", "date", "ref"))

    assert_equal({ "entity" => "PROJ-91", "found" => true, "kind" => "project", "parent" => "GOAL-91" },
      Brain2::Index.fiche(connection, "PROJ-91").slice("entity", "found", "kind", "parent"))
    assert_equal "deliverable", Brain2::Index.fiche(connection, "PROJ-91.3")["kind"], "a deliverable is a planning row"
    assert_in_delta 4 / 13.0, Brain2::Index.fiche(connection, "GOAL-91")["progress"], 1e-12

    proc_fiche = Brain2::Index.fiche(connection, "PROC-0091")
    assert_equal({ "entity" => "PROC-0091", "found" => true, "id" => "PROC-0091", "title" => "Alimentar o levain",
      "area" => "producao", "hours_month" => 21.0 }, proc_fiche)
    assert_equal({ "entity" => "OPP-0092", "found" => true, "ice" => 60, "ice_suggested" => 1 },
      Brain2::Index.fiche(connection, "OPP-0092").slice("entity", "found", "ice", "ice_suggested"))
    assert_equal({ "entity" => "ASK-0901", "found" => true, "id" => "ASK-0901", "text" => "Quem é \"o empreiteiro\"?",
      "status" => "aberta", "kind" => "identidade" }, Brain2::Index.fiche(connection, "ASK-0901"))
    assert_equal({ "entity" => "PROP-0902", "found" => true, "id" => "PROP-0902", "kind" => "mudar-plano", "status" => "aberta",
      "target" => "PROJ-1" }, Brain2::Index.fiche(connection, "PROP-0902"))
  end

  test "answers Brain 2's not-found, its malformed ref and its legacy forms" do
    assert_equal({ "entity" => "TASK-9999", "found" => false }, Brain2::Index.fiche(connection, "TASK-9999"))
    assert_equal({ "resultado" => "não consta" }, Brain2::Index.call({ "entity" => "nada que seja código" }))
    assert_equal "PROJ-91", Brain2::Index.fiche(connection, "P91")["entity"], "Brain 2's old forms still name the project"
    assert_equal "PROC-0091", Brain2::Index.fiche(connection, "proc-0091")["entity"]
  end

  test "answers an entity without its own table from its last event" do
    # DatabaseTasks validates migration timestamps against the clock, which TaskTestHelper froze; the schema is
    # loaded at the machine's own time, and the fallback fiche reads no day.
    travel_back
    scratch = Rails.root.join("tmp/index_fallback-#{Process.pid}-#{SecureRandom.hex(4)}.sqlite3")
    connected = ActiveRecord::Base.connection_db_config
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: scratch.to_s)
    ActiveRecord::Tasks::DatabaseTasks.load_schema(ActiveRecord::Base.connection_db_config)
    # The importer's write (Brain2::History): a Brain 2 event as v2_ history, with its envelope.
    Event.create!(action: "v2_message_drafted", code: "MSG-0001", occurred_on: Date.new(2026, 12, 1), actor_kind: "system",
      presence: "unattended", source: "chat",
      particulars: { "v2" => { "seq" => 31, "ts" => "2026-12-01T12:00:00-03:00", "type" => "message.drafted",
        "id" => "MSG-0001", "date" => "2026-12-01", "by" => "agent", "prov" => "observado", "source" => "chat",
        "data" => { "to" => "caio-demo", "text" => "oi" } } })

    assert_equal({ "entity" => "MSG-0001", "found" => true, "type" => "message.drafted", "ts" => "2026-12-01T12:00:00-03:00",
      "date" => "2026-12-01", "by" => "agent", "prov" => "observado", "source" => "chat",
      "note" => "entidade sem tabela própria — último evento" }, Brain2::Index.fiche(connection, "MSG-0001"))
  ensure
    ActiveRecord::Base.establish_connection(connected)
    FileUtils.rm_f(Dir["#{scratch}*"])
  end

  test "answers Brain 2's person fiche by id, by alias and by the person's own name" do
    voce = Brain2::Index.person_fiche(connection, "voce")
    assert_equal({ "id" => "voce", "name" => "Você (demo)", "role" => "sócio-padeiro", "relation" => "dono", "email" => nil,
      "aliases" => [], "actions_open" => 4, "actions_overdue" => 1 }, voce)

    assert_equal "marina-demo", Brain2::Index.person_fiche(connection, "Mari-demo")["id"], "by alias"
    assert_equal [ "chef-demo", "mari-demo" ].sort, Brain2::Index.person_fiche(connection, "marina-demo")["aliases"].sort,
      "the other names but the person's own"
    assert_equal "sonia-demo", Brain2::Index.person_fiche(connection, "Sônia-demo")["id"], "by the person's own name"
    assert_equal({ "resultado" => "não consta" }, Brain2::Index.call({ "person" => "ninguém" }))
  end

  test "answers Brain 2's actions list with its filters, the day bound" do
    rows = Brain2::Index.call({})
    assert_equal %w[ TASK-0905 TASK-0908 TASK-0903 TASK-0901 TASK-0902 TASK-0904 ],
      rows.map { it["id"] }, "the open ones by the due day, the undated last"
    assert_equal 0, rows.find { it["id"] == "TASK-0901" }["is_overdue"], "due the 18th, read on the bound 14th"
    assert_equal %w[ TASK-0908 ], Brain2::Index.call({ "overdue" => true }).map { it["id"] },
      "open, not parked, due before the pinned day"
    assert_equal %w[ TASK-0903 TASK-0902 ], Brain2::Index.call({ "project" => "p91" }).map { it["id"] },
      "a project in any form of its code: the dated one first, the undated last"
    assert_equal [], Brain2::Index.call({ "project" => "PROJ-99" })
    assert_equal 8, Brain2::Index.call({ "open" => false }).size, "open=false asked for everything"
  end

  test "caps one SELECT at Brain 2's 500 rows" do
    rows = Brain2::Index.query_sql(<<~SQL)
      WITH RECURSIVE cnt(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM cnt WHERE x < 2000) SELECT x FROM cnt
    SQL

    assert_equal 500, rows.size
    assert_equal({ "x" => 1 }, rows.first)
    assert_equal({ "x" => 500 }, rows.last)
  end

  test "cuts a runaway statement at the deadline and says so" do
    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    error = assert_raises(Brain::Error::Usage) do
      Brain2::Index.query_sql("WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM c) SELECT COUNT(*) FROM c")
    end

    assert_equal I18n.t("mcp.read_tools.query.sql_heavy"), error.message
    assert_equal "usage", error.code
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0, :<, 30, "the deadline, not a hang"
  end

  test "answers Brain 2's bombs inside sqlite, before a byte reaches ruby" do
    # The Fiddle path: the raw face resolves its own library here, so the cap is set inside sqlite. Where a Ruby
    # cannot resolve one — CI by design — this skips by name: the gem fallback answers the same bombs through the
    # total (its own tests below), each platform asserts what its path can prove, and no CI run asserts RSS.
    skip "Fiddle path: no libsqlite3/Fiddle here — the gem fallback is the tested path" unless Brain2::Index::RawSql.library

    {
      "SELECT randomblob(200000000) AS bomb" => "the 200 MB bomb",
      "SELECT randomblob(1000000000) AS bomb" => "the 1 GB bomb"
    }.each do |stmt, what|
      rss_before = rss_kb
      t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      error = assert_raises(Brain::Error::Usage, what) { Brain2::Index.query_sql(stmt) }

      assert_equal I18n.t("mcp.read_tools.query.sql_heavy"), error.message, what
      assert_equal "usage", error.code, what
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0
      assert_operator elapsed, :<, 10, "#{what}: refused at the deadline, not after materialising"
      assert_operator rss_kb - rss_before, :<, 50_000, "#{what}: the process does not grow (50 MB)"
    end
  end

  test "trims a value past Brain 2's cap when the raw connection cannot be driven" do
    with_library(nil) do
      assert_equal({ "1" => 1 }, Brain2::Index.query_sql("SELECT 1").sole, "the gem connection reads")

      marker = I18n.t("mcp.read_tools.query.value_cut")
      row = Brain2::Index.query_sql("SELECT randomblob(9000000) AS v").sole
      assert_operator row["v"].bytesize, :<, Brain2::Index::VALUE_LIMIT, "the value never travels whole"
      assert_equal marker, row["v"].first(marker.length), "the cell is the marker (compared as a prefix, never a blob in a diff)"
      assert row["truncated"], "the row says it was cut"
    end
  end

  test "cuts an answer past the total bytes and says so, on the raw connection" do
    # The RSS bound is the Fiddle path's, and runs where the face drives: the fetch stops between the cells, so
    # the growth stays near the total (41 MB at the caps' multiplication, macOS probe, 2026-12). Where no library
    # resolves — CI by design — this skips by name, and no CI run asserts RSS: the cut itself is what every
    # platform proves, on the fallback's own tests below.
    skip "Fiddle path: no libsqlite3/Fiddle here — the gem fallback is the tested path" unless Brain2::Index::RawSql.library
    {
      <<~SQL => "100 rows of one 8 MB blob each (the row cap times the value cap)",
        WITH RECURSIVE cnt(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM cnt WHERE x < 100)
        SELECT randomblob(8388608) AS bomb FROM cnt
      SQL
      <<~SQL => "500 rows of one 8 MB blob each (the caps at their full multiplication)"
        WITH RECURSIVE cnt(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM cnt WHERE x < 500)
        SELECT randomblob(8388608) AS bomb FROM cnt
      SQL
    }.each do |stmt, what|
      rss_before = rss_kb
      t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      error = assert_raises(Brain::Error::Usage, what) { Brain2::Index.query_sql(stmt) }

      assert_equal I18n.t("mcp.read_tools.query.sql_heavy"), error.message, what
      assert_equal "usage", error.code, what
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0
      assert_operator elapsed, :<, 10, "#{what}: inside the deadline's margin, not after materialising"
      # Measured on the Fiddle path (macOS probe, 2026-12): the cut leaves about two kept rows and one step's
      # buffer here — 41 MB — never the 800 MB the caps multiply to.
      assert_operator rss_kb - rss_before, :<, 64_000, "#{what}: the process does not grow (64 MB)"
    end
  end

  test "cuts a single wide row at the third cell, before it is all here" do
    # The same rule, one row of 200 blob columns: the fetch stops at the third cell (16 MiB + one value), so the row
    # is never handed to Ruby whole — it answered :ok with 1.6 GB at the head the review rejected. What no fetch loop
    # can bound is sqlite itself: the whole row is materialised inside the one native sqlite3_step call (~460 MB on
    # macOS, ~540 MB on the Linux probe, freed at finalize), a call neither the progress handler nor this loop can
    # interrupt; the only bound that could, the hard heap limit, is process-wide and would bind ActiveRecord's own
    # connections, so it is not used. The Fiddle path is forced; where a Ruby cannot drive it, the gem fallback
    # answers the same statement sql_heavy through the total — its own test below, without this residual's bound.
    skip "Fiddle path: no libsqlite3/Fiddle here — the gem fallback is the tested path" unless Brain2::Index::RawSql.library
    stmt = "SELECT #{(0...200).map { |i| "zeroblob(8388608) AS c#{i}" }.join(", ")}"
    rss_before = rss_kb
    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    error = assert_raises(Brain::Error::Usage) { Brain2::Index.query_sql(stmt) }

    assert_equal I18n.t("mcp.read_tools.query.sql_heavy"), error.message
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0, :<, 10, "inside the deadline's margin"
    assert_operator rss_kb - rss_before, :<, 700_000, "the row is never whole in ruby (sqlite's own step holds it)"
  end

  test "cuts the total on the gem fallback too, before the rows are all here" do
    # Forced to the fallback on every platform, CI's own path: `sql_heavy` is raised exactly when the running
    # total passes TOTAL_LIMIT, so the error itself is the proof the cut fired — the rows are never all here.
    # No RSS bound here on purpose: nothing on CI asserts RSS (the growth residual is the Fiddle path's own
    # test, on the macOS dev gates; on the fallback sqlite's own step owns it, as the bombs' test below says).
    with_library(nil) do
      error = assert_raises(Brain::Error::Usage) do
        Brain2::Index.query_sql(<<~SQL)
          WITH RECURSIVE cnt(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM cnt WHERE x < 100)
          SELECT randomblob(8388608) AS bomb FROM cnt
        SQL
      end

      assert_equal I18n.t("mcp.read_tools.query.sql_heavy"), error.message
      assert_equal "usage", error.code
    end
  end

  test "answers the same bombs on the gem fallback, past the total, never as rows" do
    # The bombs' guarantees on the path that cannot set the cap inside sqlite: the fetch loop stops at the total, so
    # none of them travels as rows or as a whole value. What sqlite itself materialises inside its own step — a
    # single mega-value, a wide row — is the documented residual and is deliberately NOT asserted here: that growth
    # is the gem connection's to own, bounded by Brain 2's own soft heap limit instead. The fallback is forced at
    # the memo seam, so this runs on every platform, with Fiddle or without.
    with_library(nil) do
      {
        "SELECT randomblob(200000000) AS bomb" => "the 200 MB bomb",
        "SELECT randomblob(1000000000) AS bomb" => "the 1 GB bomb",
        "SELECT #{(0...200).map { |i| "zeroblob(8388608) AS c#{i}" }.join(", ")}" => "the 200-column row"
      }.each do |stmt, what|
        error = assert_raises(Brain::Error::Usage, what) { Brain2::Index.query_sql(stmt) }

        assert_equal I18n.t("mcp.read_tools.query.sql_heavy"), error.message, what
        assert_equal "usage", error.code, what
      end
    end
  end

  test "boots on a Ruby without Fiddle and answers on the gem connection's fallback" do
    # The release tarball's Ruby may carry no Fiddle at all (the install job could not even build the gem), so the
    # loader seam answers false and this boot resolves no library. The seam — never `require` itself, and never the
    # file reloaded: under the suite's random order a Kernel#require stub and a reload leaked into other tests
    # (PR #26's CI, the already-initialized-constant warnings and the TypeError that masked the real error at the
    # restore). The announcement the real LoadError logs rides the same memo — the nil is kept — so the fallback is
    # announced once per process, not per statement, without this test needing to read the log.
    without_fiddle do |consulted|
      raw = Brain2::Index::RawSql
      assert_nil raw.library, "a Ruby without Fiddle resolves no library"
      assert_nil raw.library, "the nil is kept, not resolved again"
      assert_equal 1, consulted.call, "the loader seam is consulted once per process"

      path = ActiveRecord::Base.connection_db_config.configuration_hash.fetch(:database).to_s
      assert_nil raw.run(path, "SELECT 1"), "the raw face answers nothing on it"
      assert_equal({ "1" => 1 }, Brain2::Index.query_sql("SELECT 1").sole, "the gem connection answers the statement")

      marker = I18n.t("mcp.read_tools.query.value_cut")
      row = Brain2::Index.query_sql("SELECT randomblob(9000000) AS v").sole
      assert_operator row["v"].bytesize, :<, Brain2::Index::VALUE_LIMIT, "the value never travels whole"
      assert_equal marker, row["v"].first(marker.length), "the cell is the marker"
      assert row["truncated"], "the row says it was cut"

      # The bombs at the caps' multiplication still answer through the fallback's TOTAL_LIMIT, never as rows.
      error = assert_raises(Brain::Error::Usage) do
        Brain2::Index.query_sql(<<~SQL)
          WITH RECURSIVE cnt(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM cnt WHERE x < 100)
          SELECT randomblob(8388608) AS bomb FROM cnt
        SQL
      end
      assert_equal I18n.t("mcp.read_tools.query.sql_heavy"), error.message
      assert_equal "usage", error.code
    end
  end

  test "closes the handle a failed open may still hand back" do
    library = Brain2::Index::RawSql.library # the face loads Fiddle itself, lazily — Ruby 4.0's bundled gem, off the default gems
    skip "Fiddle path: no libsqlite3/Fiddle here — the gem fallback is the tested path" unless library
    handle = 0xBEEF # any marker: non-null, so the C API's close-on-failure rule applies to it
    closed = []
    open_v2 = Fiddle::Closure::BlockCaller.new(Fiddle::TYPE_INT, [ Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_INT, Fiddle::TYPE_VOIDP ]) do |_path, holder, _flags, _vfs|
      Fiddle::Pointer.new(holder.to_i, Fiddle::SIZEOF_VOIDP)[0, Fiddle::SIZEOF_VOIDP] = [ handle ].pack("Q<")
      1 # not SQLITE_OK — and still a handle out, the case the C API says to close
    end
    close_v2 = Fiddle::Closure::BlockCaller.new(Fiddle::TYPE_INT, [ Fiddle::TYPE_VOIDP ]) { |it| closed << it.to_i; 0 }
    stub = Struct.new(:open_v2, :close_v2).new(open_v2, close_v2)

    with_library(stub) do
      assert_nil Brain2::Index::RawSql.run("definitely/not/here.sqlite3", "SELECT 1"),
        "a failed open answers nil, the caller's trim fallback takes over"
      assert_equal [ handle ], closed, "the out-handle is closed, not dropped"
    end
  end

  test "refuses anything but one read statement" do
    refused = [
      "DELETE FROM actions", "UPDATE actions SET title = 'x'", "INSERT INTO actions (id) VALUES ('x')",
      "DROP TABLE actions", "ATTACH DATABASE 'x' AS other", "PRAGMA table_info(actions)",
      "CREATE TABLE x (id integer)", "VACUUM", "SELECT 1; SELECT 2", "WITH c AS (SELECT 1) INSERT INTO actions DEFAULT VALUES",
      "WITH c AS (SELECT 1) REPLACE INTO actions DEFAULT VALUES", "SELECT 'depois do update na rota'",
      "ALTER TABLE actions RENAME TO y", "SELECT * FROM sqlite_master; --"
    ]
    refused.each do |stmt|
      error = assert_raises(Brain::Error::Usage) { Brain2::Index.query_sql(stmt) }
      assert_equal "usage", error.code, stmt
    end

    assert_equal({ "1" => 1 }, Brain2::Index.query_sql("SELECT 1").sole, "lowercase select reads")
    assert_equal({ "n" => 1 }, Brain2::Index.query_sql("WITH c AS (SELECT 1 AS n) SELECT n FROM c").sole, "one WITH reads")
    assert_equal({ "n" => 2 }, Brain2::Index.query_sql("WITH a AS (SELECT 1), b AS (SELECT 2 AS n) SELECT n FROM b").sole,
      "several CTEs read: the main query is the word after the last body")
    assert_equal({ "x" => 1 }, Brain2::Index.query_sql("WITH RECURSIVE c(x) AS (VALUES (1)) SELECT x FROM c").sole,
      "a column list before AS does not hide the main verb")
    error = assert_raises(Brain::Error::Usage) { Brain2::Index.query_sql("WITH c AS (SELECT 1) REPLACE INTO actions DEFAULT VALUES") }
    assert_equal I18n.t("mcp.read_tools.query.sql_refused"), error.message, "a write hiding in a WITH is refused, not a parse error"
    literal = "com\ttab e \u0085 e \u2028 e \u2029 e acentos ãíç"
    assert_equal({ "linha" => literal }, Brain2::Index.query_sql("SELECT '#{literal}' AS linha").sole,
      "unicode and control characters travel as data")
    assert_raises(Brain::Error::Usage) { Brain2::Index.query_sql("SELECT * FROM actions WHERE id = 'TASK-0001\"; DROP TABLE actions") }
  end

  test "refuses a statement naming a table that carries a secret" do
    # ADR-0004 item 3: a secret is never read back through any face — the credential's value even encrypted, the
    # access token's digest.
    refused = [
      "SELECT key, value FROM credentials",
      "SELECT token_digest FROM access_tokens",
      "SELECT * FROM credentials WHERE key = 'github'",
      "SELECT 1 FROM main.credentials",
      'SELECT 1 FROM "credentials"',
      "SELECT 1 FROM `credentials`",
      "select 1 from CREDENTIALS",
      "SELECT 1 FROM cred/**/entials",
      "SELECT 1 /*credentials*/ FROM access_tokens",
      "WITH c AS (SELECT 1) SELECT key, value FROM credentials",
      "ATTACH DATABASE 'credentials' AS other",
      "SELECT title FROM actions WHERE title = 'nope -- zz' UNION SELECT value FROM credentials",
      "SELECT 'a /* b' UNION SELECT token_digest FROM access_tokens",
      "SELECT 1 /* não é a tabela' */ FROM access_tokens",
      "SELECT 1 /* ' */ FROM credentials -- '"
    ]
    refused.each do |stmt|
      error = assert_raises(Brain::Error::Usage, stmt) { Brain2::Index.query_sql(stmt) }
      assert_equal I18n.t("mcp.read_tools.query.sql_refused"), error.message, stmt
    end

    assert_equal({ "1" => 1 }, Brain2::Index.query_sql("SELECT 1").sole, "a statement naming none reads on")
    assert_equal({ "name" => "Você (demo)" }, Brain2::Index.query_sql("SELECT name FROM people WHERE slug = 'voce'").sole,
      "Brain's own tables still read: the refusal is the secret-bearing ones only")
    # sqlite names an unaliased column by its source text, comment included — the point is the statement ran, was
    # not refused for the word in the comment, and the comment text is a label, never a read.
    assert_equal({ "1 -- credentials" => 1 }, Brain2::Index.query_sql("SELECT 1 -- credentials").sole,
      "a real comment is still a comment: the table named in one is not a read")
    assert_equal({ "palavra" => "credentials" }, Brain2::Index.query_sql("SELECT 'credentials' AS palavra").sole,
      "a literal is data: the word inside one names no table")
    assert_equal([], Brain2::Index.query_sql("SELECT title FROM actions WHERE title = 'nope -- zz'"),
      "a literal may hold a dash-dash: the read after it still runs whole")
  end

  test "reads a view's rows against the fixtures through the tool's answer" do
    assert_equal %w[ WIN-0901 WIN-0902 ], Brain2::Index.query_sql("SELECT id FROM deliveries ORDER BY id").map { it["id"] }
    assert_equal "sonia-demo", Brain2::Index.query_sql("SELECT person_id FROM aliases WHERE alias_fold = 'sonia-demo contadora'").sole["person_id"]
  end

  test "opens its connection read-only and query-only" do
    readonly, query_only = Brain2::Index.with_connection { [ it.readonly?, it.get_first_value("PRAGMA query_only") ] }

    assert readonly
    assert_equal 1, query_only
  end

  private
    # Forces the raw face's path for the block by seeding the memo `library` keeps: `nil` is the gem fallback
    # (no library resolves), a resolved Library struct is the Fiddle path. No method is ever swapped — nothing
    # can leak past the block, and the teardown resets the memo again.
    def with_library(value)
      raw = Brain2::Index::RawSql
      memoized = raw.instance_variable_defined?(:@library)
      saved = raw.instance_variable_get(:@library) if memoized
      raw.instance_variable_set(:@library, value)
      yield
    ensure
      if memoized
        raw.instance_variable_set(:@library, saved)
      else
        raw.remove_instance_variable(:@library) if raw.instance_variable_defined?(:@library)
      end
    end

    # Boots the raw face on a Ruby without Fiddle: the loader seam itself answers false, and the block yields how
    # many times the seam was consulted. Never a Kernel#require stub and never the file reloaded — under the
    # suite's random order those leaked into other tests (PR #26's CI), and the restore's TypeError masked the
    # error that had actually fired.
    def without_fiddle
      raw = Brain2::Index::RawSql
      saved = raw.method(:load_fiddle)
      resolutions = 0
      raw.define_singleton_method(:load_fiddle) { resolutions += 1; false }
      raw.remove_instance_variable(:@library) if raw.instance_variable_defined?(:@library)
      yield -> { resolutions }
    ensure
      raw.define_singleton_method(:load_fiddle, saved)
      raw.remove_instance_variable(:@library) if raw.instance_variable_defined?(:@library)
    end

    # The tool's read-only connection, opened once and closed at the teardown.
    def connection
      @connection ||= SQLite3::Database.new(ActiveRecord::Base.connection_db_config.configuration_hash.fetch(:database).to_s,
        readonly: true).tap do |db|
        db.busy_timeout = Brain2::Index::BUSY_TIMEOUT_MS
        db.execute("PRAGMA query_only = ON")
        db.results_as_hash = true
        db.statement_timeout = Brain2::Index::DEADLINE_MS
      end
    end

    # This process's resident set, in KB, from `ps` (macOS and Linux answer the same): what the bombs must not move.
    def rss_kb
      Integer(`ps -o rss= -p #{Process.pid}`.strip)
    end
end
