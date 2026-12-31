require_relative "fake_launcher_runner"

# An installed Brain with the files its installer wrote (the login service's and service.env) for macOS or Linux, and an update waiting to a
# made-up version of years from now, whose own `bin/service-files` shares no code with this one's: only the call and the answer that spec/08
# §5 promises. Everything is in a scratch home, and the service manager is a fake.
class ServiceFilesRig
  HOSTS = { "macos" => "darwin24", "linux" => "linux-gnu" }.freeze
  LABEL = "app.brain3.default"

  # It reads the facts by name, has a setting of its own in each file, and writes none of today's settings in the order of today.
  FUTURE = <<~'RUBY'
    role, *words = ARGV
    fact = words.to_h { |word| word.split("=", 2) }
    abort "unknown" unless %w[service environment].include?(role)
    if role == "environment"
      print "BRAIN_NOVO=1\nPORT=#{fact["port"]}\nBRAIN_DATA_DIR=#{fact["data_dir"]}\nPATH=#{File.dirname(fact["ruby"])}:/usr/bin\n"
    elsif fact["system"] == "macos"
      print "<plist><dict><key>Label</key><string>#{fact["label"]}</string><key>Nice</key><integer>5</integer>",
        "<key>ProgramArguments</key><array><string>#{fact["ruby"]}</string><string>#{fact["app_dir"]}/current/bin/rails</string><string>server</string></array>",
        "<key>EnvironmentVariables</key><dict><key>BRAIN_DATA_DIR</key><string>#{fact["data_dir"]}</string></dict></dict></plist>\n"
    else
      print "[Service]\nNice=5\nWorkingDirectory=#{fact["app_dir"]}/current\nEnvironment=\"BRAIN_DATA_DIR=#{fact["data_dir"]}\"\n",
        "ExecStart=\"#{fact["ruby"]}\" \"#{fact["app_dir"]}/current/bin/rails\" server\n"
    end
  RUBY

  # `seen` is what both files held each time a Brain just started was asked whether it answers.
  attr_reader :installation, :system, :logged, :job, :release, :seen

  # A disk that takes no rename onto `path`: the `tries` that meet it, counted from 1.
  class Refusing < RestoreRig::CountingDisk
    def initialize(path, tries)
      super()
      @path, @tries, @asked = path.to_s, tries, 0
    end

    def rename(from, to)
      raise Errno::EACCES if to.to_s == @path && @tries.cover?(@asked += 1)

      super
    end
  end

  # One that lets nobody replace `path`: it answers so at the rename that is tried on a second name of the file.
  class Closed < RestoreRig::CountingDisk
    def initialize(path, error)
      super()
      @path, @error = path.to_s, error
    end

    def rename(from, to) = to.to_s.start_with?(@path) ? raise(@error) : super
  end

  # A disk that takes no new file beside the service's.
  class Full < RestoreRig::CountingDisk
    def initialize(error)
      super()
      @error = error
    end

    def sync(file) = file.path.end_with?(".partial") ? raise(@error) : super
  end

  # `asks` is the program the new version carries; `without` leaves out what an older installer did not write.
  def initialize(system, breaks: nil, asks: FUTURE, without: [], service: true)
    @system, @logged, @seen = system, [], []
    @installation = FakeInstallation.new
    @mine = Brain::Launcher::ServiceFiles.from(words)
    @job = open_job
    write(instance.service_env_path, @mine.text("environment", without:))
    write(service_path, @mine.text("service", without:)) if service
    @before = texts
    release = FakeRelease.new("3.0.1", breaks:)
    job.start({ "version" => release.version, "name" => release.name, "from" => "3.0.0" })
    installation.install(release)
    @release = installation.app_dir.join("versions", release.name)
    @release.join("bin/service-files").write(asks) if asks
  end

  def words
    [ "system=#{system}", "label=#{LABEL}", "data_dir=#{installation.data_dir}", "app_dir=#{installation.app_dir}", "port=8791", "ruby=#{RbConfig.ruby}" ]
  end

  def instance
    @instance ||= Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => installation.data_dir.to_s, "BRAIN_APP_DIR" => installation.app_dir.to_s },
      home: installation.root.join("home"), host_os: HOSTS.fetch(system), kernel_release: "6.8.0")
  end

  def service_path = instance.service_file(LABEL)
  def paths = { "service" => service_path, "environment" => instance.service_env_path }
  def texts = paths.transform_values { |path| path.binread if path.exist? }
  # Both files as the installer left them, or as the version that comes writes them.
  attr_reader :before
  def after = @after ||= paths.keys.to_h { |role| [ role, ask(role, *words).out ] }

  def remove = installation.remove
  def open_job(durable: RestoreRig::CountingDisk.new) = Brain::Updater::Job.new(installation.data_dir.join("update"), boot: -> { "boot-1" }, durable:)

  # The new version's program in a Ruby of its own, as bin/brain-updater runs it.
  def ask(*) = Brain::Launcher::Runner.new.run(RbConfig.ruby, "--disable-gems", release.join("bin/service-files"), *)

  def environment = Brain::Launcher::Service.new(instance, runner: FakeLauncherRunner.new, up: -> { true }).environment
  def plan = Brain::Updater::ServicePlan.for(instance:, environment:, ask: method(:ask))

  # The updater of the version that leaves.
  def apply(job: self.job, durable: RestoreRig::CountingDisk.new, plan: nil)
    found = plan || self.plan
    Brain::Updater::Applier.new(instance: installation.launcher, job:, service: installation.service, rails: installation.rails,
      up: -> { seen << texts; installation.up? }, served_version: -> { installation.served_version }, log: ->(line) { logged << line }, sleeper: ->(_) { }, up_timeout: 0, durable:,
      service_plan: ->(_release) { found }).call
    self.job.read
  end

  # Brain's next start, before it opens a database.
  def start(boot: "another", durable: RestoreRig::CountingDisk.new)
    Brain::Updater::Reconciliation.new(data_dir: installation.data_dir, app_dir: installation.app_dir, boot: -> { boot }, durable:, log: ->(line) { logged << line }).call
  end

  def new_version? = installation.current_name == release.basename.to_s

  # Nothing of a move is left beside the files.
  def leftovers = paths.values.flat_map { |path| path.dirname.glob("*.partial") }

  def in_child
    pid = fork do
      yield
    ensure
      Process.exit!(0)
    end
    Process.wait2(pid).last
  end

  private
    def write(path, text)
      path.dirname.mkpath
      path.binwrite(text)
      path.chmod(0o600)
    end
end
