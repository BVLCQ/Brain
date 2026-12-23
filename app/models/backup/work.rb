# One copy being made (spec/06 §6). It is built beside its place, in a folder whose name no copy has
# (`.brain-backup-parcial-<mark>-<token>`), stage by stage, and becomes `brain-backup-<date>-<time>` by one rename after it
# was read back whole. So a kill, a power cut or a full disk at any point leaves the older copies as they were and nothing
# that looks like a new one.
#
# Each stage writes what it did in `progress.json`, flushed, beside the copy and never inside it. `through` runs the stages
# still missing up to one, in order: a run taken up after a crash goes on from the last one that ended, and one whose
# leftovers are gone makes them again. A stage that fails takes the leftovers with it, so a full disk is given back.
#
# The database is taken first, and the files are exactly those its rows name. A file added meanwhile is not in the copy,
# and neither is its row. One deleted or moved meanwhile makes Brain take the database again, so the copy is always one
# moment: the last snapshot's.
class Backup::Work
  STAGES = %w[ database files events settings manifest check ].freeze
  PARTIAL, LEAVING = ".brain-backup-parcial", ".brain-backup-saindo"
  # How many times a file that left makes Brain take the database again; past them the copy names it as missing.
  SNAPSHOTS = 3
  # Room left on the disk beyond what a copy takes.
  MARGIN = 100.megabytes
  CHUNK = 1.megabyte

  # A document's row is committed before its bytes are written, so one added this lately may still be on its way: Brain
  # waits these seconds and looks again.
  JUST_ADDED = 10.minutes
  class_attribute :patience, default: [ 0.5, 1.5 ]

  attr_reader :folder

  def initialize(folder:, token:, why:, source: Backup::Source.new, durable: Brain::Updater::Durable.new, clock: -> { Time.current })
    raise ArgumentError, "a copy's token is hexadecimal" unless token.to_s.match?(/\A\h{8,64}\z/)

    @folder, @token, @why, @source, @durable, @clock = folder, token, why, source, durable, clock
  end

  # Runs what is missing up to `stage`, and answers what the stages wrote. Nothing to do once the copy is in its place.
  def through(stage)
    unless shelved
      STAGES.take(STAGES.index(stage.to_s) + 1).each { |name| run(name) unless progress.key?(name) }
    end
    progress
  end

  # Puts the checked copy in its place, by one rename flushed with its folder. Answers the copy.
  def shelve
    shelved || begin
      through(:check)
      @durable.rename(place, free_name)
      discard
      shelved || raise(Backup::Refused.new(:check_failed, what: "not found in its place"))
    end
  end

  # What this copy left half made goes away.
  def discard
    @progress = nil
    FileUtils.rm_rf(partial) if partial.directory? && !partial.symlink?
  end

  def partial = folder.path.join("#{PARTIAL}-#{Backup.mark.first(8)}-#{@token}")

  # The copy as it will be, whole, when it takes its name.
  def place = partial.join("copia")

  private
    def run(stage)
      result = send(stage)
      record(stage, result)
    rescue StandardError
      give_back
      raise
    end

    # The leftovers' room is given back, and what went wrong stays what the caller hears.
    def give_back
      discard
    rescue SystemCallError => error
      Rails.error.report(error, handled: true)
    end

    def database
      discard
      refuse_without_room
      partial.mkdir(0o700)
      place.mkdir(0o700)
      snapshot
    end

    def refuse_without_room
      needed, free = @source.bytes + MARGIN, folder.free_bytes
      raise Backup::Refused.new(:no_room, needed: size(needed), free: size(free)) if free && free < needed
    end

    # The database at this moment. It counts only once it opens, SQLite finds nothing wrong in it, and it holds the history
    # that was there before it.
    def snapshot
      moment, target = @clock.call.utc.iso8601(3), place.join(Backup::Copy::DATABASE)
      target.delete if target.exist?
      before = @source.snapshot(target)
      target.chmod(0o600)
      Backup::Copy.check_database(target)
      now = Backup::Copy.history(target)
      raise Backup::Refused.new(:check_failed, what: "older than the history") if now["count"] < before["count"] || now["last"] < before["last"]

      { "moment" => moment, "events" => now }
    end

    def files
      report = nil
      SNAPSHOTS.times do |round|
        last = round == SNAPSHOTS - 1
        report = copy_files(last:)
        break if report

        # Forgotten before it is replaced: a kill in between starts over, never from half a database.
        forget "database"
        record "database", snapshot
      end
      report
    end

    # Copies every file the snapshot names. Answers what went in, or nil when one left meanwhile and there is another round.
    def copy_files(last:)
      FileUtils.rm_rf(place.join(Backup::Copy::FILES))
      report = { "entries" => [], "missing" => [], "changed" => [] }

      blobs.each do |blob|
        entry = copy_file(blob)
        if entry && entry.delete("whole")
          report["entries"] << entry
        elsif !last && !@source.names?(blob)
          return nil
        elsif entry
          report["entries"] << entry
          report["changed"] << blob["key"]
        else
          report["missing"] << blob["key"]
        end
      end

      report
    end

    def blobs
      Backup::Source.open(place.join(Backup::Copy::DATABASE)) do |copy|
        copy.prepare("SELECT id, key, service_name, byte_size, checksum, created_at FROM active_storage_blobs ORDER BY id") { it.execute.each_hash.to_a }
      end
    end

    # One file, as its row says it is; one just added may still be on its way, so it is looked at again. Answers nil when
    # there is none.
    def copy_file(blob)
      entry = copy_once(blob)
      waits = just_added?(blob) ? patience : []

      waits.each do |pause|
        break if entry && entry["whole"]

        sleep pause
        entry = copy_once(blob)
      end
      entry
    end

    def just_added?(blob)
      @clock.call - Time.find_zone("UTC").parse(blob["created_at"]) < JUST_ADDED
    end

    def copy_once(blob)
      return unless (from = @source.path_of(blob))

      relative = File.join(Backup::Copy::FILES, @source.relative_path_of(blob))
      to = place.join(relative)
      to.dirname.mkpath(mode: 0o700)
      to.delete if to.exist?
      sha256, md5, size = write_copy(from, to)

      { "path" => relative, "size" => size, "sha256" => sha256, "whole" => size == blob["byte_size"] && (blob["checksum"].nil? || md5 == blob["checksum"]) }
    rescue Errno::ENOENT, Errno::ELOOP
      raise unless place.directory?
      nil
    end

    # Reads once, and writes and digests what was read, so the digest is of the very bytes that went out.
    def write_copy(from, to)
      sha256, md5, size = Digest::SHA256.new, Digest::MD5.new, 0

      File.open(from, File::RDONLY | File::NOFOLLOW) do |input|
        input.binmode
        File.open(to, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |output|
          output.binmode
          while (chunk = input.read(CHUNK))
            output.write(chunk)
            sha256 << chunk
            md5 << chunk
            size += chunk.bytesize
          end
        end
      end

      [ sha256.hexdigest, md5.base64digest, size ]
    end

    def events
      target = fresh(Backup::Copy::EVENTS)
      Backup::Export.events(place.join(Backup::Copy::DATABASE), target)
      entry(Backup::Copy::EVENTS)
    end

    def settings
      target = fresh(Backup::Copy::SETTINGS)
      Backup::Export.settings(place.join(Backup::Copy::DATABASE), target)
      entry(Backup::Copy::SETTINGS)
    end

    # The list of what the copy is, written last, once everything it names is on the disk and not in a cache.
    def manifest
      fresh(Backup::Copy::MANIFEST)
      @durable.tree(place)
      database, files = progress.values_at("database", "files")
      entries = [ entry(Backup::Copy::DATABASE), progress["events"], progress["settings"], *files["entries"] ]

      write_flushed(place.join(Backup::Copy::MANIFEST), JSON.pretty_generate(
        "format" => Backup::Copy::FORMAT, "mark" => Backup.mark, "token" => @token, "why" => @why, "moment" => database["moment"],
        "brain" => Brain::Constants::VERSION, "schema" => Backup::Copy.schema(place.join(Backup::Copy::DATABASE)),
        "events" => database["events"], "rows" => Backup::Export.rows(place.join(Backup::Copy::DATABASE)),
        "missing" => files["missing"], "changed" => files["changed"], "bytes" => entries.sum { it["size"] }, "entries" => entries))
      { "files" => files["entries"].size }
    end

    # The copy, read back from the disk against its own list before anyone hears of it.
    def check
      Backup::Copy.new(place).verify
      { "at" => @clock.call.utc.iso8601 }
    end

    def fresh(name)
      place.join(name).tap { it.delete if it.exist? }
    end

    def entry(name)
      path = place.join(name)
      { "path" => name, "size" => path.size, "sha256" => Digest::SHA256.file(path).hexdigest }
    end

    # The copy this work already put in its place, found by its token.
    def shelved
      @shelved ||= Backup::Shelf.new(folder).copies.find { it.own? && it.token == @token }
    end

    def free_name
      base = "brain-backup-#{Time.iso8601(progress.dig("database", "moment")).in_time_zone(Current.zone).strftime("%Y-%m-%d-%H%M%S")}"
      names = [ base, *(2..99).map { "#{base}-#{it}" } ].map { folder.path.join(it) }
      names.find { !it.exist? && !it.symlink? } or raise Backup::Refused.new(:check_failed, what: "no free name")
    end

    def progress
      @progress ||= read_progress
    end

    def read_progress
      JSON.parse(progress_file.read)
    rescue SystemCallError, JSON::ParserError
      {}
    end

    def record(stage, result)
      write_flushed(progress_file, JSON.generate(progress.merge(stage => result)))
      @progress = nil
    end

    def forget(stage)
      write_flushed(progress_file, JSON.generate(progress.except(stage)))
      @progress = nil
    end

    def progress_file = partial.join("progress.json")

    # Written beside, flushed, and renamed over the last one, so a kill leaves the one before or the new one.
    def write_flushed(path, text)
      draft = path.sub_ext(".novo")
      File.open(draft, File::WRONLY | File::CREAT | File::TRUNC, 0o600) do |file|
        file.write(text)
        file.flush
        @durable.sync(file)
      end
      @durable.rename(draft, path)
    end

    def size(bytes) = ActiveSupport::NumberHelper.number_to_human_size(bytes, locale: :"pt-BR")
end
