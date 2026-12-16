# What Saúde's checks read from the machine, and the few changes their fixes make to it: the data folder, its disk, the
# SQLite files, the clock's zone, the login service and the logs. Tests hand Health::Checks a fake with the same methods,
# as the launcher's tests hand it a fake runner, so no test reads this machine's disk, service or zone.
class Health::Machine
  # The databases of the current environment, by name: the file each one is.
  def databases
    ActiveRecord::Base.configurations.configs_for(env_name: Rails.env).to_h { [ it.name, Pathname(it.database).expand_path(Rails.root) ] }
  end

  # The installed Brain's data folder; a checkout's own storage/ when Brain runs from one (spec/01 §3).
  def data_dir
    Pathname(ENV["BRAIN_DATA_DIR"].presence || Rails.root.join("storage"))
  end

  # A data folder of its own, named by BRAIN_DATA_DIR: an installed Brain's, or a checkout's pointed at a scratch one.
  def data_folder?
    ENV["BRAIN_DATA_DIR"].present?
  end

  # A Brain script/install set up, as opposed to a checkout or the preview.
  def installed?
    Rails.env.production? && ENV["BRAIN_DATA_DIR"].present?
  end

  def storage_location
    Brain::StorageLocation.new(data_dir)
  end

  # The data folder's permission bits, or nil when it is missing.
  def data_dir_mode
    data_dir.stat.mode & 0o777
  rescue SystemCallError
    nil
  end

  def data_dir_writable?
    data_dir.directory? && data_dir.writable?
  end

  def protect_data_dir
    data_dir.mkpath
    data_dir.chmod(0o700)
  end

  # Bytes free on the data folder's disk, or nil when the system does not say.
  def free_bytes
    out, status = Open3.capture2("df", "-Pk", data_dir.to_s)
    out.lines.last.split[3].to_i * 1024 if status.success? && out.lines.size > 1
  rescue SystemCallError
    nil
  end

  # SQLite's quick check of one database: "ok", or the first problem it found.
  def quick_check(name)
    with_database(name, readonly: true) { it.get_first_value("PRAGMA quick_check").to_s }
  rescue SQLite3::Exception => error
    error.message
  end

  # A copy of one database, made before a fix rewrites it, in `folder` (made if missing, the owner's alone), under the
  # file's own name; never over a file already there. SQLite's online backup API copies it page by page, so the copy is
  # consistent even with Brain writing, and a structural fault does not stop it. Only when SQLite refuses (a file that is
  # no database, a page it cannot read) is the file copied as it lies, with its -wal, -shm and -journal, while this
  # connection holds the database's exclusive lock, so no writer changes them meanwhile. It answers the files written;
  # when it cannot copy, it raises and the fix does not run.
  def keep_copy(name, folder)
    source = databases.fetch(name)
    folder.mkpath
    folder.chmod(0o700)
    target = folder.join(source.basename)
    raise Errno::EEXIST, target.basename.to_s if target.exist?

    backup_to(source, target)
    [ target.basename.to_s ]
  rescue SQLite3::Exception
    FileUtils.rm_f(target)
    copy_locked(source, folder)
  end

  # Rebuilds a database's indexes from its rows: what a quick check most often finds broken, and nothing to lose.
  def reindex(name)
    with_database(name) { it.execute("REINDEX") }
  end

  # Where the zone Brain reads its dates in comes from (Current, B-14): the TZ variable, the system's own zone, or
  # neither, when Brain falls back on the clock's offset or UTC.
  def zone_source
    if ActiveSupport::TimeZone[ENV["TZ"].to_s.delete_prefix(":")]
      :env
    elsif ActiveSupport::TimeZone[File.readlink("/etc/localtime")[%r{zoneinfo/(.+)\z}, 1].to_s]
      :system
    else
      :fallback
    end
  rescue SystemCallError
    :fallback
  end

  def zone_name
    Current.zone.tzinfo.name
  end

  # The login service (spec/08 §2 step 5): :checkout when Brain was not installed; else :running, :not_loaded (launchd
  # loads it again at the next login), :disabled (a systemd unit not enabled), :missing (its file is gone) or :none
  # (no service manager answers: a container, WSL2 without systemd).
  def service
    return :checkout unless installed?

    if launcher.macos?
      return :missing unless launcher.launchd_plist.file?
      runner.run("launchctl", "print", "gui/#{Process.uid}/#{Brain::Launcher::Instance::LABEL}").ok? ? :running : :not_loaded
    elsif runner.run("systemctl", "--user", "show-environment").ok?
      return :missing unless launcher.systemd_unit.file?
      runner.run("systemctl", "--user", "is-enabled", "#{Brain::Launcher::Instance::LABEL}.service").out.strip == "enabled" ? :running : :disabled
    else
      :none
    end
  end

  # Turns the systemd unit back on for the next login; it does not start a second Brain beside this one.
  def enable_service
    runner.run("systemctl", "--user", "enable", "#{Brain::Launcher::Instance::LABEL}.service", timeout: 30).ok?
  end

  # Brain's own log: the installed Brain's, or the checkout's for its environment.
  def log_file
    installed? ? data_dir.join("log/brain.log") : Rails.root.join("log/#{Rails.env}.log")
  end

  # The installer's last run, for the support bundle (spec/08 §2): beside its log, with no home path or environment. A
  # checkout has none of its own, so it never reads the installed Brain's.
  def install_status_file
    if !installed?
      nil
    elsif launcher.macos?
      launcher.home.join("Library/Logs/Brain/last-install.txt")
    else
      Pathname(ENV["XDG_STATE_HOME"].presence || launcher.home.join(".local/state")).join("brain/last-install.txt")
    end
  end

  def system_name
    Configurations::Instance.new(address: nil).system
  end

  private
    def backup_to(source, target)
      origin = SQLite3::Database.new(source.to_s, readonly: true)
      origin.busy_timeout = 5_000
      copy = SQLite3::Database.new(target.to_s)
      backup = SQLite3::Backup.new(copy, "main", origin, "main")
      # step answers SQLite's result code and raises nothing: only DONE is a whole copy.
      code = backup.step(-1)
      raise SQLite3::Exception, "backup of #{source.basename} stopped with code #{code}" unless code == SQLite3::Constants::ErrorCode::DONE
    ensure
      backup&.finish
      copy&.close
      origin&.close
    end

    def copy_locked(source, folder)
      database = SQLite3::Database.new(source.to_s)
      database.busy_timeout = 5_000
      begin
        database.execute("BEGIN EXCLUSIVE")
      rescue SQLite3::NotADatabaseException, SQLite3::CorruptException
        # SQLite cannot read it, so nothing running can be writing it through SQLite either: copy it as it lies.
      end
      [ "", "-wal", "-shm", "-journal" ].filter_map do |suffix|
        file = Pathname("#{source}#{suffix}")
        next unless file.file?

        target = folder.join(file.basename)
        raise Errno::EEXIST, target.basename.to_s if target.exist?

        FileUtils.cp(file, target)
        target.basename.to_s
      end
    ensure
      database&.close
    end

    def with_database(name, readonly: false, &)
      database = SQLite3::Database.new(databases.fetch(name).to_s, readonly:)
      database.busy_timeout = 5_000
      yield database
    ensure
      database&.close
    end

    def launcher
      @launcher ||= Brain::Launcher::Instance.new
    end

    def runner
      @runner ||= Brain::Launcher::Runner.new
    end
end
