# The local decider (P5-08, N-11, H-07, L-15, spec/05 §6): Hindsight's `hs-decide-1-flash` on MLX, on a Mac with Apple
# Silicon, installed, started, verified and repaired as live jobs (Memory::Runtime::Kinds) like the rest of the memory
# runtime, every step with a plain cause when it fails. Brain 2's decider.py is the oracle; what changed is that Brain
# runs it itself, with no LaunchAgent whose errors nobody saw (Brain 2's defect 15).
#
# - Pinned, never floating: the packages from a hash-locked file (config/brain/decider/requirements.lock), installed
#   with `--require-hashes --only-binary=:all: --no-deps`; the model at its reviewed revision (a full commit), and the
#   server package from that revision's own `serving/` folder, offline. No `trust_remote_code`, no `pip install` of a
#   name. A lock with no package, or one line that is not `name==version --hash=sha256:…`, is no pin at all: the local
#   decider is refused (MemorySetup::Configurable) and nothing installs.
# - Kept in the data folder (`decider/`): the venv, the model, pip's and Hugging Face's caches, the log, and the key.
#   The environment of every command is built from nothing (Memory::Runtime#run), with no pip or Python setting of the
#   owner's, so his `pip.conf` or an index of his never reaches the install.
# - The key: Brain's own, random, in a 0600 env file written whole by rename; the server reads it from the file the
#   launcher names (config/brain/decider/serve.py), so it is in no argv, event, log or run message. A key file that is
#   there but cannot be read refuses (pitfall 25). The Core puts the key on the way out (Brain::Extensions.request).
# - The server outlives its step (Machine#spawn_detached), on a loopback port of its own: the default or the next free
#   one, never the owner's services'. It holds the decider's lock (`server.lock`) for as long as it lives, and the
#   system drops it when it dies: whether Brain's server runs is that lock, never a pid (pitfall 14), so a start never
#   spawns a second one beside one still loading its model, and a port that answers without the lock is another
#   program's.
#
# The downloads are pip's and Hugging Face's own (PyPI, huggingface.co), as `docker pull` and `lms get` are: the owner
# starts them, an owner act, and what they fetch is checked against the pins.
class Memory::Runtime::Mlx
  MODEL = "hs-decide-1-flash"
  REPOSITORY = "hindsight-ai/hs-decide-1-flash"
  # The full commit of the model's repository Brain 2 reviewed (decider.py, HF_REVISION).
  REVISION = "75ac8fbc27d29b4a10a0dedc84ccfce9e71cc7f7"

  LOCK = Rails.root.join("config/brain/decider/requirements.lock")
  LAUNCHER = Rails.root.join("config/brain/decider/serve.py")

  # One package of the lock: its exact version and the hash of each file pip may take.
  PINNED_LINE = /\A[A-Za-z0-9][A-Za-z0-9._-]*==[A-Za-z0-9][A-Za-z0-9.+!_-]*(?:\s+--hash=sha256:\h{64})+\z/

  FOLDER = "decider"
  ENV_FILE = "decider.env"
  KEY_VARIABLE = "BRAIN_DECIDER_API_KEY"
  KEY_PREFIX = "bdk_"
  MARKER = "installed.json"
  LOG = "decider.log"
  SERVER_LOCK = "server.lock"

  # The launcher's mark in a command line: any Brain's server names it by its path's tail; the model folder, by
  # its full path, says which Brain's (two Brain installs on one machine never take each other's server).
  LAUNCHER_MARK = "config/brain/decider/serve.py"

  # How long a stopped server has to let the lock go before the stop says it failed.
  STOP_WAIT = 30

  # The Pythons a venv may come from, by their fixed paths (Homebrew's and python.org's), never Brain's PATH: 3.12 or
  # 3.13, as MLX's server needs (macOS's own Python is older); the lock's review settles the list.
  PYTHONS = %w[
    /opt/homebrew/bin/python3.13 /opt/homebrew/bin/python3.12
    /Library/Frameworks/Python.framework/Versions/3.13/bin/python3
    /Library/Frameworks/Python.framework/Versions/3.12/bin/python3
    /usr/local/bin/python3.13 /usr/local/bin/python3.12
  ].freeze

  # How far past its default port the decider looks for a free one.
  PORT_SPAN = 20

  # How long the model may take to load before the server answers, in seconds.
  START_WAIT = 300

  # The lock in force: LOCK, which a test replaces with a file of its own.
  cattr_accessor :lock_file, default: LOCK

  class << self
    # Whether every package is pinned: a lock with packages, each line `name==version --hash=sha256:…`.
    def pinned?
      lines = packages
      lines.any? && lines.all? { PINNED_LINE.match?(it) }
    end

    def packages
      Pathname(lock_file).read.lines.map(&:strip).reject { it.empty? || it.start_with?("#") }
    rescue Errno::ENOENT
      []
    end

    def lock_digest
      Digest::SHA256.hexdigest(packages.join("\n"))
    end
  end

  def initialize(runtime)
    @runtime = runtime
  end

  def folder = machine.data_dir.join(FOLDER)

  def venv = folder.join("venv")

  def python = venv.join("bin/python").to_s

  def model_dir = folder.join("model")

  def env_file = folder.join(ENV_FILE)

  # Held by Brain's server for its whole life. Kept beside the venv, never in it, so remaking the venv never removes it.
  def server_lock = folder.join(SERVER_LOCK)

  def port
    @runtime.state.decider_port || @runtime.profile.decider_port
  end

  # Where the decider answers, as the Core reaches it.
  def url
    "http://127.0.0.1:#{port}"
  end

  # Installed when the marker the last step writes names the lock and the revision in force, and the venv runs: a
  # killed install, or a Brain that pins another lock or revision, reads as not installed.
  def installed?
    marker = JSON.parse(folder.join(MARKER).read)
    marker.is_a?(Hash) && marker["revision"] == REVISION && marker["lock"] == self.class.lock_digest && machine.executable?(python)
  rescue Errno::ENOENT, JSON::ParserError
    false
  end

  # Whether Brain's server is alive, up or still loading its model: a process holds its lock.
  def running?
    machine.lock_held?(server_lock)
  end

  # Whether the owner's configuration still chooses this runtime's local decider.
  def chosen? = @runtime.local_decider?

  # Whether a server answers on the decider's port: any HTTP answer, as nothing of the owner's is sent. Only with the
  # lock held (`running?`) is it Brain's; the jobs' last step, a real judgement, checks the rest (the real-machine run
  # pins a probe of the server's own).
  def serving?
    response = Outbound.request("memory.decider", "#{url}/v1/systemone", payload_class: "none", timeout: 5)
    response.is_a?(Net::HTTPResponse)
  rescue Timeout::Error, SystemCallError, SocketError, IOError, OpenSSL::SSL::SSLError
    false
  end

  # The key the Core puts on the way to the local decider. Raises Run::Failure when the file is there but cannot be
  # read, or holds no key; nil when there is no file yet.
  def key
    line = env_file.read.lines.find { it.start_with?("#{KEY_VARIABLE}=") }
    value = line&.delete_prefix("#{KEY_VARIABLE}=")&.strip
    value.presence&.start_with?(KEY_PREFIX) ? value : raise(Run::Failure, I18n.t("memory.runtime.failures.decider_key_unreadable"))
  rescue Errno::ENOENT
    nil
  rescue SystemCallError, IOError
    raise Run::Failure, I18n.t("memory.runtime.failures.decider_key_unreadable")
  end

  # --- install

  # The venv's own Python once it runs; before, a Python 3.12 or 3.13, by its fixed path. A venv whose Python went
  # away (an upgrade of Homebrew's) no longer runs, and is made again, cleared (`create_venv`).
  def find_python
    installable!
    if machine.executable?(python)
      python
    else
      PYTHONS.find { supported_python?(it) } || raise(Run::Failure, I18n.t("memory.runtime.failures.decider_python_missing"))
    end
  end

  # A venv whose Python does not run is an install to do again: the marker goes first, so a step killed after it reads
  # as not installed, and the venv is made whole (`--clear`: a dangling `bin/python` is replaced, never kept). The model
  # and the lock are outside it.
  def create_venv
    installable!
    unless machine.executable?(python)
      folder.mkpath
      folder.chmod(0o700)
      FileUtils.rm_f(folder.join(MARKER))
      @runtime.run! find_python, "-I", "-m", "venv", "--clear", venv.to_s, timeout: 300, failure: :decider_venv_failed, env: environment
    end
  end

  def install_packages(again: false)
    installable!
    unless installed? && !again
      raise Run::Failure, I18n.t("memory.runtime.failures.decider_packages_failed") unless machine.executable?(python)

      @runtime.run! python, "-I", "-m", "pip", "install", "--disable-pip-version-check", "--no-input", "--require-hashes",
        "--only-binary=:all:", "--no-deps", "--requirement", self.class.lock_file.to_s, timeout: 3_600, failure: :decider_packages_failed, env: environment
    end
  end

  def download_model(again: false)
    installable!
    unless installed? && !again
      @runtime.run! venv.join("bin/hf").to_s, "download", REPOSITORY, "--revision", REVISION, "--local-dir", model_dir.to_s,
        timeout: 7_200, failure: :decider_model_failed, env: environment
    end
  end

  # The server package from the model's own folder at the pinned revision, offline, then the marker: the install is
  # done only once this is on disk.
  def install_server
    installable!
    unless installed?
      @runtime.run! python, "-I", "-m", "pip", "install", "--disable-pip-version-check", "--no-input", "--no-index", "--no-deps",
        "--no-build-isolation", model_dir.join("serving").to_s, timeout: 600, failure: :decider_packages_failed, env: environment
      write_atomically(folder.join(MARKER), JSON.generate(revision: REVISION, lock: self.class.lock_digest, model: MODEL))
    end
  end

  # Brain's own key, made once; one that is there is kept, and one that cannot be read refuses.
  def ensure_key
    supported!
    write_atomically(env_file, "#{KEY_VARIABLE}=#{KEY_PREFIX}#{SecureRandom.urlsafe_base64(32)}\n") if key.nil?
  end

  # --- start

  # Starts Brain's server unless it runs. One that holds the lock is Brain's, up or still loading its model: the start
  # waits for it and never spawns a second (which would keep another copy of the model in memory, with Brain's key).
  # Otherwise it spawns one on its port while free, or the next free one, and waits until it answers or exits.
  def start(move: false)
    supported!
    raise Run::Failure, I18n.t("memory.runtime.failures.decider_missing") unless installed?
    return wait_for_loading if running?

    raise Run::Failure, I18n.t("memory.runtime.failures.decider_key_unreadable") if key.nil?

    chosen = chosen_port(move: move)
    @runtime.state.update(decider_port: chosen)

    child = machine.spawn_detached([ python, "-I", LAUNCHER.to_s, model_dir.to_s, chosen.to_s ],
      env: environment.merge("BRAIN_DECIDER_ENV_FILE" => env_file.to_s, "BRAIN_DECIDER_LOCK" => server_lock.to_s), log: folder.join(LOG))
    raise Run::Failure, I18n.t("memory.runtime.failures.decider_unhealthy") unless child && wait_until(START_WAIT) { !child.alive? || serving? }
    raise Run::Failure, I18n.t("memory.runtime.failures.decider_exited") unless child.alive?
  end

  # --- stop

  # Stops Brain's own server, and nothing else (P5-10c, ADR-0020 item 5). Who holds `server.lock` is asked of the
  # kernel at this moment — never a pid read from a file or remembered — and nothing is signalled before the
  # holder's command line names Brain's launcher and THIS runtime's model folder, so two Brain installs on one
  # machine never take each other's server for their own. TERM, a grace, KILL, as every stopped command gets; the
  # stop is done when the lock is free. A server that is not running is a no-op that says so; a port that answers
  # while nobody holds the lock is another program's, and is never touched.
  def stop
    supported!
    raise Run::Skipped, I18n.t("memory.runtime.skips.decider_not_running") unless running?

    machine.stop_group!(holder!)
    unless wait_until(STOP_WAIT) { !machine.lock_held?(server_lock) }
      raise Run::Failure, I18n.t("memory.runtime.failures.decider_stop_failed")
    end
  end

  # --- repair

  def repair(name)
    case name.to_s
    when "decider_start" then start
    when "decider_stop" then stop
    when "decider_port"
      stop if running?
      start(move: true)
    when "decider_model"
      download_model(again: true)
      start
    when "decider_packages"
      install_packages(again: true)
      start
    else raise ArgumentError, "no decider repair #{name.inspect}"
    end
  end

  # What is wrong with the local decider now, if anything: (problem, repair), or nil when all is well. Reads the
  # configuration: a server still running for a decider the owner turned off or replaced is a stop to offer, never
  # a start (ADR-0020 item 2); one still chosen that stopped is started, as before; one serving on a port it had
  # to take at start, while its own is free again, is a move to offer (Q-46's default).
  def diagnose
    if !chosen?
      return [ "decider_still_running", "decider_stop" ] if running?

      return nil
    end

    if !installed? then [ "decider_missing", "decider_install" ]
    elsif !(running? && serving?) then [ "decider_stopped", "decider_start" ]
    elsif moved_port? then [ "decider_port_moved", "decider_port" ]
    end
  end

  private
    def machine = @runtime.machine

    def supported!
      raise Run::Failure, I18n.t("memory.runtime.failures.decider_unsupported") unless machine.platform.apple_silicon?
    end

    def supported_python?(path)
      machine.executable?(path) &&
        @runtime.run(path, "-I", "-c", "import sys; print(sys.version_info >= (3, 12))", timeout: 30).then { it.ok? && it.out.strip == "True" }
    end

    # Nothing installs off Apple Silicon, or from a lock that pins nothing.
    def installable!
      supported!
      raise Run::Failure, I18n.t("memory.runtime.failures.decider_unpinned") unless self.class.pinned?
    end

    # Brain's fixed folders, and pip and Hugging Face kept to the decider's folder: no setting of the owner's applies.
    def environment
      { "PATH" => @runtime.path, "HOME" => machine.home.to_s, "NETRC" => File::NULL, "LANG" => "en_US.UTF-8",
        "PIP_CONFIG_FILE" => File::NULL, "PIP_CACHE_DIR" => folder.join("cache/pip").to_s, "PYTHONNOUSERSITE" => "1",
        "HF_HOME" => folder.join("cache/huggingface").to_s, "HF_HUB_DISABLE_TELEMETRY" => "1" }
    end

    # The port it keeps while free, or the next free one; a move ignores the recorded one (the port repair).
    def chosen_port(move: false)
      return free_port(except: port) if move

      port_allowed?(port) && machine.port_free?(port) ? port : free_port
    end

    def port_allowed?(candidate)
      Memory::Runtime::Compose.port_allowed?(candidate) && candidate != @runtime.state.port
    end

    def free_port(except: nil)
      first = @runtime.profile.decider_port
      (first...first + PORT_SPAN).find { it != except && port_allowed?(it) && machine.port_free?(it) } ||
        raise(Run::Failure, I18n.t("memory.runtime.failures.decider_port_busy"))
    end

    # The holder of the lock, by the kernel's word, twice: once to find it, once immediately before anything is
    # signalled — a pid that died and was reused in between is caught by the second read. Refuses, and signals
    # nothing, when lsof is missing or names nobody, when no process (or more than one) is Brain's launcher
    # serving this runtime's model, and when the command line changed between the reads (ADR-0028).
    def holder!
      openers = machine.open_pids(server_lock)
      refuse_holder!(:decider_holder_unknown) if openers.empty?

      leaders = machine.processes.select do |entry|
        openers.include?(entry.pid) && our_command?(entry.command) && machine.group_leader?(entry.pid)
      end
      refuse_holder!(:decider_foreign_command) if leaders.empty?
      refuse_holder!(:decider_holder_ambiguous) unless leaders.map(&:pid).one?

      holder = leaders.sole.pid
      refuse_holder!(:decider_holder_changed) unless machine.processes.find { it.pid == holder }
        &.then { our_command?(it.command) }

      holder
    end

    def refuse_holder!(cause)
      raise Run::Failure, I18n.t(cause, scope: "memory.runtime.failures")
    end

    # Whether a command line is Brain's launcher serving THIS runtime's model: the mark names any Brain's
    # launcher; the model folder, by its full path, names this Brain's data folder.
    def our_command?(command)
      command.to_s.include?(LAUNCHER_MARK) && command.to_s.include?(model_dir.to_s)
    end

    # Serving, but on a port it had to take at start: the move back is offered while its own port is free again.
    def moved_port?
      recorded = @runtime.state.decider_port
      recorded.present? && recorded != @runtime.profile.decider_port && machine.port_free?(@runtime.profile.decider_port)
    end

    # Brain's own server, still loading: waited for, then a cause of its own, as nothing stops it yet.
    def wait_for_loading
      raise Run::Failure, I18n.t("memory.runtime.failures.decider_loading") unless wait_until(START_WAIT) { serving? }
    end

    def wait_until(seconds)
      (seconds / Memory::Runtime::POLL).times do
        return true if yield
        machine.pause(Memory::Runtime::POLL)
      end
      yield ? true : false
    end

    # Written whole to a draft only the owner reads, synced, and renamed over the old one (pitfall 11).
    def write_atomically(path, text)
      path.dirname.mkpath
      draft = path.sub_ext(".#{SecureRandom.hex(8)}")
      File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        file.chmod(0o600)
        file.write(text)
        file.fsync
      end
      File.rename(draft, path)
      File.open(path.dirname, &:fsync)
    ensure
      FileUtils.rm_f(draft) if draft
    end
end
