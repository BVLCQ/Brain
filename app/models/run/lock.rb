# Liveness by a lock, never by a pid (pitfall 14): the job that runs a run holds an exclusive flock on the run's lock
# file for as long as it runs it, and the system drops the lock when that process dies, however it dies. So a run that
# says it is running and whose lock nobody holds was interrupted: no process is running it any more.
#
# A second job of the same run waits for the first to let go, then finds nothing left to do (Run#execute_now), so a
# run never has two workers. Removing a file while a process holds it, or waits for it, would let another process lock
# a new file of the same name, so only a finished run's lock is removed (Run.remove_finished_locks): finished is for
# good, as nothing takes a succeeded or canceled run up again, so a job that still comes for it finds nothing to do,
# whichever file it holds. And even then the file goes only while nobody holds it.
module Run::Lock
  extend self

  # Another holder has it, for one who would not wait.
  Busy = Class.new(StandardError)

  def hold(run, &)
    hold_file(path(run), &)
  end

  # One starter at a time, per kind: AutoSync's two starters (Schedule.tick, "Sincronizar agora") hold the kind's file
  # across the check of the round under way and the start itself, so a tick racing the owner cannot both pass the
  # check and start two rounds. Taken like a run's, held for as long as the starter needs; the file itself stays,
  # and is never a run's (ids reads run ids alone).
  #
  # Never held inside a run's execution: flock is taken per open file description, so a nested hold would wait for
  # itself. Nothing nests it today — the starters only enqueue (Run.start), and a run's worker holds the run's lock,
  # never a kind's — keep it that way.
  #
  # Without `wait`, raises Busy at once when another holds it.
  def hold_kind(kind, wait: true, &)
    hold_file(path_of_kind(kind), wait:, &)
  end

  # A shared lock is refused only while a holder has its exclusive one, and never keeps a holder waiting longer than
  # the check.
  def held?(run) = held_file?(path(run))
  def kind_held?(kind) = held_file?(path_of_kind(kind))

  # Removes the run's lock file while holding it, never waiting: a lock another process holds stays, as does the file
  # when its name already points at another one. A file left is only tidiness lost, so a failure is reported, never
  # raised to the run's writer. Answers whether it removed it.
  def remove(run)
    File.open(path(run), File::RDONLY) do |file|
      if file.flock(File::LOCK_EX | File::LOCK_NB)
        File.identical?(file, path(run)) && File.delete(path(run)) == 1
      else
        false
      end
    end
  rescue Errno::ENOENT
    false
  rescue SystemCallError => error
    Rails.error.report(error, handled: true, context: { run: run.id })
    false
  end

  # The ids of this database's runs that have a lock file.
  def ids
    pattern = /\A#{Regexp.escape(database)}-(\d+)\.lock\z/
    Dir.children(directory).filter_map { it[pattern, 1]&.to_i }
  rescue Errno::ENOENT
    []
  end

  private
    # One folder for every checkout's runs, named by the database, so the parallel tests' databases (and their equal
    # fixture ids) never share a lock.
    def path(run)
      directory.join("#{database}-#{run.id}.lock")
    end

    def path_of_kind(kind)
      directory.join("#{database}-kind-#{kind}.lock")
    end

    def held_file?(lock_path)
      File.open(lock_path, File::RDONLY) do |file|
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

    def hold_file(lock_path, wait: true)
      FileUtils.mkdir_p(directory)

      File.open(lock_path, File::RDWR | File::CREAT, 0o600) do |file|
        raise Busy, lock_path.basename.to_s unless file.flock(wait ? File::LOCK_EX : File::LOCK_EX | File::LOCK_NB)

        yield
      ensure
        file.flock(File::LOCK_UN)
      end
    end

    def database
      File.basename(ActiveRecord::Base.connection_db_config.database.to_s)
    end

    # An installed Brain keeps what it writes as it runs in its data folder, never in the release (the installer puts
    # `tmp/` there, spec/08); a checkout keeps it in its own `tmp/`.
    def directory
      data = ENV["BRAIN_DATA_DIR"].to_s
      (data.empty? ? Rails.root : Pathname(data)).join("tmp/runs")
    end
end
