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

  # `scratch` is the home anywhere but an installed Brain: the checkout's own, or a test's.
  def initialize(scratch: Rails.root.join(SCRATCH))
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
  # (Memory::Runtime::Machine#run).
  def run(argv, env:, timeout:, stdin: nil)
    runner.run(argv, env:, timeout:, stdin:)
  end

  private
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
