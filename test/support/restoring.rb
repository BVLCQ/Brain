# An installed Brain in a scratch folder, with the app's own database (a copy of the test's) and files of its own, whose
# restores run whole in this process: the first half (Backup::Restore) and the program that switches. The owner's copies go to
# the workspace's folder. Nothing here is the owner's.
module Restoring
  extend ActiveSupport::Concern

  included do
    include BackupWorkspace, TaskTestHelper, ActiveJob::TestHelper

    setup do
      # A test worker's own database has a name no installed Brain's has (`test.sqlite3_3`), which the program would not see.
      @database_name = Backup::Restore::Preparation.database_name
      Backup::Restore::Preparation.database_name = -> { "production.sqlite3" }
      @installation = FakeInstallation.new(current: FakeRelease.new(Brain::Constants::VERSION))
      storage = @installation.data_dir.join("storage")
      storage.children.each(&:delete)
      Backup::Source.open(ActiveRecord::Base.connection_db_config.database) { it.execute("VACUUM INTO ?", [ storage.join(primary).to_s ]) }
      SQLite3::Database.new(storage.join("queue.sqlite3").to_s) { it.execute("CREATE TABLE jobs (id INTEGER)"); it.execute("INSERT INTO jobs VALUES (1)") }
      mark_as "hoje"
      index "hoje", storage.join(primary)
      { "2026/12/hoje.md" => "de hoje", ".entrada/0a/parte" => "um rascunho" }.each { |path, text| files.join(path).tap { it.dirname.mkpath }.write(text) }
      @installation.data_dir.join("master.key").write("k" * 32)

      @health_machine.data_dir, @health_machine.installed = @installation.data_dir, true
      @before = [ Update.app_dir_source, Backup::Restore.availability, Backup::Restore::Preparation.migrator, Backup::Restore::Preparation.launcher ]
      Update.app_dir_source = -> { @installation.app_dir }
      Backup::Restore.availability = -> { true }
      Backup::Restore::Preparation.migrator = ->(data) { queue_of(data); true }
      Backup::Restore::Preparation.launcher = -> { switch; true }
      choose folder
    end

    teardown do
      Update.app_dir_source, Backup::Restore.availability, Backup::Restore::Preparation.migrator, Backup::Restore::Preparation.launcher = @before
      Backup::Restore::Preparation.database_name = @database_name
      Memory::Sync.store = nil
      @installation.remove
    end
  end

  def primary = Backup::Restore::Preparation.primary
  def data = @installation.data_dir
  def files = data.join("files")
  def restores = data.join("restore")

  def in_person(&) = Current.set(presence: "owner", via: "ui", &)
  def choose(path) = in_person { Preference.current.arrange_backup({ "folder" => path.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }

  OPENINGS = %w[ door_settings extensions sources repositories memory_setups credentials preferences access_tokens devices approvals ].freeze

  # From the page to the end, as the owner asks for it: what is open in this process is what is open in the Brain that leaves.
  def restore(copy)
    write_rows data.join("storage", primary), OPENINGS
    in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) }
    perform_enqueued_jobs
    Backup::Restore.job.read
  end

  def go_back(name = Backup::Restore.kept.first.name)
    write_rows data.join("storage", primary), OPENINGS
    in_person { Backup::Restore.back_to(name, by: Backup::InPerson.now) }
    perform_enqueued_jobs
    Backup::Restore.job.read
  end

  def switch(**)
    clock = 0
    Brain::Updater::Restore::Switcher.new(instance: @installation.launcher, job: Backup::Restore.job, service: @installation.service, rails: @installation.rails,
      up: -> { @installation.up? }, served_version: -> { @installation.served_version }, clock: -> { clock }, sleeper: ->(seconds) { clock += seconds }, up_timeout: 1,
      quiet_timeout: 1, durable: Brain::Updater::Durable.new(darwin: false), **).call
  end

  def queue_of(folder)
    SQLite3::Database.new(folder.join("storage/queue.sqlite3").to_s) { it.execute("CREATE TABLE jobs (id INTEGER)") }
  end

  # Whose Brain a data folder holds: a name written in its database, its files, and how many jobs wait.
  def brain(root = data)
    [ Backup::Source.open(root.join("storage", primary)) { it.get_first_value("SELECT title FROM tasks ORDER BY id LIMIT 1") }, picture(root.join("files")),
      SQLite3::Database.new(root.join("storage/queue.sqlite3").to_s, readonly: true) { |db| break db.get_first_value("SELECT COUNT(*) FROM jobs") } ]
  end

  def mark_as(name, root = data)
    Backup::Source.open(root.join("storage", primary), readonly: false) { it.execute("UPDATE tasks SET title = ? WHERE id = (SELECT MIN(id) FROM tasks)", [ name ]) }
  end

  # The search index's keys, and its text by the row that has it, once SQLite says that the index is sound.
  def index_of(database)
    Backup::Source.open(copy = @workspace.join("indice-#{SecureRandom.hex(4)}.sqlite3").tap { FileUtils.cp(database, it) }, readonly: false) do |db|
      db.execute("INSERT INTO search_records_fts (search_records_fts, rank) VALUES ('integrity-check', 1)")
      [ db.execute("SELECT id, searchable_type, searchable_id FROM search_records ORDER BY id"),
        db.execute("SELECT search_records_fts.code, search_records_fts.title FROM search_records_fts JOIN search_records ON search_records.id = search_records_fts.rowid ORDER BY search_records.id") ]
    end
  ensure
    copy&.delete
  end

  def index(name, database)
    Backup::Source.open(database, readonly: false) do |db|
      db.execute("INSERT INTO search_records (searchable_type, searchable_id) VALUES ('Task', ?)", [ name ])
      db.execute("INSERT INTO search_records_fts (rowid, code, title, content) VALUES (?, ?, ?, '')", [ db.last_insert_row_id, "TASK-#{name.upcase}", name ])
    end
  end

  # What a database says the memory server holds, signature by document; with `held`, says that instead.
  def memory(database, held = nil)
    Backup::Source.open(database, readonly: held.nil?) do |db|
      next db.execute("SELECT document_id, signature FROM memory_documents ORDER BY document_id").to_h if held.nil?

      db.execute("DELETE FROM memory_documents")
      held.each { |id, signature| db.execute("INSERT INTO memory_documents (bank, document_id, signature, state, created_at, updated_at) VALUES ('memory', ?, ?, 'stored', '2026-12-01', '2026-12-01')", [ id, signature ]) }
    end
  end

  # What the Brain that runs now, which is this process's, says the memory server holds.
  def memory_here(held = nil)
    return Memory::Document.told.order(:document_id).pluck(:document_id, :signature).to_h if held.nil?

    Memory::Document.delete_all
    held.each { |document_id, signature| Memory::Document.create!(bank: "memory", document_id:, signature:, state: "stored") }
  end

  def turn_memory_on
    extensions(:hindsight).update!(enabled: true)
    Memory::Sync.store = ActiveSupport::Cache::MemoryStore.new
  end

  # A sync that left nothing to do.
  def in_step
    travel(1.minute)
    Memory::Sync.in_step!
  end

  # What the Brain that starts after a switch does about it.
  def first_start = Backup::SettleRestoreJob.perform_now

  # The agents' rule files as they were, once the block ends.
  def with_the_files_as_they_are
    look = -> { Dir[File.join(Harness::RulesFile.folder(@harness_machine.home), "*")] }
    before = look.call.to_h { [ it, File.binread(it) ] }
    yield
  ensure
    Harness::RulesFile.folder(@harness_machine.home).then { File.chmod(0o700, it) if File.directory?(it) }
    look.call.each { FileUtils.rm_rf(it) unless before.key?(it) && File.file?(it) }
    before.each { |path, content| File.binwrite(path, content) }
  end

  # The app's database in a file, as the block leaves it, which here is then undone: another Brain, with all it did.
  def another_brain(at = @workspace.join("outro-#{SecureRandom.hex(4)}.sqlite3"), &block)
    ApplicationRecord.transaction(requires_new: true) do
      block&.call
      write_brain at
      raise ActiveRecord::Rollback
    end
    at
  end

  def write_brain(at)
    Backup::Source.open(ActiveRecord::Base.connection_db_config.database) { it.execute("VACUUM INTO ?", [ at.to_s ]) }
    Backup::Source.open(at, readonly: false) { |file| file.execute("SELECT name FROM sqlite_schema WHERE type = 'trigger'").flatten.each { file.execute("DROP TRIGGER #{it}") } }
    write_rows at, ActiveRecord::Base.connection.tables.grep_v(/\A(?:schema_migrations|ar_internal_metadata|search_)/)
  end

  # This process's rows, uncommitted ones too, in the place of the file's. In one transaction: the gem holds the whole process while SQLite
  # waits for the disk, and a flush for each row left a system test's server without an answer for 10 s on a busy one.
  def write_rows(at, tables)
    Backup::Source.open(at, readonly: false) do |file|
      file.transaction do
        tables.each do |table|
          file.execute("DELETE FROM #{table}")
          ApplicationRecord.connection.select_all("SELECT * FROM #{table}").each do |row|
            file.execute("INSERT INTO #{table} (#{row.keys.map { "\"#{it}\"" }.join(", ")}) VALUES (#{([ "?" ] * row.size).join(", ")})", row.values)
          end
        end
      end
    end
  end

  # A file's openings in this process's Brain, until the transaction around it is undone.
  def become(file)
    connection = ApplicationRecord.connection
    # An event may name a phone, and its row goes before the file's comes.
    connection.execute("PRAGMA defer_foreign_keys = ON")
    Backup::Source.open(file) do |brain|
      OPENINGS.each do |table|
        connection.execute("DELETE FROM #{table}")
        brain.prepare("SELECT * FROM #{table}") { it.execute.each_hash.to_a }.each do |row|
          connection.raw_connection.execute("INSERT INTO #{table} (#{row.keys.join(", ")}) VALUES (#{([ "?" ] * row.size).join(", ")})", row.values)
        end
      end
    end
  end

  # A restore that went live, whose kept Brain is this file.
  def switched_from(file, id: SecureRandom.hex(6), back: false)
    kept = restores.join("kept-#{id}").tap { it.join("storage").mkpath; it.join("files").mkpath }
    FileUtils.cp(file, kept.join("storage", primary)) if file
    { "id" => id, "status" => "running", "journal" => "current_swapped", "plan" => (back ? { "files_from" => "kept-ab" } : { "copy" => "x" }) }
  end

  # A copy with two documents, from a Brain that says another name.
  def other_copy
    source
    writing { it.execute("UPDATE tasks SET title = 'cópia' WHERE id = (SELECT MIN(id) FROM tasks)") }
    writing { |live| 3.times { add_event(live) } }
    index "cópia", live_path
    add_file("2026/11/ata \u00E9.md", "da cópia")
    add_file("chave-antiga", "com chave de antes")
    make_copy(at: 2.days.ago)
  end

  # The copy changed by somebody who also writes its list again, so only the judging of what it says can tell.
  def forge(copy)
    database = copy.path.join(Backup::Copy::DATABASE)
    list = JSON.parse(copy.path.join("manifest.json").read)
    Backup::Source.open(database, readonly: false) { yield it, list }
    list["entries"].find { it["path"] == Backup::Copy::DATABASE }.merge!("size" => database.size, "sha256" => Digest::SHA256.file(database).hexdigest)
    list["rows"] = Backup::Export.rows(database)
    copy.path.join("manifest.json").write(JSON.generate(list))
    Backup::Copy.new(copy.path)
  end
end

# A Brain that a restore kept, in the scratch installation of Restoring, and every entry of a folder as it is on the disk.
module KeptBrain
  MOMENT = Time.utc(2026, 12, 20, 15, 30)

  def keep_a_brain(id = SecureRandom.hex(6))
    kept = restores.join("kept-#{id}").tap { it.join("storage").mkpath; it.join("files").mkpath }
    write_brain kept.join("storage", primary)
    { "files/ata.md" => "ata", "files/2026/caf\u00E9.md" => "receita", Brain::Updater::Restore::Swap::NOTE => JSON.generate("until" => MOMENT.iso8601(3), "core" => []) }
      .each { |path, text| kept.join(path).tap { it.dirname.mkpath }.write(text) }
    kept
  end

  def id_of(kept) = kept.basename.to_s.delete_prefix("kept-")
  def note(kept) = kept.join(Brain::Updater::Restore::Swap::NOTE)
  def plan_of(kept) = Backup::Restore::LettingGo::Plan.of(kept: kept.is_a?(Pathname) ? kept.basename.to_s : kept)
  def at(moment) = moment.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M")

  # What a process that died leaves: a database in WAL, with rows in its log and none of them in the file.
  def leave_a_log(kept)
    database = kept.join("storage", primary)
    copies = @workspace.join("registro").tap(&:mkpath)
    SQLite3::Database.new(database.to_s) do |db|
      db.execute("PRAGMA journal_mode = WAL")
      db.execute("PRAGMA wal_autocheckpoint = 0")
      yield db
      FileUtils.cp(database.dirname.glob("#{primary}*"), copies)
    end
    FileUtils.rm(database.dirname.glob("#{primary}*"))
    FileUtils.mv(copies.children, database.dirname)
  end

  def everything(root, except: nil)
    root.find.filter_map do |path|
      name = path.relative_path_from(root).to_s
      next if except && path.to_s.start_with?(except.to_s)
      next if name.end_with?(".lock") || name.match?(%r{\Atmp(/|\z)})

      stat = path.lstat
      [ name, stat.ftype, stat.ino, *([ stat.mtime.to_r, stat.size, Digest::SHA256.file(path).hexdigest ] if stat.file?) ]
    end.sort_by(&:first).presence || raise("nothing to compare in #{root}")
  end
end
