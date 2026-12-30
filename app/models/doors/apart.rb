# What no door's job may work beside (Export::Drive, Doors::Calendar::Sending, Doors::Folder::Sending): a restore, until what it came to is told, since
# the Brain that knows what was sent would be the one put away; an update, which stops Brain halfway; the import of a
# Brain 2, beside which nothing else can write what became of a send; and the switch from it, which waits for a send in its turn.
module Doors::Apart
  # Another job of this door has its lock.
  Held = Class.new(StandardError)

  class << self
    # `:restoring`, `:updating`, `:importing`, `:switching` or nil.
    def trouble
      if Backup::Restore.unsettled? then :restoring
      elsif Update.job.running? then :updating
      elsif Brain2::Import.at_work? then :importing
      elsif Brain2::Switch.at_work? then :switching
      end
    end

    # Runs the block holding the door's `lock`, which it is handed. It is taken before the restore is looked for, and a restore looks for the lock once
    # it is under way, so one of the two always sees the other, however long the job waited in the queue. Raises Held, or
    # Original::MoveLock::Restoring.
    def hold(lock)
      held = Original::MoveLock.take_to_move(lock) || raise(Held)
      yield held
    ensure
      held&.release
    end
  end
end
