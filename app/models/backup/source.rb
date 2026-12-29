# What a copy is made from: the live primary database, read on the `sqlite3` gem's connections alone and never as a file
# (ADR-0001's amendments, issue #89), and the files Active Storage keeps. A test hands it a database of its own.
class Backup::Source
  AS_IT_LIES = SQLite3::Constants::Open::READONLY | SQLite3::Constants::Open::URI

  # Opens a database for the block on the gem's connection. `as_it_lies` is for one that nobody else has open and that has to be
  # the same after it: SQLite then makes no file beside it, and reads none that is there.
  def self.open(path, readonly: true, as_it_lies: false)
    database = as_it_lies ? SQLite3::Database.new("file:#{ERB::Util.url_encode(path.to_s)}?immutable=1", flags: AS_IT_LIES) : SQLite3::Database.new(path.to_s, readonly:)
    database.busy_timeout = 5_000
    yield database
  ensure
    database&.close
  end

  # The files a quick note had before he edited it, or before he undid the edit (Original::NoteEditable), that nothing points at now, in
  # this database. A copy takes them like any other, but they are no document of Brain's: one he deletes from the folder is not missing
  # (its Desfazer refuses in words). A file nothing points at for any other reason is not one of these, and is told as ever.
  def self.earlier_versions(database)
    database.execute(<<~SQL).flatten.to_set
      SELECT id FROM active_storage_blobs WHERE id NOT IN (SELECT blob_id FROM active_storage_attachments) AND id IN (
        SELECT json_extract(particulars, '$.before.file') FROM events WHERE action = 'original_note_edited'
        UNION SELECT json_extract(particulars, '$.after.file') FROM events WHERE action = 'original_note_edited')
    SQL
  end

  attr_reader :database

  def initialize(database: ActiveRecord::Base.connection_db_config.database, services: ActiveStorage::Blob.services)
    @database, @services = Pathname(database).expand_path(Rails.root), services
  end

  # The database as it is at one moment, written whole by SQLite into `target`, a new file. Answers the history as it stood
  # just before: every event is there to stay (nothing deletes one), so the copy has at least those.
  def snapshot(target)
    self.class.open(database) do |live|
      count, last = live.get_first_row("SELECT COUNT(*), COALESCE(MAX(id), 0) FROM events")
      live.execute("VACUUM INTO ?", [ target.to_s ])
      { "count" => count, "last" => last }
    end
  end

  # Whether the live database still names this file: a row gone, or one that names another place, says the file left on
  # purpose since the snapshot was taken.
  def names?(blob)
    now(blob) == blob.slice("key", "service_name")
  end

  # Where the live database says this file is now, or nil when its row is gone.
  def now(blob)
    row = self.class.open(database) { it.get_first_row("SELECT key, service_name FROM active_storage_blobs WHERE id = ?", [ blob["id"] ]) }
    { "key" => row.first, "service_name" => row.last } if row
  end

  # The documents Brain should have today: the files its rows name, each with its place under the files folder, but for a note's
  # versions before.
  def documents
    rows, earlier = self.class.open(database) do |live|
      [ live.prepare("SELECT id, key, service_name, byte_size, checksum FROM active_storage_blobs ORDER BY id") { it.execute.each_hash.to_a }, self.class.earlier_versions(live) ]
    end
    rows.reject { earlier.include?(it["id"]) }.each { it["path"] = relative_path_of(it) }
  end

  # Whether a document is in Brain now as its row says it is, by its bytes.
  def whole?(document)
    path = path_of(document)
    !!path && path.size == document["byte_size"] && (document["checksum"].nil? || Digest::MD5.file(path).base64digest == document["checksum"])
  rescue SystemCallError
    false
  end

  # Where a stored file is, or nil when its service is unknown, its key leaves the folder, or a link stands in its place:
  # Brain never copies what a link points at.
  def path_of(blob)
    service = @services.fetch(blob["service_name"]) { return }
    root, path = Pathname(service.root), Pathname(service.path_for(blob["key"]))
    path if path.lstat.file? && path.realpath.to_s.start_with?("#{root.realpath}/")
  rescue SystemCallError, ActiveStorage::Error
    nil
  end

  # A stored file's place under the files folder, which the copy keeps.
  def relative_path_of(blob)
    service = @services.fetch(blob["service_name"]) { return blob["key"] }
    Pathname(service.path_for(blob["key"])).relative_path_from(service.root).to_s
  end

  # About how much a copy takes: the database twice (its history goes as text too) and the files its rows name.
  def bytes
    files = self.class.open(database) { it.get_first_value("SELECT COALESCE(SUM(byte_size), 0) FROM active_storage_blobs") }
    database.size * 2 + files
  end
end
