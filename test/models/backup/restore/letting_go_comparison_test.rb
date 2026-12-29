require "test_helper"

# What the gate says is lost with a kept Brain (P6-05d, ADR-0025 item 29): one matrix of every kind of thing, each only on the kept
# side, and none of them passed over. A table, a group or a kind of file that nothing here speaks of fails, and not the owner after.
class Backup::Restore::LettingGoComparisonTest < ActiveSupport::TestCase
  include Restoring, KeptBrain

  Comparison = Backup::Restore::LettingGo::Comparison

  setup do
    @kept = keep_a_brain
    FileUtils.rm_rf(@kept.join("files"))
    FileUtils.cp_r(files, @kept.join("files"), preserve: true)
    ApplicationRecord.connection.tap { |live| Preference.current.save!; live.execute("UPDATE preferences SET theme = 'dark'") }
    write_brain @kept.join("storage", primary).tap(&:delete)
  end

  test "says they are the same only when everything it compares is, and always what it did not compare" do
    assert_equal [ say("let_go_same"), say("let_go_not_compared"), say("let_go_back"), say("let_go_stays") ], lines
  end

  test "never says they are the same with a log of SQLite's beside the database, which nobody read" do
    leave_a_log(@kept) { it.execute("UPDATE preferences SET theme = 'light'") }
    assert_equal [ say("let_go_not_compared"), say("let_go_back"), say("let_go_stays") ], lines
    assert_includes plan_of(@kept).warning.plain, say("let_go_partly")
  end

  test "never says they are the same of a database that lost Brain's tables, though SQLite opens it" do
    @kept.join("storage", primary).binwrite("")
    assert_equal [ say("let_go_not_compared"), say("let_go_back"), say("let_go_stays") ], lines
    assert_includes plan_of(@kept).warning.plain, say("let_go_unread")
  end

  test "says every table: a record only there, and one with something else in it" do
    tables = ApplicationRecord.connection.tables.grep_v(Comparison::NOT_READ)
    assert_operator tables.size, :>, 50
    altered = tables.select do |table|
      assert_said("#{table}, a record more", only_in(table)) { |db| add_row(db, table, table == "conversations" ? { "discarded_at" => nil } : {}) }
      next if ApplicationRecord.connection.select_value("SELECT COUNT(*) FROM #{table}").zero?

      assert_said("#{table}, another content", another_in(table)) { |db| alter_row(db, table) }
    end
    assert_empty %w[ tasks originals events preferences people ] - altered
    assert_said("a table nobody knows", group("others")) { it.execute("CREATE TABLE forno_antigo (id INTEGER PRIMARY KEY, receita TEXT)"); it.execute("INSERT INTO forno_antigo (receita) VALUES ('pão')") }
    assert_said("a column nobody knows", say("let_go_strange")) { it.execute("ALTER TABLE tasks ADD COLUMN fornada TEXT") }
  end

  test "says what a review found passed over: a withdrawn win's history, a pasted key of memory's, a repository" do
    assert_said("a win recorded and withdrawn", history(1)) { |db| add_row(db, "events", "eventable_type" => "Win", "action" => "win_withdrawn", "particulars" => %({"text":"a fornada de Natal"})) }
    assert_said("a key of memory's", group("every_key")) { |db| add_row(db, "credentials", "key" => "memory.llm", "value" => "chave-a") }
    assert_said("a repository", group("repositories")) { |db| add_row(db, "repositories", "path" => "/srv/receitas-demo") }
  end

  # As the restore's gate counts them (Backup::Restore::Plan::ONLY). A key of memory's is still said, as it goes with the folder.
  test "says nothing of a pairing that only waited, nor of a conversation he had deleted there" do
    phone = { "name" => "Celular da bancada", "kind" => "iphone" }
    { "devices" => [ { "status" => "pareando", **phone }, { "status" => "retirado", **phone }, "1 celular" ],
      "conversations" => [ { "discarded_at" => "2026-12-19 10:00:00" }, { "discarded_at" => nil }, "1 conversa" ] }.each do |table, (none, one, words)|
      assert_said("#{table}, one that counts", say("let_go_only", what: words)) { |db| add_row(db, table, one) }
      database = @kept.join("storage", primary)
      Backup::Source.open(database, readonly: false) { |db| db.execute("PRAGMA ignore_check_constraints = ON"); add_row(db, table, none) }
      assert_equal say("let_go_same"), lines.first, table
    end
  end

  test "tells the same number made again after the two parted from the same record changed" do
    assert_said("another record of the same number", say("let_go_only", what: "1 tarefa")) { it.execute("UPDATE tasks SET created_at = '2020-01-01', title = 'outra' WHERE id = (SELECT MIN(id) FROM tasks)") }
  end

  # Each with what is done to the kept folder, and what is said of it.
  FILES = {
    "an original's file gone today" => [ -> { files.join("2026/12/hoje.md").rename(@workspace.join("tirado")) }, :gone ],
    "a file no row names" => [ -> { @kept.join("files/2026/solta.md").write("solta") }, :gone ],
    "a cut drop's draft" => [ -> { @kept.join("files/.entrada/0b").mkpath; @kept.join("files/.entrada/0b/parte").write("outro rascunho") }, :gone ],
    "a link" => [ -> { @kept.join("files/elo").make_symlink("/nada/aqui") }, :gone ],
    "another size" => [ -> { @kept.join("files/2026/12/hoje.md").write("de hoje, com mais") }, :changed ],
    "the same size and date, another text" => [ -> { @kept.join("files/2026/12/hoje.md").then { |file| file.write("DE HOJE"); File.utime(DAY, DAY, file, files.join("2026/12/hoje.md")) } }, :changed ],
    "a link where there is a file today" => [ -> { @kept.join("files/2026/12/hoje.md").then { it.delete; it.make_symlink(files.join("2026/12/hoje.md")) } }, :unread ],
    "a file where there is a link today" => [ -> { files.join("2026/12/hoje.md").then { it.rename(@workspace.join("tirado")); it.make_symlink(@workspace.join("tirado")) } }, :unread ],
    "every file of today's gone" => [ -> { FileUtils.rm_rf(files) }, :none ],
    "a file beside the databases" => [ -> { @kept.join("storage/bilhete.txt").write("meu") }, :unread ],
    "a file beside the folders" => [ -> { @kept.join("bilhete.txt").write("meu") }, :unread ]
  }.freeze
  DAY = Time.utc(2026, 12, 1)

  test "says every kind of file, by its place and its content, and follows no link" do
    FILES.each do |what, (change, kind)|
      as_it_was do
        instance_exec(&change)
        assert_equal kind == :none ? say("let_go_files_gone.other", count: 2) : say("let_go_files_#{kind}.one"), lines.first, what
        assert_not_includes lines, say("let_go_same"), what
      end
    end
  end

  test "counts as not compared what it may not read, and what is past what a press waits for, smallest first" do
    { "2026/a.bin" => 10, "2026/b.bin" => 20, "2026/c.bin" => 30 }.each { |path, size| [ files, @kept.join("files") ].each { it.join(path).write("x" * size) } }
    assert_includes lines, say("let_go_same")
    small = files.find.select(&:file?).sum(&:size) - 60
    stub_const(Comparison, :READ, small + 30) { assert_equal say("let_go_files_unread.one"), lines.first }
    stub_const(Comparison, :READ, small + 29) { assert_equal say("let_go_files_unread.other", count: 2), lines.first }
    stub_const(Comparison, :READ_FILES, 3) { assert_equal say("let_go_files_unread.other", count: 2), lines.first }
    files.join("2026/c.bin").write("x")
    stub_const(Comparison, :READ, 0) { assert_includes lines, say("let_go_files_changed.one"), "another size needs no reading" }
    @kept.join("files/2026/c.bin").write("x")
    skip "root reads a closed folder" if Process.uid.zero?

    @kept.join("files/2026/a.bin").chmod(0)
    assert_equal say("let_go_files_unread.one"), lines.first
    @kept.join("files/2026/a.bin").chmod(0o600)
    [ 0, 0o400 ].each do |mode| # Closed, and one that lists what it has and opens none of it.
      @kept.join("files/2026").chmod(mode)
      assert_equal say("let_go_files_unread.one"), lines.first
    end
  ensure
    @kept.join("files/2026").chmod(0o700)
  end

  test "finds a file by its place however the disk spells it, and still reads it" do
    files.join("2026/Reuni\u00E3o").tap(&:mkpath).join("Ata.md").write("ata")
    @kept.join("files/2026/reunia\u0303o").tap(&:mkpath).join("ata.md").write("ata")
    assert_includes lines, say("let_go_same")
    @kept.join("files/2026/reunia\u0303o/ata.md").write("ATA")
    assert_equal say("let_go_files_changed.one"), lines.first
  end

  test "changes nothing in the folder it reads, nor in today's" do
    before = [ everything(@kept), everything(files) ]
    lines
    assert_equal before, [ everything(@kept), everything(files) ]
  end

  test "has a name for every table and group" do
    (Backup::Restore::Plan::COUNTED).each { assert I18n.exists?("restores.gate.records.#{it}.one"), it }
    [ *Comparison::GROUPS.values.uniq, "others" ].each { assert I18n.exists?("restores.gate.together_names.#{it}"), it }
    assert_empty Comparison::GROUPS.keys & Backup::Restore::Plan::COUNTED
    counted = Brain::Extensions.registry.entries(:record_type).map { Extension::RecordTable.new(it).name }
    assert_equal ApplicationRecord.connection.tables.grep_v(Comparison::NOT_READ).sort, (Comparison::GROUPS.keys | Backup::Restore::Plan::COUNTED | counted | [ Comparison::HISTORY ]).sort
  end

  private
    def lines = plan_of(@kept).lines.map(&:plain)
    def say(key, **) = I18n.t(key, scope: "restores.gate", **({ count: 1 } if key.end_with?(".one")), **)
    def history(count) = I18n.t("restores.gate.let_go_history", count:)
    def group(name) = say("let_go_together", what: say("together_names.#{name}"))

    def only_in(table)
      return history(1) if table == Comparison::HISTORY
      return group(Comparison::GROUPS[table]) if Comparison::GROUPS.key?(table)

      say("let_go_only", what: I18n.t(Backup::Restore::Plan::COUNTED.include?(table) ? table : "others", scope: "restores.gate.records", count: 1))
    end

    def another_in(table)
      return only_in(table) if table == Comparison::HISTORY || Comparison::GROUPS.key?(table)

      I18n.t("restores.gate.let_go_changed", count: 1)
    end

    # The kept database, changed by the block and then as it was.
    def assert_said(what, line, &)
      database = @kept.join("storage", primary)
      FileUtils.cp(database, whole = @workspace.join("inteiro.sqlite3"))
      Backup::Source.open(database, readonly: false) do |db|
        db.execute("PRAGMA ignore_check_constraints = ON")
        yield db
      end
      said = lines
      assert_equal line, said.first, what
      assert_not_includes said, say("let_go_same"), what
      assert_includes said, say("let_go_not_compared"), what
      true
    ensure
      FileUtils.cp(whole, database)
    end

    def as_it_was
      whole = { files => @workspace.join("de-hoje"), @kept => @workspace.join("guardado") }.each { |folder, at| FileUtils.rm_rf(at); FileUtils.cp_r(folder, at, preserve: true) }
      yield
    ensure
      whole.each { |folder, at| FileUtils.rm_rf(folder); FileUtils.cp_r(at, folder, preserve: true) }
      FileUtils.rm_rf(@workspace.join("tirado"))
    end

    # A row with something in each column, which no rule of the app's was asked about.
    def add_row(db, table, values = {})
      columns = db.execute("PRAGMA table_info(#{table})").to_h { |_, name, type,| [ name, type.match?(/int|bool|dec|float|real/i) ? 9_999_999 : "2026-12-19 10:00:00" ] }
      columns.merge!("id" => 9_999_999, **values)
      db.execute("INSERT INTO #{table} (#{columns.keys.map { "\"#{it}\"" }.join(", ")}) VALUES (#{([ "?" ] * columns.size).join(", ")})", columns.values)
    end

    def alter_row(db, table)
      column = db.execute("PRAGMA table_info(#{table})").map { it[1] }.excluding("id", "created_at").last
      db.execute("UPDATE #{table} SET \"#{column}\" = 'outro valor' WHERE id = (SELECT MIN(id) FROM #{table})")
    end
end
