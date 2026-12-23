# The inbox drop (E-16, P3-12; the owner's pick B of `documentos`): files and whole folders of this machine, copied into
# Brain. Every file of the owner's is only ever read, and stays where it is. It goes in three steps:
#
# 1. the plan: every file it takes, each by one path, with nothing written (Plan);
# 2. the copies: each file read once into Brain's own corner, flushed to the disk and read back (Copy). They are made before
#    the transaction, since a big file takes longer to copy than another writer waits for SQLite's one write lock;
# 3. the record: in one transaction, each copy placed under its key with its row and its event, and the folders flushed.
#
# Bytes Brain already has are one original (E-16, C-02): they are named, and stored again only when that original's own
# file is gone (Original::Restorable).
class Original::Drop
  Captured = Data.define(:original, :source)

  # A name's letters that do not show or that reorder a line: a file's name must not draw another line on the page.
  UNSEEN = /[\p{Cc}\p{Cf}\u2028\u2029]/
  # A staging folder older than this belongs to a drop that was cut.
  STAGING_KEPT_FOR = 1.day
  # How many of each list an answer names; the counts are whole.
  LISTED = Event::Undoable::TOGETHER_MAX

  class << self
    # Opens a file of the plan, only if it is the one the plan saw: never through a link, and never waiting on a pipe. It is
    # looked at before it is opened too, since another file under its name may be one that must not be (Reach#own_file?).
    def open(entry)
      raise Copy::Changed, "since it was seen" unless entry.same?(File.lstat(entry.path))

      File.open(entry.path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        raise Copy::Changed, "since it was seen" unless entry.same?(file.stat)

        yield file
      end
    end

    # A path as a line shows it, with the letters that hide written out.
    def shown(path)
      path.to_s.scrub("?").gsub(UNSEEN) { format("\\u%04X", it.ord) }
    end
  end

  attr_reader :plan, :captured, :duplicates, :discarded, :restored, :changed, :no_room

  delegate :skipped, :missing, :withheld, :hidden, to: :plan

  def initialize(paths:)
    Original.require_owner_gate(:captured, :owner_only)

    @plan = Plan.new(paths)
    @captured, @duplicates, @discarded, @restored, @changed, @no_room, @failed = Array.new(7) { [] }
  end

  # Copies the files and records the copies, all in one transaction.
  def record(prov: nil, source: nil)
    stage

    ApplicationRecord.transaction do
      stored = @copies.filter_map { keep(it, prov:, source:) }
      Original::Shelf.flush_folders_of(*stored)
    end
    self
  rescue SystemCallError => error
    Rails.error.report(error, handled: true)
    raise Original.refusal(:captured, :not_kept)
  ensure
    @staging&.then { FileUtils.rm_rf(it) }
  end

  # What was not brought: unreadable, or changed since it was seen. What Brain's own disk had no room for is `no_room`.
  def failed = plan.unreadable + @failed

  def ok? = [ changed, missing, failed, no_room, withheld ].all?(&:empty?)

  # What the answer names, both faces', each list capped with its whole count beside.
  def lists
    { "duplicates" => duplicates, "discarded" => discarded, "restored" => restored, "changed" => changed, "skipped" => skipped, "withheld" => withheld,
      "missing" => missing, "no_room" => no_room, "failed" => failed }.reject { |_, items| items.empty? }
  end

  private
    # One file that cannot be copied is named, and the others come. The file of each original that already has the same
    # bytes is read here too, so nothing is called stored that is not.
    def stage
      sweep_staging
      @staging = Original::Shelf.workroom.join(SecureRandom.hex(16))
      @staging.mkpath
      @staging.chmod(0o700)
      @copies = plan.files.filter_map { copy(it) }
      @whole = Original.where(sha256: @copies.map(&:sha256)).includes(file_attachment: :blob).select(&:file_whole?).map(&:id)
    end

    def copy(entry)
      Copy.new(entry, @staging)
    rescue Errno::ENOSPC, Errno::EDQUOT
      @no_room << entry.path
      nil
    rescue Copy::Changed, SystemCallError, IOError
      @failed << entry.path
      nil
    end

    # Answers where the copy was put, when it was. SQLite's one write lock is held, so no other drop stores the same bytes
    # between the look and the row.
    def keep(copy, prov:, source:)
      if (existing = Original.find_by(sha256: copy.sha256))
        settle(copy, existing)
      else
        original, stored = ApplicationRecord.transaction(requires_new: true) { Original.capture_copy(copy, prov:, source:) }
        @captured << Captured.new(original:, source: copy.entry.path)
        stored
      end
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique, ActiveStorage::Error
      @failed << copy.entry.path
      nil
    end

    # An original Brain already has, whatever its file is like: whole; missing or cut, and then stored again from this copy
    # (apps/brain #86); or changed by hand, and then only named. One that was discarded is in no inbox, so it is named with
    # the event that took it out, whose undo brings it back.
    def settle(copy, existing)
      found = { "path" => copy.entry.path, "code" => existing.code, "title" => existing.file.filename.to_s,
        "event" => existing.discarding_event&.id }.compact

      if @whole.include?(existing.id) || existing.file_whole?
        (existing.discarded? ? @discarded : @duplicates) << found
        nil
      elsif (stored = existing.restore_file(copy.path))
        @restored << found
        @discarded << found if existing.discarded?
        stored
      else
        @changed << found
        nil
      end
    end

    def sweep_staging
      Original::Shelf.workroom.glob("*").each { FileUtils.rm_rf(it) if it.basename.to_s != Report::FOLDER && it.mtime < STAGING_KEPT_FOR.ago }
    rescue SystemCallError
      nil
    end
end
