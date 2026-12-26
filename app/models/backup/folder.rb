# Where the copies go (spec/06 §6): the folder the owner typed on Configurações › Backup, or `backups` in the data folder,
# the one Brain makes itself. How it is judged, when he saves it and before every step of a copy, is LocalFolder's.
class Backup::Folder < LocalFolder
  NAME, PROBE = "backups", ".brain-backup"

  class << self
    def current(settings = Backup::Settings.current)
      settings.folder ? new(settings.folder) : default
    end

    def refused(reason) = Backup::Refused.new(reason)
  end

  # Why the folder cannot take a copy now, in words, or nil. Nothing is written: the page only looks.
  def problem
    if default? && !path.exist? then nil
    elsif !path.directory? then Backup::Refused.new(:folder_missing).message
    elsif path.symlink? || path.realpath != path then Backup::Refused.new(:folder_moved).message
    elsif !path.writable? then Backup::Refused.new(:folder_read_only).message
    end
  rescue SystemCallError
    Backup::Refused.new(:folder_missing).message
  end

  # Whether it is on the disk of the data folder, where the loss of one is the loss of both.
  def same_disk?
    path.stat.dev == Health::Checks.machine.data_dir.stat.dev
  rescue SystemCallError
    default?
  end

  # Bytes free where the copies go, or nil when the system does not say, or not in time: a network folder may not answer.
  def free_bytes
    asked = Brain::Launcher::Runner.new.run("df", "-Pk", to_s, timeout: Health::Machine::DISK_TIMEOUT)
    kilobytes = asked.out.lines.last.to_s[/\s\d+\s+\d+\s+(-?\d+)\s+\d+%/, 1]
    kilobytes.to_i * 1024 if asked.ok? && kilobytes
  end
end
