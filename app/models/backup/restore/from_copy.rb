# A copy of the owner's folder, as a restore reads it. It is trusted no further than it is checked: a folder a cloud syncs may
# hold a copy somebody changed, manifest and all. So its list may name nothing outside the copy (Backup::Copy#manifest), the
# rows of its database may name no file outside the store, both have to name the same files, and each byte is checked once
# more on its way into the new folder. Whatever does not match is refused, never followed. The copy itself is only ever read.
class Backup::Restore::FromCopy < Backup::Restore::Origin
  CHUNK = 1.megabyte

  attr_reader :copy

  def self.find(name)
    copy = (shelf = Backup::Shelf.new).find(name.to_s)
    raise Brain::Error::Validation.new(shelf.folder.problem, field: "name") if copy.nil? && shelf.folder.problem
    raise Brain::Error::Validation.new(I18n.t("restores.refusals.copy_gone"), field: "name") unless copy&.ok?

    new(copy)
  end

  def initialize(copy, services: ActiveStorage::Blob.services)
    @copy, @services = copy, services
  end

  def moment = copy.moment
  def plan = { "copy" => copy.name, "at" => local(copy.moment) }

  def check
    refuse :copy_gone unless copy.path.directory? && !copy.path.symlink?

    copy.verify
    @list = copy.manifest
    judge_database(database)
    judge_files
  rescue Backup::Refused => refused
    refuse :copy_damaged, "#{refused.reason} #{refused.details[:what]}"
  rescue SQLite3::CorruptException, SQLite3::NotADatabaseException, SQLite3::SQLException => error
    refuse :copy_damaged, error.class.name
  end

  # And its triggers, which act by themselves on the owner's rows: those on the Core's tables are this version's, one for one.
  # An extension's, on its own tables, do nothing while it is not here.
  def arrived?(database)
    super.tap { refuse :copy_rules if it && Backup::Restore::Rules.of(database) != Backup::Restore::Rules.known }
  end

  # What the new folder takes.
  def bytes = (files + package_files).sum { it["size"] } + database.size * DATABASE_ROOM

  # Its packages that are not in this computer's folder.
  def brought = Backup::Restore::Packages.missing(copy.packages.to_a)

  def write_packages(folder, names)
    package_files.each do |entry|
      _, name, path = entry["path"].split("/", 3)
      take(entry, folder.join(name, path), mode: 0o600) if names.include?(name)
    end
  end

  def write(storage:, files:, primary:)
    take(entry_of(Backup::Copy::DATABASE), storage.join(primary), mode: 0o600)
    files.mkpath(mode: 0o700)
    self.files.each do |entry|
      take(entry, files.join(entry["path"].delete_prefix("#{Backup::Copy::FILES}/")), mode: 0o644)
    end
  end

  private
    def database = copy.path.join(Backup::Copy::DATABASE)
    # The Core's versions its list has. A list from before they were written down goes by the version that wrote it.
    def core
      list = copy.manifest.to_h
      list["core"] || (self.class.schema_of(database).to_a if later_version?(list["brain"]))
    end

    def later_version?(version) = Gem::Version.correct?(version.to_s) && Gem::Version.new(version.to_s) > Gem::Version.new(Brain::Constants::VERSION)
    def entry_of(path) = @list["entries"].find { it["path"] == path }
    def files = under(Backup::Copy::FILES)
    def package_files = under(Backup::Copy::PACKAGES)
    def under(folder) = @list["entries"].select { it["path"].start_with?("#{folder}/") }

    # The files of the list are the files the rows name, one for one, but for those Brain had already lost when it copied, and a
    # note's versions before that he had deleted.
    def judge_files
      named = rows.to_h { |blob| [ "#{Backup::Copy::FILES}/#{place_of(blob)}", blob["key"] ] }
      listed = files.map { it["path"] }
      refuse :copy_hostile, "files no row names" if (listed - named.keys).any?
      refuse :copy_hostile, "rows with no file" if (named.except(*listed).values - @list["missing"] - @list["let_go"].to_a).any?
    end

    def rows
      Backup::Source.open(database) { |copy| copy.prepare("SELECT id, key, service_name FROM active_storage_blobs ORDER BY id") { it.execute.each_hash.to_a } }
    end

    # Where Brain would keep the row's file, under the files folder. Active Storage folds a key into folders by its first
    # letters, so what is judged is the place, not the key alone: `..x` is a key with no slash in it that leaves the folder.
    # The place comes cleaned, so a way out of the folder can only be at its start, and starts with a dot, as the name of
    # Brain's own corner there does: neither is a document's.
    def place_of(blob)
      key = blob["key"]
      place = Backup::Source.new(services: @services).relative_path_of(blob) if key.is_a?(String) && key.valid_encoding? && key.exclude?("\0") && @services.fetch(blob["service_name"]) { nil }
      parts = place.to_s.split("/", -1)
      refuse :copy_hostile, "row #{blob["id"]} names a file outside the store" if parts.empty? || parts.first.start_with?(".")

      place
    rescue ActiveStorage::Error, ArgumentError
      refuse :copy_hostile, "row #{blob["id"]} names a file outside the store"
    end

    # One file into the new folder, never through a link and never over another, with its digest taken from the bytes that
    # were written.
    def take(entry, to, mode:)
      digest, size = Digest::SHA256.new, 0
      to.dirname.mkpath(mode: 0o700)
      File.open(copy.path.join(entry["path"]), File::RDONLY | File::NOFOLLOW) do |from|
        File.open(to, File::WRONLY | File::CREAT | File::EXCL, mode) do |target|
          from.binmode && target.binmode
          while (chunk = from.read(CHUNK))
            digest << chunk
            size += target.write(chunk)
          end
        end
      end
      refuse :copy_damaged, "it changed while it was read" unless digest.hexdigest == entry["sha256"] && size == entry["size"]
    rescue Errno::ENOENT, Errno::ELOOP, Errno::EEXIST
      refuse :copy_damaged, "it changed while it was read"
    end
end
