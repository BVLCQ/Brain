# That a folder is a Brain a restore kept, whole, and nothing else (P6-05d): asked before the owner is, when he answers, and once
# more under the name it leaves by. It only looks: no file is opened but the database, by SQLite, as it lies, so what it judges is
# the same after it.
class Backup::Restore::LettingGo::Proof
  # What a database of Brain's has, whatever its version.
  TABLES = %w[ events preferences profiles schema_migrations ].freeze

  attr_reader :folder

  def initialize(folder)
    @folder = folder
  end

  # Raises Backup::Restore::Refused with why it is not one, or answers true. What the folder has is read here, once, so `seal`,
  # `files` and `bytes` go on saying it after the folder leaves its name.
  def judge
    refuse :kept_looked_at if Brain::Updater::Restore::Job.refused_ids(folder.dirname).any?
    refuse :kept_gone unless [ folder.dirname, *places ].all? { real_folder?(it) }
    refuse :kept_not_brains unless brains?
    refuse :kept_in_use if in_use? || another_disk?
    true
  end

  # What tells it from any other, and from itself changed: every entry in it by its path, kind, size, date and place on the disk.
  def seal
    @seal ||= Digest::SHA256.hexdigest(entries.map { |entry| entry.join("\0") }.sort.join("\n"))
  end

  def files = sizes.size
  def bytes = sizes.sum

  # Of each file, or link, in it.
  def sizes = entries.reject { directory?(it) }.map { it[2] }

  def database = folder.join("storage", Backup::Restore::Preparation.primary)

  # What is in it to be compared with today's: neither folders, nor the switch's note, nor the databases, of which the comparison
  # reads the owner's, and the gate names the others (the queue, the cache and the live updates).
  def contents
    databases = ActiveRecord::Base.configurations.configs_for(env_name: Rails.env).map { File.basename(it.database.to_s) } | [ database.basename.to_s ]
    beside = /\A\/(?:#{Brain::Updater::Restore::Swap::NOTE}|storage\/(?:#{Regexp.union(databases)})(?:-[a-z]+)?)\z/n
    entries.reject { directory?(it) || it.first.match?(beside) }
  end

  # The folders that do not say what is in them.
  def closed = entries.select { directory?(it) }.map { "#{folder}#{it.first.dup.force_encoding(Encoding::UTF_8)}" }.reject { File.readable?(it) && File.executable?(it) }

  # Whether SQLite left something beside the database, which nobody reads as it lies: what is in there may be more than is said.
  def unread_beside?
    database.dirname.children.any? { it != database && it.basename.to_s.start_with?(database.basename.to_s) && it.lstat.size.positive? }
  end

  private
    def places = [ folder, *Brain::Updater::Restore::Swap::PLACES.map { folder.join(it) } ]

    # The switch's note, or a database with Brain's own tables.
    def brains?
      database.lstat.file? && (Backup::Restore::FromKept.new(folder).moment || tables_of_brain?)
    rescue SystemCallError
      false
    end

    def tables_of_brain?
      Backup::Source.open(database, as_it_lies: true) { (TABLES - it.execute("SELECT name FROM sqlite_schema WHERE type = 'table'").flatten).empty? }
    rescue SQLite3::Exception
      false
    end

    # By where each folder is on the disk, never by how its path is spelled.
    def in_use?
      live = Pathname(ActiveRecord::Base.connection_db_config.database).expand_path(Rails.root)
      data = Backup::Restore.data_dir
      ours = [ live, live.dirname, data, *Brain::Updater::Restore::Swap::PLACES.map { data.join(it) }, Backup::Folder.current.path ]
      (ours.filter_map { place_of(it) } & entries.map { it.last(2) }).any?
    end

    def another_disk? = entries.select { directory?(it) }.map(&:last).uniq.many?

    def entries
      @entries ||= Find.find(folder.to_s).filter_map do |path|
        stat = File.lstat(path)
        kept = stat.directory? ? [ 0, 0 ] : [ stat.size, stat.mtime.to_i * 1_000_000_000 + stat.mtime.nsec ]
        [ path.delete_prefix(folder.to_s).b, stat.ftype, *kept, stat.ino, stat.dev ]
      rescue Errno::ENOENT, Errno::EACCES # Gone since, or in a folder that opens nothing of what it lists (`closed`).
        nil
      end
    end

    def directory?(entry) = entry[1] == "directory"

    def place_of(path)
      path.stat.then { [ it.ino, it.dev ] }
    rescue SystemCallError
      nil
    end

    def real_folder?(path)
      path.lstat.directory?
    rescue SystemCallError
      false
    end

    def refuse(reason) = raise(Backup::Restore::Refused, reason)
end
