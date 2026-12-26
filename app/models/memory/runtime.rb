# The memory runtime (B-04, spec/05 §1): everything local memory needs on this machine, put there and kept there by
# Brain, each dependency through the same five steps, detect → install → start → verify → repair, every one a step of a
# live job (Memory::Runtime::Kinds) with a plain cause when it fails, and no terminal command anywhere.
#
# - The container runtime: OrbStack on a Mac, Docker Engine on Linux and WSL2 (OrbStack, DockerEngine).
# - Local embeddings: LM Studio's headless runtime serving `bge-m3` (LmStudio), when the embeddings slot is local (Q-03).
# - Brain's own Compose project, `brain3-memory` (Compose): Hindsight at its pinned digest, on a loopback port that is
#   the default (8890) or the next free one, its `HINDSIGHT_API_*` variables from the env file (Memory::EnvFile), written
#   just before the container is created and removed once it is up. Every change to the container or its volumes holds
#   the project's lock (Lock), and a second worker is told the server is busy.
# - The local decider (Mlx, P5-08): on a Mac with Apple Silicon, when the owner chose it, Hindsight's decider model on
#   MLX, hash-locked and pinned, on a loopback port of its own, with jobs of its own (`decider_*`), and a stop of its
#   own (P5-10c): the server the owner turned off or replaced is stopped by the holder of its lock, asked of the
#   kernel at stop time, and its command line checked before anything is signalled.
# - The verify sequence: health → the bank (created if missing) → a test document stored → recalled → deleted, asked of
#   the memory provider that is on (MemoryProvider `check`), at the port the runtime picked. In full mode Hindsight
#   checks the LLM's key itself as it starts, and a refused key leaves it unhealthy.
#
# What it reads of the machine and the commands it runs go through `machine` (Machine), which tests replace with a fake.
class Memory::Runtime
  SERVICE = "hindsight"

  # Where the server lives: the installed Brain's Compose project and ports, or, in development, a project of its own
  # (`brain-dev`, a container of its own name, compose.dev.yaml) on ports far from the installed Brain's, so a checkout
  # never names, recreates or talks to the installed Brain's server (bin/memory-dev). Tests run the installed shape, on
  # a fake machine.
  # The local decider (Mlx) has its own ports, below the server's span.
  Profile = Data.define(:project, :default_port, :files, :decider_port)
  INSTALLED = Profile.new(project: "brain3-memory", default_port: 8890, files: [ Compose::FILE ], decider_port: 8870)
  DEVELOPMENT = Profile.new(project: "brain-dev", default_port: 18890, files: [ Compose::FILE, Compose::DEV_FILE ], decider_port: 18870)

  # How far past its default port the server looks for a free one.
  PORT_SPAN = 100

  # The repairs (spec/05 §1), each a live job of its own: the fix, then the verify sequence.
  REPAIRS = %w[ start_runtime start_server pull recreate rollback port start_lm_studio model ].freeze

  # What a watch finds, worst first, and the job that fixes it: the install, or a repair.
  Diagnosis = Data.define(:problem, :repair) do
    def ok? = problem.nil?
  end

  MAC_PATH = %w[ /usr/local/bin /opt/homebrew/bin /usr/bin /bin /usr/sbin /sbin ].freeze
  LINUX_PATH = %w[ /usr/local/bin /usr/bin /bin /usr/sbin /sbin ].freeze

  # Causes read from a command's output (spec/05 §1, "the failure causes"), checked in order; the output itself is
  # never shown, as it names paths and commands (L-07).
  CAUSES = {
    disk_full: /no space left on device/i,
    port_busy: /port is already allocated|address already in use|bind: .*(in use|denied)/i,
    runtime_permission: /permission denied.*docker\.sock|docker\.sock.*permission denied/i,
    runtime_stopped: /cannot connect to the docker daemon|is the docker daemon running|docker\.sock.*(no such file|connection refused)/i,
    download_interrupted: /unexpected eof|tls handshake timeout|i\/o timeout|connection reset|context deadline exceeded|failed to (copy|fetch|resolve|do request)|toomanyrequests/i
  }.freeze

  # How long each kind of wait may last, in seconds.
  RUNTIME_START_WAIT = 180
  LM_STUDIO_START_WAIT = 90
  SERVER_WAIT = 240
  POLL = 3

  cattr_accessor :machine, default: Memory::Runtime::Machine.new
  cattr_accessor :development, default: Rails.env.development?

  class << self
    def profile
      development ? DEVELOPMENT : INSTALLED
    end

    # Where Hindsight answers: the port the runtime picked, or the default before it picked one.
    def server_url(machine: self.machine)
      "http://127.0.0.1:#{State.new(machine.data_dir).port || profile.default_port}"
    end

    # An image's short digest, Brain's word for it on a card or in words (`d311bdee313f` for a pin by sha256): bare, as
    # the Compose file pins it.
    def short_image(image)
      image.to_s.split("@sha256:").last.first(12)
    end
  end

  attr_reader :machine

  def initialize(machine: self.class.machine, setup: MemorySetup.current)
    @machine = machine
    @setup = setup
  end

  # The folders a command's program is found in: fixed, never Brain's own PATH.
  def path
    folders = mac? ? [ machine.home.join(".orbstack/bin").to_s, *MAC_PATH ] : LINUX_PATH
    folders.join(File::PATH_SEPARATOR)
  end

  def mac?
    machine.platform.kind.in?(%w[ apple_silicon intel_mac ])
  end

  # Runs a program with the environment Brain builds for it, never its own (Machine#run).
  def run(*argv, timeout:, stdin: nil, output: true, env: environment)
    machine.run(argv, env:, timeout:, stdin:, output:)
  end

  # Runs it, and raises Run::Failure with the cause its output names, or `failure`'s.
  def run!(*argv, timeout:, failure:, **options)
    result = run(*argv, timeout:, **options)
    result.ok? ? result : raise(Run::Failure, cause_of(result, failure, privileged: argv.first.to_s.end_with?("/pkexec")))
  end

  def profile
    self.class.profile
  end

  def installer
    Installer.new(machine.data_dir)
  end

  def state
    State.new(machine.data_dir)
  end

  def lock
    Lock.new(machine.data_dir, profile.project)
  end

  def container_runtime
    @container_runtime ||= mac? ? OrbStack.new(self) : DockerEngine.new(self)
  end

  def lm_studio
    @lm_studio ||= LmStudio.new(self)
  end

  def decider
    @decider ||= Mlx.new(self)
  end

  # The decider runs on this machine only when memory runs and the owner chose the local one, on Apple Silicon (N-11).
  def local_decider?
    @setup.runs?("decider") && @setup.provider_of("decider") == "local" && machine.platform.apple_silicon?
  end

  # --- detect and install

  def install_runtime
    container_runtime.install unless container_runtime.installed?
  end

  # A runtime that runs but refuses Brain (Linux, before the owner's next session puts him in the `docker` group) is not
  # started again, which would ask for his password for nothing: the cause says what to do.
  def start_runtime
    info = container_runtime.info
    if info.nil? || !info.ok?
      raise Run::Failure, cause_of(info, :runtime_stopped) if info && CAUSES[:runtime_permission].match?(info.out)

      container_runtime.start
      unless wait_until(RUNTIME_START_WAIT) { container_runtime.running? }
        refused = container_runtime.info.then { it && CAUSES[:runtime_permission].match?(it.out) }
        raise Run::Failure, I18n.t(refused ? :runtime_permission : container_runtime.stopped_failure, scope: "memory.runtime.failures")
      end
    end
  end

  # Embeddings run on this machine only when the owner left the embeddings slot local (Q-03); otherwise LM Studio is
  # not Brain's business, and its steps have nothing to do.
  def local_embeddings?
    @setup.runs?("embeddings") && @setup.provider_of("embeddings") == "local"
  end

  def install_lm_studio
    if local_embeddings? && !lm_studio.serving_model? && !lm_studio.installed?
      lm_studio.install
    end
  end

  def download_model(again: false)
    if local_embeddings? && (again || (!lm_studio.serving_model? && !lm_studio.downloaded?))
      raise Run::Failure, I18n.t("memory.runtime.failures.lm_studio_missing") unless lm_studio.installed?

      lm_studio.download
    end
  end

  def start_lm_studio
    if local_embeddings? && !lm_studio.serving?
      raise Run::Failure, I18n.t("memory.runtime.failures.lm_studio_missing") unless lm_studio.installed?

      lm_studio.start
      raise Run::Failure, I18n.t("memory.runtime.failures.lm_studio_stopped") unless wait_until(LM_STUDIO_START_WAIT) { lm_studio.serving? }
    end
  end

  # --- the server

  # Pulls the image to run: `current_image`, unless a caller names another (only the update does, P5-10g: the file's pin).
  def pull_image(image: current_image)
    holding_lock do
      compose = compose(port: state.port || profile.default_port, image:)
      local_docker!(compose)
      docker! compose, "pull", SERVICE, timeout: 1_800, failure: :download_interrupted
    end
  end

  # Creates or starts the container on its port, with the owner's current settings, and waits for it to be healthy.
  # `recreate` makes a new container even when nothing changed; `move` takes another free port; `rollback` the image
  # before the current one, which a caller may name (the update names the image its run replaced). Without `image`, a
  # rollback goes to the previous image and anything else runs `current_image`. Another image than the one that was here is
  # written down before its container meets the database: a start cut there never goes back to the one before by itself. So are
  # the settings it is created with, beside those of the one that was here (Memory::ServerSetup), and other settings make another
  # container. What the sync held for the old ones goes once it is up.
  def start_server(recreate: false, move: false, rollback: false, image: nil)
    holding_lock do
      image ||= rollback ? previous_image! : current_image
      port = move ? free_port(except: state.port) : chosen_port
      made_with = Memory::ServerSetup.record(@setup)
      withheld = Memory.withheld?
      env_file = Memory::EnvFile.new(setup: @setup, path: machine.data_dir.join(Memory::EnvFile::FILE_NAME))

      begin
        env_file.write
        fresh = recreate || move || rollback || image != state.image || port != state.port || state.made_with != [ made_with ]
        compose = compose(port:, image:, env_file: env_file.path)
        local_docker!(compose)
        remember(port:, image:, rollback:) if image != state.image && (state.image || image != Compose::PINNED_IMAGE)
        about_to_make(made_with)
        docker! compose, "up", "--detach", "--wait", "--wait-timeout", SERVER_WAIT.to_s,
          *("--force-recreate" if fresh), SERVICE, timeout: SERVER_WAIT + 600, failure: :server_unhealthy
      ensure
        env_file.remove
      end

      remember(port:, image:, rollback:)
      state.update(made_with: [ made_with ])
      Memory::Sync.request_later if withheld
    end
  end

  # The container's state, from Compose: :missing, :exited, :starting, :unhealthy, :healthy or :running (up with no
  # health reported yet). Asks Docker, never Hindsight.
  def server_status
    container = server_container
    if container.nil? then :missing
    elsif container["State"] != "running" then :exited
    else container["Health"].presence&.to_sym.then { it.in?(%i[ healthy unhealthy starting ]) ? it : :running }
    end
  end

  # Docker may be pointed at another machine (a remote context): the owner's memory never runs there.
  def local_docker!(compose)
    unless compose.environment.key?("DOCKER_HOST")
      endpoint = run(docker_program, "context", "inspect", "--format", "{{.Endpoints.docker.Host}}", timeout: 20, env: compose.environment)
      raise Run::Failure, cause_of(endpoint, :remote_runtime) unless endpoint.ok?
      raise Run::Failure, I18n.t("memory.runtime.failures.remote_runtime") unless endpoint.out.strip.start_with?("unix://")
    end
  end

  # --- verify

  # One check of the verify sequence (MemoryProvider::CHECKS), asked of the memory provider that is on, at the port
  # the runtime picked.
  def check(name)
    entry = Memory.provider or raise Run::Failure, I18n.t("memory.runtime.failures.memory_off")
    provider = entry.attributes.fetch(:provider).constantize
    raise Run::Failure, I18n.t("memory.runtime.failures.provider_cannot_check") unless provider.respond_to?(:check)

    provider.check(name.to_s, server: self.class.server_url(machine:))
  rescue Brain::Extensions::MemoryProvider::Unavailable => error
    raise Run::Failure, error.message
  end

  # --- repair

  def repair(name)
    case name.to_s
    when "start_runtime" then start_runtime
    when "start_server" then start_server
    when "pull"
      pull_image
      start_server(recreate: true)
    when "recreate" then start_server(recreate: true)
    when "rollback" then start_server(rollback: true)
    when "port" then start_server(move: true)
    when "start_lm_studio" then start_lm_studio
    when "model" then download_model(again: true)
    else raise ArgumentError, "no repair #{name.inspect}"
    end
  end

  # --- watch

  # What is wrong now, if anything, and the job that fixes it. Reads Docker and LM Studio; changes nothing. Reparar, the memory
  # server's own, leaves the decider to Saúde.
  def diagnose(decider: true)
    if !container_runtime.installed? then Diagnosis.new(problem: "runtime_missing", repair: "install")
    elsif !container_runtime.running? then Diagnosis.new(problem: "runtime_stopped", repair: "start_runtime")
    else diagnose_server(decider:)
    end
  rescue Run::Failure
    Diagnosis.new(problem: "runtime_stopped", repair: "start_runtime")
  end

  private
    def environment
      { "PATH" => path, "HOME" => machine.home.to_s, "LANG" => "en_US.UTF-8" }
    end

    # pkexec answers 126 when the owner dismissed its prompt, and 127 when the system would not let him authorize. A step
    # it ran that outlived its deadline has a root child Brain may not signal, so it may still be running.
    def cause_of(result, failure, privileged: false)
      cause = if result.timed_out? then privileged ? :timed_out_unstopped : :timed_out
      elsif privileged && result.code.in?([ 126, 127 ]) then :admin_refused
      else CAUSES.find { |_, pattern| pattern.match?(result.out.to_s) }&.first || failure
      end

      I18n.t(cause, scope: "memory.runtime.failures")
    end

    # Whether the condition came true within the seconds, asked every POLL seconds.
    def wait_until(seconds)
      (seconds / POLL).times do
        return true if yield
        machine.pause(POLL)
      end
      yield ? true : false
    end

    def holding_lock(&)
      lock.hold(&)
    rescue Lock::Busy
      raise Run::Failure, I18n.t("memory.runtime.failures.busy")
    end

    def compose(port:, image:, env_file: nil)
      files = [ *profile.files, (Compose::FULL_FILE if @setup.mode == "full") ].compact
      Compose.new(project: profile.project, directory: machine.data_dir, files:, port:, image:, env_file:, home: machine.home, path:)
    end

    def docker_program
      container_runtime.docker || raise(Run::Failure, I18n.t("memory.runtime.failures.runtime_missing"))
    end

    def docker(compose, *command, timeout:)
      run(docker_program, *compose.arguments(*command), timeout:, env: compose.environment)
    end

    def docker!(compose, *command, timeout:, failure:)
      result = docker(compose, *command, timeout:)
      result.ok? ? result : raise(Run::Failure, cause_of(result, failure))
    end

    # The image to run: the one the server here runs, whatever Brain pins now, or the pin where there was none. A new
    # version may change how the database is stored, so only Atualizar, which keeps a copy first, moves a server (#392).
    # With the state file lost, its container says which it runs.
    def current_image
      if Compose::IMAGE.match?(state.image.to_s) then state.image
      elsif (container = server_container) then image_of(container)
      else Compose::PINNED_IMAGE
      end
    end

    def image_of(container)
      container["Image"].to_s[Compose::IMAGE] || raise(Run::Failure, I18n.t("memory.runtime.failures.unknown_version"))
    end

    # The server's container as Compose lists it, stopped or not, or nil. The image only fills the file in: listing starts none.
    def server_container
      listed = docker(compose(port: state.port || profile.default_port, image: Compose::PINNED_IMAGE), "ps", "--all", "--format", "json", timeout: 30)
      raise Run::Failure, cause_of(listed, :runtime_stopped) unless listed.ok?

      containers_in(listed.out).find { it["Service"] == SERVICE }
    end

    def previous_image!
      image = state.previous_image
      Compose::IMAGE.match?(image.to_s) ? image : raise(Run::Failure, I18n.t("memory.runtime.failures.no_previous_image"))
    end

    # The port the server keeps: its own while free or while its container holds it; otherwise the next free one.
    def chosen_port
      port = state.port || profile.default_port

      if Compose.port_allowed?(port) && (machine.port_free?(port) || server_status.in?(%i[ healthy running starting unhealthy ]))
        port
      else
        free_port(except: port)
      end
    end

    def free_port(except: nil)
      (profile.default_port...profile.default_port + PORT_SPAN).find { it != except && Compose.port_allowed?(it) && machine.port_free?(it) } ||
        raise(Run::Failure, I18n.t("memory.runtime.failures.port_busy"))
    end

    def remember(port:, image:, rollback:)
      previous = state.image.present? && state.image != image ? state.image : state.previous_image
      state.update(port:, image:, previous_image: (previous unless rollback))
    end

    # Until the container is up it may be the old one or the new. One whose settings Brain never knew stays unknown.
    def about_to_make(record)
      unless Memory::ServerSetup.new(@setup, state:).unknown?
        state.update(made_with: [ *state.made_with, record ].uniq)
      end
    end

    # Compose prints one JSON object per line (2.21 and later) or one array (before), among its warnings. A list it cut is
    # not one with no server in it.
    def containers_in(out)
      out.lines.map(&:strip).grep(/\A[\[{]/).flat_map { Array.wrap(JSON.parse(it)) }.grep(Hash)
    rescue JSON::ParserError
      raise Run::Failure, I18n.t("memory.runtime.failures.unknown_version")
    end

    def diagnose_server(decider:)
      case server_status
      when :missing then Diagnosis.new(problem: "server_missing", repair: "install")
      when :exited then Diagnosis.new(problem: "server_stopped", repair: "start_server")
      when :unhealthy then Diagnosis.new(problem: "server_unhealthy", repair: "recreate")
      else diagnose_lm_studio(decider:)
      end
    end

    # LM Studio is asked once per look: one line in the egress register, listed as local.
    def diagnose_lm_studio(decider:)
      models = lm_studio.served_models if local_embeddings?

      if !local_embeddings? then diagnose_settings(decider:)
      elsif models.nil? && !lm_studio.installed? then Diagnosis.new(problem: "lm_studio_missing", repair: "install")
      elsif models.nil? then Diagnosis.new(problem: "lm_studio_stopped", repair: "start_lm_studio")
      elsif models.exclude?(LmStudio::MODEL) then Diagnosis.new(problem: "model_missing", repair: "model")
      else diagnose_settings(decider:)
      end
    end

    # The server here is not the one his choice would create; or Brain does not know what it was created with, which hides nothing
    # the watch mends by itself, so it comes last.
    def diagnose_settings(decider:)
      if Memory::ServerSetup.new(@setup, state:).stale? then Diagnosis.new(problem: "settings_stale", repair: "recreate")
      elsif decider && !(found = diagnose_decider).ok? then found
      elsif state.made_with.empty? then Diagnosis.new(problem: "settings_unknown", repair: "recreate")
      else Diagnosis.new(problem: nil, repair: nil)
      end
    end

    # The local decider, once the server and its embeddings are well — or one that still runs for a decider the
    # owner no longer chose, which the stop is for.
    def diagnose_decider
      problem, repair = (decider.diagnose if local_decider? || decider.running?)
      Diagnosis.new(problem:, repair:)
    end
end
