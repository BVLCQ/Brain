# A live database and file store of the test's own, with synthetic rows, and a folder for the copies: what Backup::Work copies
# in the tests that need a writer beside it, a kill or a disk that fails. The schema is the app's, taken from the test
# database by SQLite; nothing here is the owner's.
module BackupWorkspace
  extend ActiveSupport::Concern

  included do
    setup { @workspace = Pathname(Dir.mktmpdir("brain-backup-")).realpath }
    teardown { FileUtils.rm_rf(@workspace) if @workspace }
    setup { Backup::Work.patience = [ 0 ] }
    teardown { Backup::Work.patience = [ 0.5, 1.5 ] }
  end

  # A disk that fails: a flush or a rename that raises, or runs what the test wants first.
  class FaultyDisk < Brain::Updater::Durable
    attr_accessor :before_rename, :after_rename, :before_tree

    def rename(from, to)
      before_rename&.call(from, to)
      super.tap { after_rename&.call(from, to) }
    end

    def tree(path)
      before_tree&.call(path)
      super
    end
  end

  def live_path = @workspace.join("vivo/brain.sqlite3")
  def store_path = @workspace.join("vivo/arquivos")

  def folder
    @folder ||= @workspace.join("copias").tap(&:mkpath).then { Backup::Folder.new(it) }
  end

  def source
    @source ||= begin
      live_path.dirname.mkpath
      store_path.mkpath
      Backup::Source.open(ActiveRecord::Base.connection_db_config.database) { it.execute("VACUUM INTO ?", [ live_path.to_s ]) }
      writing do |live|
        live.journal_mode = "wal"
        # The fixtures' files are in the app's own store, not in this one.
        %w[ active_storage_attachments active_storage_blobs ].each { live.execute("DELETE FROM #{it}") }
      end
      Backup::Source.new(database: live_path, services: { "test" => store })
    end
  end

  def writing(&) = Backup::Source.open(live_path, readonly: false, &)

  def add_event(database, action = "teste", particulars: {})
    now = Time.current.utc.strftime("%Y-%m-%d %H:%M:%S.%6N")
    columns = { "action" => action, "presence" => "owner", "created_at" => now, "particulars" => particulars.to_json }
    required = database.table_info("events").select { it["notnull"] == 1 && it["dflt_value"].nil? && it["name"] != "id" }.map { it["name"] }
    required.each { |name| columns[name] ||= name.end_with?("_at") ? now : (name.end_with?("_id") ? 1 : "x") }
    columns = columns.slice(*database.table_info("events").map { it["name"] })
    database.execute("INSERT INTO events (#{columns.keys.join(", ")}) VALUES (#{([ "?" ] * columns.size).join(", ")})", columns.values)
  end

  # A note edited in Brain, as Original::NoteEditable leaves it: the original points at the new file, and the event names both. By their keys.
  def add_edit(before, after)
    writing do |live|
      ids = live.execute("SELECT key, id FROM active_storage_blobs").to_h
      add_event(live, "original_note_edited", particulars: { before: { file: ids[before] }, after: { file: ids[after] } })
      live.execute("INSERT INTO active_storage_attachments (name, record_type, record_id, blob_id, created_at) VALUES ('file', 'Original', ?, ?, '2026-12-18')", [ ids[after], ids[after] ])
    end
  end

  # A stored file with its row, as Active Storage leaves them. `bytes: nil` leaves the row with no file.
  def add_file(key, bytes = "conteúdo de #{key}", database: nil, size: nil, created_at: 1.day.ago)
    body = bytes || "nada"
    row = [ key, key, "test", size || body.bytesize, Digest::MD5.base64digest(body), created_at.utc.strftime("%Y-%m-%d %H:%M:%S.%6N") ]
    sql = "INSERT INTO active_storage_blobs (key, filename, service_name, byte_size, checksum, created_at, metadata) VALUES (?, ?, ?, ?, ?, ?, '{}')"
    if bytes
      stored_path(key).dirname.mkpath
      stored_path(key).binwrite(bytes)
    end
    database ? database.execute(sql, row) : writing { it.execute(sql, row) }
  end

  # The app's own service, so the files lie as an owner's do (P-05).
  def store = @store ||= ActiveStorage::Service.configure(:test, { test: { service: "BrowsableDisk", root: store_path.to_s } })

  def stored_path(key) = Pathname(store.path_for(key))

  def work(token: "ab" * 8, why: Backup::ASKED, durable: Brain::Updater::Durable.new, clock: -> { Time.current }, **)
    Backup::Work.new(folder:, token:, why:, source:, durable:, clock:)
  end

  def make_copy(at: Time.current, token: SecureRandom.hex(8))
    work(token:, clock: -> { at }).shelve
  end

  def shelf = Backup::Shelf.new(folder, source:)

  # Every file under the folder with its digest, so "nothing changed" is said byte for byte.
  def picture(path = folder.path)
    path.find.select { it.lstat.file? }.to_h { [ it.relative_path_from(path).to_s, Digest::SHA256.file(it).hexdigest ] }
  end
end
