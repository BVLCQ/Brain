# What Configurations › Agentes reads of this machine and runs on it (F-09, spec/07 §6): the home the agents keep their
# files in, the PATH they are found on, the CLI wrapper a registration calls, Brain's data folder, and the one program
# Testar agora starts. Tests hand Harness a fake with a home of its own (test/support/fake_harness_machine.rb), as
# Saúde's tests hand Health::Checks one, so no test reads or writes this computer's agents.
#
# Only an installed Brain works on the owner's own home. A checkout, a test or the bakery-demo preview gets a scratch
# home inside the checkout, with no PATH, so a click on Conectar in development never touches the owner's real agents.
class Harness::Machine
  SCRATCH = "tmp/agents-home"
  # How long the server a registration names gets to answer Testar agora.
  PROBE_TIMEOUT = 30

  # `scratch` is the home anywhere but an installed Brain: the checkout's own, a test's, or one in the demo's data folder,
  # since the release the demo runs from is the owner's.
  def initialize(scratch: (Rails.configuration.x.demo ? Health::Checks.machine.data_dir : Rails.root).join(SCRATCH))
    @scratch = Pathname(scratch)
  end

  def home
    Harness::Home.new(home_path)
  end

  # Whether this is the owner's own home (an installed Brain), or the scratch one.
  def own_home?
    Health::Checks.machine.installed? && !Rails.configuration.x.preview
  end

  # The folders the agents' programs are found in: the login service's PATH on an installed Brain, none elsewhere (the
  # scratch home's agents are found by their folders).
  def path
    own_home? ? ENV["PATH"].to_s : ""
  end

  # The wrapper the registration calls by its absolute path: the installer's (Brain::Launcher::Instance#command_path), or
  # this checkout's own CLI.
  def command
    own_home? ? Brain::Launcher::Instance.new.command_path.to_s : Rails.root.join("bin/brain").to_s
  end

  def executable?(path)
    File.file?(path) && File.executable?(path)
  end

  # Whether the PATH holds the folder of `program`, so an agent's shell finds it by its bare name too.
  def on_path?(program)
    ENV["PATH"].to_s.split(File::PATH_SEPARATOR).include?(File.dirname(program))
  end

  # Brain's data folder, which no config folder may be, hold or sit in (Harness::ConfigFolder).
  def data_dir
    Health::Checks.machine.data_dir
  end

  # This Brain's own address, as a run started by the schedule names it in an MCP config (Harness::Restriction): the
  # installed Brain's recorded port, or the development server's.
  def base_url
    own_home? ? Brain::Launcher::Instance.new.base_url : "http://127.0.0.1:3000"
  end

  # The environment a program Brain starts for an agent gets, besides the agent's config folder: the home, Brain's own
  # PATH (the wrapper finds its Ruby on it) and a UTF-8 locale, since JSON-RPC on stdio is UTF-8 (pitfall 39). Nothing
  # else of Brain's own environment, where keys may live.
  def environment
    { "HOME" => home.root, "PATH" => ENV["PATH"].to_s, "LANG" => "C.UTF-8", "LC_ALL" => "C.UTF-8" }
  end

  # The bakery demo's machine (`demo:reset`): the scratch home emptied, with Claude Code and Codex installed in it, so
  # Agentes highlights them and Conectar writes there. Never the owner's own home.
  def seed_demo
    raise Brain::Error::Usage, "the demo's agents live in the scratch home, never in the owner's" if own_home?

    FileUtils.rm_rf(@scratch)
    [ ".claude", ".codex" ].each { @scratch.join(it).mkpath }
  end

  # Runs a program by its absolute path with exactly `env`, under a deadline, as the memory runtime runs its own
  # (Memory::Runtime::Machine#run). `chdir` is the folder the program runs in: a restricted agent's (Harness::Restriction),
  # which is always one Brain made for it, never a project of the owner's. `lock` is a file it holds with whoever started it.
  def run(argv, env:, timeout:, stdin: nil, chdir: nil, lock: nil)
    runner.run(argv, env:, timeout:, stdin:, chdir:, lock:)
  end

  # A fresh folder inside Brain's own, for a restricted agent to run in (spec/07 §5, \"Where the agent runs\"): nothing of
  # the owner's, so no settings file of a project merges into the run. The caller has it removed once the run is over
  # (Harness::Session), through `remove_work_dir`. In the scratch home it sits under the checkout; an installed Brain keeps
  # it under its data folder.
  def work_dir
    folder = File.join(work_root.to_s, "agents-work", SecureRandom.hex(8))
    FileUtils.mkdir_p(folder)
    File.chmod(0o700, File.join(work_root.to_s, "agents-work"))
    File.chmod(0o700, folder)
    Pathname(folder)
  end

  # Removes a working folder `work_dir` made, and nothing else: only a path of that name is ever removed.
  def remove_work_dir(path)
    unless path.to_s.match?(%r{\A#{Regexp.escape(work_root.to_s)}/agents-work/\h{16}\z})
      raise ArgumentError, "not a working folder Brain made: #{path.inspect}"
    end

    FileUtils.rm_rf(path)
  end

  # The working folders Brain made (work_dir), for the boot sweep to judge (Run.remove_finished_work_dirs): only
  # folders of the name Brain gives them, whatever else may sit beside them; none at all when the OS refuses to list
  # the folder or it is no folder — an unreadable agents-work never aborts a worker's boot.
  def work_dirs
    folder = Pathname(File.join(work_root.to_s, "agents-work"))
    Dir.children(folder).grep(/\A\h{16}\z/).sort.map { folder.join(it) }
  rescue SystemCallError
    []
  end

  private
    # Where working folders live: under the data folder of an installed Brain, under the scratch home elsewhere.
    def work_root
      own_home? ? data_dir : @scratch
    end

    def home_path
      if own_home?
        Dir.home
      else
        @scratch.tap { it.mkpath unless it.directory? }.to_s
      end
    end

    def runner
      @runner ||= Memory::Runtime::Machine.new
    end
end
