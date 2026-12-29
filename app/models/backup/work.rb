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
  STAGES = %w[ database files events settings packages manifest check ].freeze
  PARTIAL, LEAVING = ".brain-backup-parcial", ".brain-backup-saindo"
  # What is in the folder of a copy half made, and in one that lost its list.
  HALF_MADE = [ "copia", "progress.json", "progress.novo", Backup::Copy::DATABASE, Backup::Copy::EVENTS, Backup::Copy::SETTINGS,
    Backup::Copy::FILES, Backup::Copy::PACKAGES ].freeze
  # How many times a file that left makes Brain take the database again; past them the copy names it as missing.
  SNAPSHOTS = 3
  # Room left on the disk beyond what a copy takes.
  MARGIN = 100.megabytes
  CHUNK = 1.megabyte

  # A document's row is committed before its bytes are written, so one added this lately may still be on its way: Brain
  # waits these seconds and looks again.
  JUST_ADDED = 10.minutes
  class_attribute :patience, default: [ 0.5, 1.5 ]
  # How many times a file that keeps moving is followed to where its row says it is.
  FOLLOWS = 50

  attr_reader :folder

  # This process, as a check remembers who made it: a pid may be another process's by now.
  def self.here
    @here = [ Process.pid, SecureRandom.hex(8) ] unless @here&.first == Process.pid
    @here.join("-")
  end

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

  # Puts the checked copy in its place, by one rename flushed with its folder. A check another process made says nothing of
  # the disk now (a run taken up after a crash, hours later), so the copy is read back again. Answers the copy.
  def shelve
    shelved || begin
      through(:check)
      unless progress.dig("check", "by") == self.class.here
        forget "check"
        through(:check)
      end
      @read_back = true
      @durable.rename(place, shelf.free_place(Time.iso8601(progress.dig("database", "moment"))))
      give_back
      shelved || raise(Backup::Refused.new(:check_failed, what: "not found in its place"))
    end
  end

  # Whether this process read the copy back while making it, and not one that was cut before it was shelved.
  def read_back? = !!@read_back

  # The names the owner knows these stored files by, as the copy's own database has them, the first few.
  def names_of(keys)
    Backup::Source.open(place.join(Backup::Copy::DATABASE)) do |copy|
      keys.first(Backup::NAMED).filter_map { |key| copy.get_first_value("SELECT filename FROM active_storage_blobs WHERE key = ?", [ key ]) }
    end
  end

  # What this copy left half made goes away. What the disk does not let go stays under another name, for the next sweep.
  def discard
    @progress = nil
    shelf.discard(partial) if partial.directory? && !partial.symlink?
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
    # On the last one a file that moved is followed to where its row says it is now, and kept under the snapshot's name: a
    # document Brain still has is never left out. Brain waits once for all the files it did not find whole, never once for each.
    def copy_files(last:)
      raise Errno::EIO if place.join(Backup::Copy::FILES).exist? && Backup::Eraser.new(place.join(Backup::Copy::FILES)).call.positive?
      report = { "entries" => [], "missing" => [], "changed" => [], "let_go" => [] }
      wanting = []

      blobs.each do |blob|
        next if copied_whole?(blob, report)
        return nil unless last || @source.names?(blob)

        wanting << blob
      end

      # A move changes the file's place and its row one after the other: a look a moment later sees both. A file just added
      # may take longer.
      (wanting.any? { just_added?(it) } ? patience : patience.take(1)).each do |pause|
        break if wanting.empty?

        sleep pause
        wanting = wanting.reject { copied_whole?(it, report) }
      end
      return nil unless last || wanting.all? { @source.names?(it) }

      follow(wanting, report)
      report
    end

    def copied_whole?(blob, report)
      entry = copy_once(blob)
      report["entries"] << entry.except("whole") if entry && entry["whole"]
    end

    # Each file from wherever its live row says it is, until it is read whole or it stops moving, which says it is missing or
    # changed. One that never stops is no copy rather than a copy without it.
    def follow(wanting, report)
      seen = {}
      earlier = wanting.any? ? Backup::Source.open(place.join(Backup::Copy::DATABASE)) { Backup::Source.earlier_versions(it) } : Set.new
      FOLLOWS.times do |look|
        sleep patience.first if look.positive? && wanting.any?

        wanting = wanting.reject do |blob|
          now = @source.now(blob)
          entry = copy_once(blob, from: now)
          whole = entry && entry["whole"]
          settled = whole || now.nil? || seen[blob["id"]] == now
          seen[blob["id"]] = now
          next unless settled

          report["entries"] << entry.except("whole") if entry
          report[loss_of(entry, earlier: earlier.include?(blob["id"]))]&.push(blob["key"]) unless whole
          true
        end
        return if wanting.empty?
      end
      raise Backup::Refused, :files_moving
    end

    # Which list of the copy a file that did not go in whole is on, or nil for none. A note's version before is no document of his: gone, it is on a list of
    # its own, which a restore reads and nobody is told of, and changed by hand it is on none.
    def loss_of(entry, earlier:)
      if earlier then ("let_go" unless entry)
      else entry ? "changed" : "missing"
      end
    end

    def blobs
      Backup::Source.open(place.join(Backup::Copy::DATABASE)) do |copy|
        copy.prepare("SELECT id, key, service_name, byte_size, checksum, created_at FROM active_storage_blobs ORDER BY id") { it.execute.each_hash.to_a }
      end
    end

    def just_added?(blob)
      @clock.call - Time.find_zone("UTC").parse(blob["created_at"]) < JUST_ADDED
    end

    # One look at one file: what was copied, and whether it is as its row says; nil when there is none. What an earlier look
    # wrote goes first.
    def copy_once(blob, from: blob)
      relative = File.join(Backup::Copy::FILES, @source.relative_path_of(blob))
      to = place.join(relative)
      Backup::Eraser.delete(to) if to.exist?
      return unless from && (from = @source.path_of(from))

      to.dirname.mkpath(mode: 0o700)
      sha256, md5, size = write_copy(from, to)

      { "id" => blob["id"], "path" => relative, "size" => size, "sha256" => sha256, "md5" => md5, "whole" => size == blob["byte_size"] && (blob["checksum"].nil? || md5 == blob["checksum"]) }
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

    # The declarative extensions' packages, from the very texts that were read and never from the files again.
    def packages
      raise Errno::EIO if place.join(Backup::Copy::PACKAGES).exist? && Backup::Eraser.new(place.join(Backup::Copy::PACKAGES)).call.positive?
      report = { "names" => [], "left" => [], "entries" => [] }

      Backup::Packages.each do |name, texts|
        report[texts ? "names" : "left"] << name
        texts&.each do |path, text|
          relative = File.join(Backup::Copy::PACKAGES, name, path)
          place.join(relative).dirname.mkpath(mode: 0o700)
          File.open(place.join(relative), File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.binmode.write(text) }
          report["entries"] << entry(relative)
        end
      end
      report
    end

    # The list of what the copy is, written last, once everything it names is on the disk and not in a cache.
    def manifest
      fresh(Backup::Copy::MANIFEST)
      @durable.tree(place)
      database, files, packages = progress.values_at("database", "files", "packages")
      entries = [ entry(Backup::Copy::DATABASE), progress["events"], progress["settings"], *packages["entries"], *files["entries"] ]

      write_flushed(place.join(Backup::Copy::MANIFEST), JSON.pretty_generate(
        "format" => packages["names"].any? ? Backup::Copy::WITH_PACKAGES : Backup::Copy::FORMAT, "mark" => Backup.mark, "token" => @token, "why" => @why, "moment" => database["moment"],
        "brain" => Brain::Constants::VERSION, "schema" => Backup::Copy.schema(place.join(Backup::Copy::DATABASE)), "core" => Backup::Copy.core(place.join(Backup::Copy::DATABASE)),
        "events" => database["events"], "rows" => Backup::Export.rows(place.join(Backup::Copy::DATABASE)),
        "packages" => packages["names"], "packages_left" => packages["left"], "missing" => files["missing"], "changed" => files["changed"], "let_go" => files["let_go"].to_a, "bytes" => entries.sum { it["size"] }, "entries" => entries))
      { "files" => files["entries"].size }
    end

    # The copy, read back from the disk against its own list before anyone hears of it.
    def check
      Backup::Copy.new(place).verify
      { "at" => @clock.call.utc.iso8601, "by" => self.class.here }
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
      @shelved ||= shelf.copies.find { it.own? && it.token == @token }
    end

    def shelf = Backup::Shelf.new(folder)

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
