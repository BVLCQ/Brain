# The inbox drop (E-16, P3-12, P3-12c; the owner's pick B of `documentos`): files and whole folders of this machine, copied
# or moved into Brain. It goes in four steps, and each finishes before the next begins, because a move takes the owner's
# file away (review-pitfalls 10 to 13):
#
# 1. the plan: every file it takes, each by one path, with nothing written (Plan);
# 2. the copies: each file read once into Brain's own corner, flushed to the disk and read back (Copy). They are made before
#    the transaction, since a big file takes longer to copy than another writer waits for SQLite's one write lock;
# 3. the record: in one transaction, each copy placed under its key with its row and its event, and the folders flushed;
# 4. the departure, for a move: after the outermost transaction commits, and the commit is on the disk (Shelf::Disk), each
#    file leaves its place, checked once more (Departure). What happened there is what the answer says, so it is read only
#    after this.
#
# From the moment its event can be seen, a move can be undone, and its files are still in their place. So it takes each
# one's lock before the transaction, and lets go only when the last file has left (MoveLock): an undo that comes meanwhile
# is told so, and touches nothing.
#
# Cut anywhere, the owner's file is whole in its place, or under a private name its event keeps, or deleted with its bytes
# and its row both on the disk. Bytes Brain already has are one original (E-16, C-02): they are named, stored again only
# when that original's own file is gone (Original::Restorable), and never taken from their place.
#
# The files his browser sends (P3-12d) go the same way from the second step on, as copies: their plan is what the browser
# gave (Received), and they are called by their names, since their places are not known.
class Original::Drop
  Captured = Data.define(:original, :source)

  # A name's letters that do not show or that reorder a line: a file's name must not draw another line on the page or in
  # the dialog.
  UNSEEN = /[\p{Cc}\p{Cf}\u2028\u2029]/
  # A staging folder older than this belongs to a drop that was cut.
  STAGING_KEPT_FOR = 1.day
  # How many of each list an answer names; the counts are whole.
  LISTED = Event::Undoable::TOGETHER_MAX

  class << self
    # Opens a file of the plan, only if it is the one the plan saw: never through a link, and never waiting on a pipe. It is
    # looked at before it is opened too, since another file under its name may be one that must not be (Reach#own_file?).
    def open(entry, same: :same?)
      raise Copy::Changed, "since it was seen" unless entry.public_send(same, File.lstat(entry.path))

      File.open(entry.path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        raise Copy::Changed, "since it was seen" unless entry.public_send(same, file.stat)

        yield file
      end
    end

    # Whether a file holds bytes beside its content, which Brain would not keep: macOS's resource fork, where old fonts,
    # sounds and aliases have all of theirs. A system with none has no such path.
    def forked?(path)
      File.size("#{path}/..namedfork/rsrc").positive?
    rescue Errno::ENOENT, Errno::ENOTDIR, Errno::ENOTSUP, Errno::EOPNOTSUPP
      false
    end

    # A path as a line shows it, with the letters that hide written out.
    def shown(path)
      path.to_s.scrub("?").gsub(UNSEEN) { format("\\u%04X", it.ord) }
    end
  end

  attr_reader :plan, :captured, :duplicates, :discarded, :restored, :changed, :no_room, :parked

  delegate :skipped, :missing, :withheld, :forked, :empty, :hidden, to: :plan

  def initialize(paths: nil, received: nil, modified: [], move: false)
    Original.require_owner_gate(:captured, :owner_only)
    # A move takes the owner's file away, and a demo is deleted with all it holds.
    Demo.refuse_inside

    @move = move
    @plan = received ? Received.new(received, modified:) : Plan.new(paths, move:)
    @captured, @duplicates, @discarded, @restored, @changed, @no_room, @failed, @parked = Array.new(8) { [] }
    @locks, @leaving = {}, []
  end

  def move? = @move

  # What the move's ticket binds: every file, by its path and what tells it from any other, and whether it leaves for good.
  def manifest
    one_way = plan.one_way
    plan.files.map { it.to_h.merge(one_way: one_way.include?(it.path)) }
  end

  # Copies the files, before the transaction: one that cannot be copied is named, and the others come. The file of each
  # original that already has the same bytes is read here too, so nothing is called stored that is not.
  def stage
    sweep
    Original::MoveLock.refuse_a_restore if move?
    @staging = Original::Shelf.workroom.join(SecureRandom.hex(16))
    @staging.mkpath
    @staging.chmod(0o700)
    @copies = plan.files.filter_map { copy(it) }
    @copies.each { @locks[it] = Original::MoveLock.take_to_move(SecureRandom.hex(8), leaving: true) } if move?
    @whole = Original.where(sha256: @copies.map(&:sha256)).includes(file_attachment: :blob).select(&:file_whole?).map(&:id)
  rescue SystemCallError => error
    clear
    refuse_unkept error
  rescue Original::MoveLock::Restoring
    clear
    raise Original.refusal(:captured, :restoring)
  end

  # Records the copies, all in one transaction, and lets the moved files go once it is committed.
  def record(prov: nil, source: nil)
    stage unless @copies

    ApplicationRecord.transaction do
      stored = @copies.filter_map { keep(it, prov:, source:) }
      Original::Shelf.flush_folders_of(*stored)
      leave_after_commit if @leaving.any?
    end
    self
  rescue SystemCallError => error
    refuse_unkept error
  ensure
    clear
  end

  # The copies nobody recorded, and the locks no departure waits for: one that never ran, because the server was stopped
  # once the rows were committed, leaves none behind.
  def clear
    @staging&.then { FileUtils.rm_rf(it) }
    unlock unless @departing_with&.open?
  end

  # What was not brought: unreadable, or changed since it was seen. What Brain's own disk had no room for is `no_room`.
  def failed = plan.unreadable + @failed

  # The files of a move still in their place, their copy already in Brain. Until the departure ran, that is all of them.
  def left_behind
    move? ? captured.map(&:source) - @gone.to_a - parked.map { it["path"] } : []
  end

  # The files that left for good: the disk they were on cannot take one back (Original::Volume.links?).
  def one_way
    captured.map(&:source) & plan.one_way - left_behind - parked.map { it["path"] }
  end

  def ok? = [ changed, missing, failed, no_room, withheld, forked, empty, left_behind, parked ].all?(&:empty?)

  # What the answer names, both faces', each list capped with its whole count beside.
  def lists
    { "duplicates" => duplicates, "discarded" => discarded, "restored" => restored, "changed" => changed, "skipped" => skipped,
      "withheld" => withheld, "forked" => forked, "empty" => empty, "missing" => missing, "no_room" => no_room,
      "failed" => failed, "left_behind" => left_behind, "parked" => parked }.reject { |_, items| items.empty? }
  end

  private
    def refuse_unkept(error)
      Rails.error.report(error, handled: true)
      raise Original.refusal(:captured, :not_kept)
    end

    def copy(entry)
      Copy.new(entry, @staging)
    rescue Errno::ENOSPC, Errno::EDQUOT
      @no_room << entry.source
      nil
    rescue Copy::Changed, SystemCallError, IOError
      @failed << entry.source
      nil
    end

    # Answers where the copy was put, when it was. SQLite's one write lock is held, so no other drop stores the same bytes
    # between the look and the row.
    def keep(copy, prov:, source:)
      if (existing = Original.find_by(sha256: copy.sha256))
        settle(copy, existing)
      else
        mark = @locks[copy]&.mark
        disk = { volume: plan.volumes[copy.entry.path], one_way: plan.one_way.include?(copy.entry.path) }
        original, stored = ApplicationRecord.transaction(requires_new: true) { Original.capture_copy(copy, mark:, **disk, prov:, source:) }
        @captured << Captured.new(original:, source: copy.entry.source)
        @leaving << Departure.new(copy.entry, sha256: copy.sha256, mark:, stored:) if mark
        stored
      end
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique, ActiveStorage::Error
      @failed << copy.entry.source
      nil
    end

    # An original Brain already has: the owner's file stays in its place, moved or copied, whatever Brain's own is like.
    # Whole; missing or cut, and then stored again from this copy (apps/brain #86); or changed by hand, and then only named.
    # One that was discarded is in no inbox, so it is named with the event that took it out, whose undo brings it back.
    def settle(copy, existing)
      found = { "path" => copy.entry.source, "code" => existing.code, "title" => existing.file.filename.to_s,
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

    # The transaction that counts is the outermost one, the gate's: a rollback of it lets the files be too.
    def leave_after_commit
      @departing_with = ApplicationRecord.current_transaction
      @departing_with.after_commit { depart }
      @departing_with.after_rollback { unlock }
    end

    # After the commit, where a failure must leave the owner's files alone and never break the answer.
    def depart
      @gone = []
      Original::Shelf.durable.commit

      captured.zip(@leaving) do |taken, departure|
        case departure.run
        when :gone then @gone << taken.source
        when :aside then @parked << { "path" => taken.source, "name" => departure.aside_name, "by_hand" => plan.one_way.include?(taken.source) }
        end
      end
    rescue StandardError => error
      Rails.error.report(error, handled: true)
    ensure
      unlock
    end

    def unlock
      @locks.each_value(&:release)
    end

    # What a drop that was cut left in Brain's own corner.
    def sweep
      Original::MoveLock.sweep
      kept = [ Report::FOLDER, Original::MoveLock::FOLDER ]
      Original::Shelf.workroom.glob("*").each { FileUtils.rm_rf(it) if kept.exclude?(it.basename.to_s) && it.mtime < STAGING_KEPT_FOR.ago }
    rescue SystemCallError
      nil
    end
end
