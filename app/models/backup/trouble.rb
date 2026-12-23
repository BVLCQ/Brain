# Why work with the owner's folder of copies stopped, by a key his words are under (`backups.refusals`): a copy's steps
# (Backup::Steps) and a restore's preparation (Backup::Restore::Preparation) ask here. The first question is always whether the
# folder is still there: with the disk pulled out, a copy that "does not match its list" and a file that "is not there" say
# nothing of the copy.
module Backup::Trouble
  KINDS = {
    disk_full: [ Errno::ENOSPC, Errno::EDQUOT, SQLite3::FullException ],
    folder_read_only: [ Errno::EACCES, Errno::EPERM, Errno::EROFS, SQLite3::ReadOnlyException, SQLite3::CantOpenException ],
    database_damaged: [ SQLite3::CorruptException, SQLite3::NotADatabaseException ],
    database_busy: [ SQLite3::BusyException, SQLite3::LockedException ],
    disk_failed: [ SystemCallError, IOError, SQLite3::Exception ]
  }.freeze
  # What a refusal says of a copy, or of a disk, that a folder pulled out explains better. Any other says what it knows.
  LOOKS_LIKE = %i[ check_failed database_damaged disk_failed ].freeze
  # The errors `of` words.
  ERRORS = [ Backup::Refused, SystemCallError, IOError, SQLite3::Exception ].freeze

  class << self
    # `disk` is the one the folder was on when the work began (`disk_of`), for whoever knows it: Linux leaves an empty folder
    # where a disk was.
    def of(error, folder:, disk: nil)
      reason = error.is_a?(Backup::Refused) ? error.reason : KINDS.find { |_, classes| classes.any? { error.is_a?(it) } }.first

      away?(folder, disk) && (!error.is_a?(Backup::Refused) || reason.in?(LOOKS_LIKE)) ? :folder_missing : reason
    end

    def away?(folder, disk = nil)
      !File.directory?(folder.to_s) || (disk.present? && disk_of(folder) != disk)
    end

    def disk_of(folder)
      File.stat(folder.to_s).dev
    rescue SystemCallError
      nil
    end
  end
end
