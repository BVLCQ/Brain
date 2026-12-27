# One act at a time on the exports' files: a new export, an undo, a redo, or the look that ends what a crash cut. It holds one
# lock from before it looks at the folder until its last file is in place (Original::MoveLock: nobody waits for it, a dead
# holder's is free, and a restore under way refuses it).
#
# Before a file moves, the database has the change on record (`Export.moving`), committed and flushed, so whoever comes after
# a crash knows that Brain itself was moving these two versions, and ends it. With no such record nothing is Brain's to move.
#
# An export commits its row (`aguardando`), then the files move, and the row says `feito`. When they cannot, it says `falhou`,
# and the version before goes back. An undo moves the files inside its transaction, as both versions already have a row.
class Export::Writer
  LOCK = "exportacoes"
  ERRORS = [ SystemCallError, IOError ].freeze

  attr_reader :shelf

  # Yields the writer of these exports with the lock held, and settled; lets it go after.
  def self.hold(versions, folder:, name:)
    writer = new(versions, folder:, name:).take
    yield writer
  ensure
    writer&.discard
  end

  # `versions` are the exports of one kind, record and folder (Export::Place#versions).
  def initialize(versions, folder:, name:)
    @versions, @folder, @name, @made = versions, folder, name, {}
  end

  def take
    @lock = Original::MoveLock.take_to_move(LOCK) || raise(Export::Refused.new(:busy))
    worded do
      @disk = Backup::Trouble.disk_of(@folder.prepare)
      recover
    end
    self
  rescue Original::MoveLock::Restoring
    raise Export::Refused.new(:restoring)
  rescue StandardError
    release
    raise
  end

  # A new version in the places of the one that stands. The block commits the row that knows the new files, given their digests
  # and the extensions it replaces. `again` writes only those: a file he took away is not put back, and none left is refused.
  def write(files, again: false)
    replaced = worded { shelf.in_place }
    if again
      raise Export::Refused.new(:files_gone) if replaced.empty?
      files = files.slice(*replaced)
    end
    digests = worded { shelf.keep(files, @made) }
    export = yield digests, replaced
    commit
    put(export)
    @made.clear
    export
  end

  # An undo or a redo is about to move the files of these versions: on record before the first one.
  def announce(export)
    worded { shelf.in_place }
    export.move!
    commit
  end

  # Takes the files to where the database has this change, whichever way it went, and closes it.
  def finish(export)
    @shelf = shelf_of(export, export.previous)
    export.give_up if export.waiting? && !export.digests.all? { |extension, digest| shelf.holds?(extension, digest) }
    shelf.settle(export.target)
    export.moved!
  end

  # What an undo that ended asks of what it prepared (Event::Undoable). The files follow the database whichever way it went,
  # so none was placed that its rows do not name.
  def placed? = false

  def discard
    worded { recover && shelf.drop(@made) } if @lock
  rescue Brain::Error => refused
    # The folder went away, or a file of his is in the way: Export.finish_owed looks again.
    Rails.logger.warn("brain: an export's files wait for the next look (#{refused.try(:reason)})")
  ensure
    release
  end

  # The disk's errors in the owner's words. With the folder gone, whatever else was seen says nothing.
  def worded
    yield
  rescue *ERRORS => error
    raise Export::Refused.new(Backup::Trouble.of(error, folder: @folder, disk: @disk))
  end

  private
    # Ends the change that was cut, if one is on record; the shelf is then of the version that stands.
    def recover
      cut, standing = Export.uncached { [ @versions.moving.order(:id).last, @versions.standing ] }
      if cut
        finish(cut)
        standing = Export.uncached { @versions.standing }
      end
      @shelf = shelf_of(standing)
    end

    def shelf_of(*exports)
      known = exports.compact.map(&:digests).each_with_object({}) { |digests, all| digests.each { |extension, digest| (all[extension] ||= []) << digest } }
      Export::Shelf.new(@folder, @name, known)
    end

    # So a power loss after the files moved never leaves them with no record. A database somebody is reading is flushed later.
    def commit
      Original::Shelf.durable.commit
    rescue Original::Shelf::Disk::Busy
      nil
    end

    def put(export)
      worded { finish(export) }
      raise Export::Refused.new(:not_kept) if export.failed?
    rescue StandardError
      export.give_up unless export.failed?
      raise
    end

    def release
      @lock&.release
      @lock = nil
    end
end
