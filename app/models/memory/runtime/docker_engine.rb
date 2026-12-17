# The container runtime on Linux and on Windows through WSL2 (spec/05 §1, P0-05, B-05): Docker Engine, installed by
# Docker's own script, pinned by its checksum and fed to the shell from memory, so the bytes checked are the bytes run.
# Installing and starting it need the administrator's password: Brain asks the system for it through polkit's prompt
# (`pkexec`), announced by the step's label before it appears, never through a terminal. A system with no polkit
# agent (a server, a WSL2 without one) cannot show the prompt, and the step says so in plain words.
#
# After the install, the owner joins the `docker` group; the group reaches Brain only at his next session, which the
# failure says when Docker refuses Brain's socket.
class Memory::Runtime::DockerEngine
  def initialize(runtime)
    @runtime = runtime
  end

  def installed?
    docker.present?
  end

  def docker
    @runtime.machine.which("docker", path: @runtime.path)
  end

  # Docker's answer about its daemon, or nil with no `docker` to ask.
  def info
    (program = docker) && @runtime.run(program, "info", "--format", "{{.ServerVersion}}", timeout: 20)
  end

  def running?
    info&.ok? || false
  end

  def install
    script = @runtime.installer.script("docker")

    @runtime.run! pkexec, "/bin/sh", "-s", stdin: script, timeout: 1_800, failure: :installer_broken
    @runtime.run! pkexec, usermod, "-aG", "docker", @runtime.machine.user, timeout: 300, failure: :installer_broken
  end

  def stopped_failure = :runtime_stopped

  def start
    @runtime.run! pkexec, systemctl, "start", "docker", timeout: 300, failure: :runtime_stopped
  end

  private
    def pkexec
      program("pkexec") || raise(Run::Failure, I18n.t("memory.runtime.failures.no_admin_prompt"))
    end

    def usermod
      program("usermod") || raise(Run::Failure, I18n.t("memory.runtime.failures.installer_broken"))
    end

    def systemctl
      program("systemctl") || raise(Run::Failure, I18n.t("memory.runtime.failures.no_service_manager"))
    end

    def program(name)
      @runtime.machine.which(name, path: @runtime.path)
    end
end
