# What Saúde's checks read from the machine, and the few changes their fixes make to it: the data folder, its disk, the
# SQLite files, the clock's zone, the login service and the logs. Tests hand Health::Checks a fake with the same methods,
# as the launcher's tests hand it a fake runner, so no test reads this machine's disk, service or zone.
class Health::Machine
  # SQLite made no copy of a database, so nothing may rewrite it. `reason` is why: :unreadable (the file no longer reads
  # as a database), :busy (another program holds it), :full (no room for the copy) or :refused (anything else).
  class CopyRefused < StandardError
    REASONS = {
      SQLite3::Constants::ErrorCode::NOTADB => :unreadable, SQLite3::Constants::ErrorCode::CORRUPT => :unreadable,
      SQLite3::Constants::ErrorCode::BUSY => :busy, SQLite3::Constants::ErrorCode::LOCKED => :busy,
      SQLite3::Constants::ErrorCode::FULL => :full
    }.freeze

    attr_reader :database, :reason

    # SQLite's extended codes keep the plain one in their low byte.
    def initialize(database, code)
      @database, @reason = database, REASONS.fetch(code.to_i & 0xff, :refused)
      super("SQLite refused the copy of the #{database} database (code #{code.inspect}, #{reason})")
    end
  end

  # Seconds the system has to say how much of the disk is free: a network folder that is gone never answers.
  DISK_TIMEOUT = 5

  # Where an install puts the data folder, in his home (Brain::Launcher::Instance).
  USUAL_DATA_DIRS = [ "Library/Application Support/Brain", ".local/share/brain" ].freeze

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

  # A Brain script/install set up, as opposed to a checkout, the preview or the demo. Updates, the uninstall, restores, the login
  # service and the owner's own agents all stand on it.
  def installed?
    Rails.env.production? && ENV["BRAIN_DATA_DIR"].present? && !Rails.configuration.x.demo
  end

  def storage_location
    Brain::StorageLocation.new(data_dir)
  end

  # Whether an installed Brain's data is where the install puts it, and not in a place he chose, or that a shortcut leads to: only of that
  # one can Brain say that it stays here. A checkout's and the demo's are nobody's data.
  def data_dir_usual?(home: Dir.home)
    !installed? || USUAL_DATA_DIRS.include?(data_dir.realpath.relative_path_from(Pathname(home).realpath).to_s)
  rescue SystemCallError
    false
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
    result = runner.run("df", "-Pk", data_dir.to_s, timeout: DISK_TIMEOUT)
    result.out.lines.last.split[3].to_i * 1024 if result.ok? && result.out.lines.size > 1
  end

  # SQLite's quick check of one database: "ok", or the first problem it found. One of the search's tables alone is said by the
  # search (search_damaged?): a REINDEX does nothing for them, and they are made again from the records.
  def quick_check(name)
    with_database(name, readonly: true) do |database|
      whole = checked(database)
      next whole if whole == "ok"

      searched, others = database.execute("SELECT name FROM sqlite_master WHERE type = 'table'").flatten.partition { it.start_with?("search_records") }
      others.lazy.map { checked(database, it) }.find { it != "ok" } || (searched.all? { checked(database, it) == "ok" } ? whole : "ok")
    end
  rescue SQLite3::Exception => error
    error.message
  end

  # Whether SQLite says one of the search's tables does not hold together, asked on a connection of its own: one that was
  # open already may still read what it remembers.
  def search_damaged?
    with_database("primary", readonly: true) { |database| Search::Table::NAMES.any? { checked(database, it) != "ok" } }
  end

  def search_standing
    Search::Standing.new
  end

  # A copy of one database, made before a fix rewrites it, in `folder` (made if missing, the owner's alone), under the
  # file's own name; never over a file already there. SQLite's online backup API copies it page by page, so the copy is
  # one moment of the database even with Brain writing, and a structural fault does not stop it: the copy has it too.
  # It answers the files written; when SQLite refuses, it leaves nothing behind and raises, and the fix does not run.
  #
  # The live file, its -wal and its -shm are never opened as plain files here, not even to save what SQLite refuses:
  # closing one drops the locks Active Record's connections hold, and committed rows are lost (issue #89, ADR-0001). Nor
  # is there anything to save it from: with no copy the fix rewrites nothing.
  def keep_copy(name, folder)
    folder.mkpath
    folder.chmod(0o700)
    target = folder.join(databases.fetch(name).basename)
    raise Errno::EEXIST, target.basename.to_s if target.exist?

    backup_to(name, target)
    [ target.basename.to_s ]
  rescue CopyRefused
    FileUtils.rm_f([ target, "#{target}-journal" ])
    folder.rmdir if folder.empty?
    raise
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
  # loads it again at the next login), :disabled (something else turned it off), :missing (its file is gone) or :none
  # (no service manager answers: a container, WSL2 without systemd). :off is the owner's own choice (A máquina, P8-04f),
  # which nothing here calls a problem; :still_on is that choice with the system opening Brain all the same; :not_ours is a
  # service whose file names another data folder, and :unreadable one whose file cannot be read.
  def service
    return :checkout unless installed?
    return :none unless launcher.macos? || runner.run("systemctl", "--user", "show-environment").ok?

    case launcher.login_service
    when :none then :missing
    when :ours then own_service
    when :other then :not_ours
    else :unreadable
    end
  end

  # Turns our own service back on for the next login; it does not start a second Brain beside this one.
  def enable_service
    login_start&.change(true) || false
  end

  # "Iniciar o Brain com o sistema" of this installed Brain; nil for a checkout or a preview, which no login opens.
  def login_start
    Brain::Launcher::LoginStart.new(launcher, runner:) if installed?
  end

  # The address by which the installed window starts this Brain when it is stopped (Brain::Launcher::StartLink), read from this
  # Brain's own data folder: nil in a checkout, in the demo and where the system took none, since only an install writes it.
  def start_address
    Brain::Launcher::StartLink.new(Brain::Launcher::Instance.new(env: ENV.to_h.merge("BRAIN_DATA_DIR" => data_dir.to_s)), runner:).address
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

  # The kernel tells WSL2: the service's environment does not carry the distribution's name.
  def system_name
    launcher.wsl? ? "wsl" : Configurations::Instance.new(address: nil).system
  end

  private
    def own_service
      login = login_start
      if login.refused_off?
        :still_on
      elsif !login.on?
        launcher.login_choice == :off ? :off : :disabled
      elsif launcher.macos? && !runner.run("launchctl", "print", "gui/#{Process.uid}/#{launcher.label}").ok?
        :not_loaded
      else
        :running
      end
    end

    def backup_to(name, target)
      origin = SQLite3::Database.new(databases.fetch(name).to_s, readonly: true)
      origin.busy_timeout = 5_000
      copy = SQLite3::Database.new(target.to_s)
      backup = SQLite3::Backup.new(copy, "main", origin, "main")
      # step answers SQLite's result code and raises nothing: only DONE is a whole copy. A file cut inside its first page,
      # or with a broken schema, answers DONE too, so the copy counts only once it opens and names its tables.
      code = backup.step(-1)
      raise CopyRefused.new(name, code) unless code == SQLite3::Constants::ErrorCode::DONE

      backup.finish
      backup = nil
      copy.execute("SELECT name FROM sqlite_master")
    rescue SQLite3::Exception => error
      raise CopyRefused.new(name, error.code)
    ensure
      backup&.finish
      copy&.close
      origin&.close
    end

    # Of the whole database, or of one table of it.
    def checked(database, table = nil)
      database.get_first_value(table ? "PRAGMA quick_check(#{table})" : "PRAGMA quick_check").to_s
    rescue SQLite3::Exception => error
      error.message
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
