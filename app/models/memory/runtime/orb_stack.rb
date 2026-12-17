# The container runtime on a Mac (spec/05 §1, P0-05): OrbStack, at the version P0-05 measured. Installing it downloads
# its disk image (Memory::Runtime::Installer), mounts it read-only, checks the app inside by Apple's signature, OrbStack's
# team and Gatekeeper's assessment, copies it to /Applications and lets the image go. Starting it opens the app in the
# background: on its first start macOS asks for the owner's password for its helper and for approval of its network
# extension, which the step's label announces before it runs (the run's step is journaled first).
#
# A Mac that already has Docker Desktop keeps it: Brain installs no second runtime beside it, starts the one that is
# there, and names it when it does not come up. A `docker` command alone, with no app behind it, counts only while it
# answers.
class Memory::Runtime::OrbStack
  APP = "/Applications/OrbStack.app"
  DOCKER_DESKTOP = "/Applications/Docker.app"

  # Where the app is copied before it takes its name, so a copy cut short is never taken for OrbStack.
  STAGING = "/Applications/.OrbStack.app.brain-"

  # OrbStack's Apple developer team (Orbital Labs), read from the app's signature.
  TEAM = "HUAQ24HBR6"

  def initialize(runtime)
    @runtime = runtime
  end

  # OrbStack, Docker Desktop, or a `docker` that answers.
  def installed?
    orbstack? || docker_desktop? || running?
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
    image = @runtime.installer.fetch(pin)
    mount = @runtime.machine.data_dir.join("tmp/installers/orbstack-volume")
    mount.mkpath

    @runtime.run! "/usr/bin/hdiutil", "attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount, image, timeout: 300, failure: :installer_broken
    begin
      copy_checked mount.join("OrbStack.app")
    ensure
      @runtime.run "/usr/bin/hdiutil", "detach", mount, timeout: 120
    end
  ensure
    @runtime.installer.remove(pin)
  end

  # Starts the app that is there; with none, it fails at once rather than wait for a runtime nobody started.
  def start
    if (orb = @runtime.machine.which("orb", path: @runtime.path))
      @runtime.run orb, "start", timeout: 180, output: false
    elsif orbstack?
      @runtime.run "/usr/bin/open", "-g", "-a", APP, timeout: 60, output: false
    elsif docker_desktop?
      @runtime.run "/usr/bin/open", "-g", "-a", DOCKER_DESKTOP, timeout: 60, output: false
    else
      raise Run::Failure, I18n.t("memory.runtime.failures.runtime_missing")
    end
  end

  # The cause when the runtime does not come up, naming the one that is there.
  def stopped_failure
    !orbstack? && docker_desktop? ? :docker_desktop_stopped : :runtime_stopped
  end

  private
    def orbstack?
      @runtime.machine.exist?(APP)
    end

    def docker_desktop?
      @runtime.machine.exist?(DOCKER_DESKTOP)
    end

    def pin
      @runtime.machine.platform.apple_silicon? ? "orbstack_arm64" : "orbstack_amd64"
    end

    def copy_checked(app)
      @runtime.run! "/usr/bin/codesign", "--verify", "--deep", "--strict", app, timeout: 600, failure: :installer_unsigned
      signature = @runtime.run("/usr/bin/codesign", "--display", "--verbose=2", app, timeout: 120)
      raise Run::Failure, I18n.t("memory.runtime.failures.installer_unsigned") unless signature.ok? && signature.out.lines.map(&:strip).include?("TeamIdentifier=#{TEAM}")

      @runtime.run! "/usr/sbin/spctl", "--assess", "--type", "execute", app, timeout: 300, failure: :installer_unsigned
      copy_whole(app)
    end

    # Copies under a staging name, then renames it into place; a copy that fails or is cut short is removed.
    def copy_whole(app)
      staging = "#{STAGING}#{SecureRandom.hex(8)}"
      @runtime.run! "/usr/bin/ditto", app, staging, timeout: 900, failure: :installer_broken
      @runtime.machine.rename(staging, APP)
    rescue Run::Failure, SystemCallError => error
      @runtime.machine.remove_staged(staging)
      error.is_a?(Run::Failure) ? raise : raise(Run::Failure, I18n.t("memory.runtime.failures.installer_broken"))
    end
end
