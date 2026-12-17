# Liveness by a lock, never by a pid (pitfall 14): the job that runs a run holds an exclusive flock on the run's lock
# file for as long as it runs it, and the system drops the lock when that process dies, however it dies. So a run that
# says it is running and whose lock nobody holds was interrupted: no process is running it any more.
#
# A second job of the same run waits for the first to let go, then finds nothing left to do (Run#execute_now), so a
# run never has two workers. The file is never removed: removing it while held would let a second process lock a new
# file of the same name.
module Run::Lock
  extend self

  def hold(run)
    FileUtils.mkdir_p(directory)

    File.open(path(run), File::RDWR | File::CREAT, 0o600) do |file|
      file.flock(File::LOCK_EX)
      yield
    ensure
      file.flock(File::LOCK_UN)
    end
  end

  # A shared lock is refused only while a holder has its exclusive one, and never keeps a holder waiting longer than
  # the check.
  def held?(run)
    File.open(path(run), File::RDONLY) do |file|
      if file.flock(File::LOCK_SH | File::LOCK_NB)
        file.flock(File::LOCK_UN)
        false
      else
        true
      end
    end
  rescue Errno::ENOENT
    false
  end

  private
    # One folder for every checkout's runs, named by the database, so the parallel tests' databases (and their equal
    # fixture ids) never share a lock.
    def path(run)
      directory.join("#{File.basename(ActiveRecord::Base.connection_db_config.database.to_s)}-#{run.id}.lock")
    end

    # An installed Brain keeps what it writes as it runs in its data folder, never in the release (the installer puts
    # `tmp/` there, spec/08); a checkout keeps it in its own `tmp/`.
    def directory
      data = ENV["BRAIN_DATA_DIR"].to_s
      (data.empty? ? Rails.root : Pathname(data)).join("tmp/runs")
    end
end
