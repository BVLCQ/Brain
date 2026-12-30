require "test_helper"
require_relative "../../../support/demo_fixtures"

# The life of a demo, by its real supervisor in a process of its own, over a stand-in for the demo's Brain that starts a
# process of its own and takes no notice of TERM. The real Brain's is Brain::Demo::WholeTest.
class Brain::Demo::SupervisorTest < ActiveSupport::TestCase
  include DemoFixtures

  test "makes the demo ready, and closes it when asked: every process ended, the folder gone, and nothing else touched" do
    bystander = Process.spawn("/bin/sleep", "600", pgroup: true, close_others: true)
    left, other = left_folder, left_folder(key: "c" * 12)
    before = picture_of(@owner)
    folder, supervisor = supervise

    wait_for_ready(folder)
    status, pids = folder.status, pids_of(folder)
    assert_includes Brain::Demo::Supervisor::PORTS, status["port"]
    assert_in_delta Time.now.to_i + 600, status["ends_at"], 120
    assert_equal [ true ] * 3, [ *pids, supervisor.pid ].map { running?(it) }

    folder.ask_to_close
    wait_until("the supervisor to end") { !supervisor.alive? }
    assert_predicate supervisor.value, :success?
    assert_equal [ false ] * 2, pids.map { running?(it) }
    assert_not folder.path.exist?
    assert running?(bystander)
    assert_equal before, picture_of(@owner)
    assert_equal [ true, true ], [ left, other ].map { it.path.exist? }, "sweeping is the program's"
  ensure
    Process.kill("KILL", bystander)
    Process.wait(bystander)
  end

  test "signals only a child it has not reaped, whose number is still its own" do
    folder, supervisor = supervise("dies")
    wait_until("the supervisor to end") { !supervisor.alive? }

    reaped = []
    signals = @base.join("signals").readlines(chomp: true).map(&:split)
    signals.each { |what, pid| what == "reap" ? reaped << pid : assert_not_includes(reaped, pid) }
    assert_equal 4, reaped.uniq.size
    assert_equal reaped.sort, signals.filter_map { |what, pid| pid if what == "kill" }.uniq.sort
    assert_not folder.path.exist?, "its Brain stopped by itself, so the demo is over"
  end

  test "closes by itself when its time is up, and when it is told to end" do
    folder, = supervise(lifetime: 0.1)
    wait_until("its time") { !folder.path.exist? }

    folder, supervisor = supervise
    wait_for_ready(folder)
    Process.kill("TERM", supervisor.pid)
    wait_until("the end") { !supervisor.alive? }
    assert_not folder.path.exist?
  end

  test "a supervisor killed takes its Brain with it, and what it left is found by its lock and deleted" do
    folder, supervisor = supervise
    wait_for_ready(folder)
    pids = pids_of(folder)
    sweep
    assert folder.path.exist?, "one that runs is no leftover"

    Process.kill("KILL", supervisor.pid)
    wait_until("the demo's Brain to end") { !folder.held? }
    # The system frees a dying process's lock a moment before the process is gone.
    wait_until("its processes to be gone") { pids.none? { running?(it) } }
    assert folder.proven?

    sweep
    assert_not folder.path.exist?
  end

  test "a step that fails says which, and leaves the folder to the next look" do
    %w[ brain:install:credentials db:prepare demo:reset server ].zip(%w[ keys database content server ]).each do |command, step|
      folder, supervisor = supervise("fails-at-#{command}")
      wait_until("the supervisor to end") { !supervisor.alive? }

      assert_equal({ "state" => "failed", "step" => step }, folder.status)
      assert_not folder.held?
    end
    sweep
    assert_empty demo_folders
  end

  test "a full disk says which step failed, once it gave its room back, and where no word fits the last one tells it" do
    { "disk-full" => %w[ failed content ], "disk-stays-full" => %w[ preparing database ] }.each do |behaviour, said|
      folder, supervisor = supervise(behaviour)
      wait_until("the supervisor to end") { !supervisor.alive? }

      assert_equal said, folder.status.values_at("state", "step")
      assert_equal [ false, false, true ], [ folder.data.exist?, folder.held?, folder.proven? ]
      assert_equal "failed", ::Demo.new(folder).state
    end
  end

  test "a supervisor killed while it prepares leaves the step it was at to be told" do
    folder, supervisor = supervise("stalls-at-db:prepare")
    wait_until("the database") { folder.data.join("told-db-prepare.json").exist? }
    Process.kill("KILL", supervisor.pid)
    wait_until("the demo's Brain to end") { !folder.held? }

    assert_equal %w[ failed database ], [ ::Demo.new(folder).state, ::Demo.new(folder).step ]
  end

  test "a folder that will not go is a leftover, never a demo that failed to open" do
    folder, supervisor = supervise("will-not-go")
    wait_for_ready(folder)
    Process.kill("TERM", supervisor.pid)
    wait_until("the supervisor to end") { !supervisor.alive? }

    assert_equal [ "ready", true, nil ], [ folder.status["state"], folder.asked_to_close?, ::Demo.new(folder).state ]
    sweep
    assert_not folder.path.exist?
  end

  test "ends when its folder is taken away, which could never ask it to" do
    folder, supervisor = supervise
    wait_for_ready(folder)
    pids = pids_of(folder)
    File.rename(folder.path, @base.join("levada"))
    wait_until("the supervisor to end") { !supervisor.alive? }

    wait_until("its processes to be gone") { pids.none? { running?(it) } }
    assert @base.join("levada/data").exist?, "and deletes nothing of a folder that is not at its place"
  end

  test "tries another port when the first went to another program meanwhile" do
    folder, = supervise("port-taken")
    wait_for_ready(folder)

    assert_equal 2, folder.data.join("tries").size
  end

  test "takes no port of the owner's services, of Brain's own or of the memory servers" do
    known = [ *Memory::Runtime::Compose::RESERVED_PORTS, Brain::Constants::INSTALLED_PORT ]
    known += [ Memory::Runtime::INSTALLED, Memory::Runtime::DEVELOPMENT ].flat_map { [ it.default_port, it.decider_port ] }

    assert_empty known.select { Brain::Demo::Supervisor::PORTS.cover?(it) }
  end

  test "turns the package of a preview on after the bakery is there, which alone has the demo's Brain read packages" do
    folder, lock = Brain::Demo::Folder.create(base: @base, key: "d" * 12)
    folder.package.join("fornadas").mkpath
    assert_equal folder.package.join("fornadas"), folder.previewed
    @started << Demo.spawner.call([ RbConfig.ruby, SUPERVISE, folder.path.to_s, "stays", "600" ], env: Brain::Demo::Environment.supervisor(folder), lock:)
    lock.close
    wait_for_ready(folder)

    told = %w[ demo-reset extensions-preview server ].map { folder.data.join("told-#{it}.json") }
    assert_equal told, told.sort_by(&:mtime)
    assert_empty(told.select { JSON.parse(it.read).key?("BRAIN_CORE_ONLY") })

    plain, = supervise
    wait_for_ready(plain)
    assert_not plain.data.join("told-extensions-preview.json").exist?
    assert_nil plain.previewed
  end

  test "tells the demo's programs only what is named, whatever this process was told" do
    owners = { "RAILS_MASTER_KEY" => "segredo", "SECRET_KEY_BASE" => "segredo", "BRAIN_TOKEN" => "segredo", "OPENAI_API_KEY" => "segredo", "BRAIN_DATA_DIR" => @owner.to_s,
      "BRAIN_APP_DIR" => @owner.to_s, "BRAIN_UPDATE_URL" => "http://127.0.0.1:1", "BRAIN_PREVIEW" => "1", "DATABASE_URL" => "sqlite3:#{@owner}/a", "DOCKER_HOST" => "unix:///x",
      "CLAUDE_CONFIG_DIR" => @owner.to_s, "XDG_CONFIG_HOME" => @owner.to_s, "SSH_AUTH_SOCK" => "/x", "RUBYOPT" => "-W0", "BASH_ENV" => "/x" }
    before = owners.keys.index_with { ENV[it] }
    ENV.update(owners)
    folder, = supervise
    wait_for_ready(folder)

    # What macOS and Ruby's own start give a program that is told nothing.
    given = Open3.capture2({}, RbConfig.ruby, "-e", "print ENV.keys.join(' ')", unsetenv_others: true).first.split
    told = %w[ brain-install-credentials db-prepare demo-reset server ].index_with { JSON.parse(folder.data.join("told-#{it}.json").read) }
    told["supervisor"] = JSON.parse(@base.join("told-supervisor.json").read)
    expected = Hash.new(always = %w[ BOOTSNAP_CACHE_DIR BRAIN_CORE_ONLY BRAIN_DATA_DIR BRAIN_DEMO HOME LANG PATH RAILS_ENV TMPDIR ])
    expected["supervisor"] = %w[ HOME LANG PATH TMPDIR ]
    expected["server"] = always + %w[ BINDING PIDFILE PORT SOLID_QUEUE_IN_PUMA SOLID_QUEUE_SKIP_RECURRING ]
    told.each do |command, environment|
      names = environment.keys - Brain::Demo::Environment::PASSED - given
      assert_equal expected[command].sort, names.sort, command
      assert_empty environment.select { |_, value| value.include?(@owner.to_s) || value.include?("segredo") }
      assert_equal folder.programs.to_s, environment["PATH"], "no program of this computer's but its own" unless command == "supervisor"
      assert_equal [ "1", "127.0.0.1" ], environment.values_at("BRAIN_DEMO", "BINDING") if command == "server"
      environment.slice(*%w[ BRAIN_DATA_DIR HOME TMPDIR BOOTSNAP_CACHE_DIR ]).each { |name, value| assert value.start_with?("#{folder.path}/"), name }
    end
    assert_equal %w[ df ps ], folder.programs.children.map { it.basename.to_s }.sort
  ensure
    ENV.update(before)
  end

  # An installed Brain has its gems in a folder of its own, and a Ruby's own json may be older than the one the lockfile names: Bundler refuses to
  # start over a library that is there already.
  test "gives the demo's programs to Rails, on the leash, with no library loaded that a gem may bring" do
    release = @base.join("release").tap(&:mkpath)
    %w[ bin/brain-demo lib/brain/demo lib/brain/updater ].each { FileUtils.cp_r(Rails.root.join(it), release.join(it).tap { |place| place.dirname.mkpath }) }
    release.join("bin/rails").write("puts [ %i[ JSON Digest FileUtils SecureRandom Net ].select { Object.const_defined?(it) }, Thread.list.size, ARGV ].inspect")
    _, lock = Brain::Demo::Folder.create(base: @base, key: Brain::Demo::Folder.key(@owner))
    leash, held = IO.pipe
    said = IO.popen([ { "PATH" => "/usr/bin:/bin" }, RbConfig.ruby, release.join("bin/brain-demo").to_s, "rails", "db:prepare",
      { unsetenv_others: true, pgroup: true, in: leash, err: %i[ child out ], Brain::Demo::Leash::LOCK_FD => lock } ], &:read)

    assert_equal %([[], 2, ["db:prepare"]]), said.strip, "its own thread, and the one that waits for the leash to go"
  ensure
    [ lock, leash, held ].compact.each(&:close)
  end

  test "the leash refuses a process that does not lead its own group, whose others it would kill" do
    out, status = Open3.capture2e(RbConfig.ruby, "-r", Rails.root.join("lib/brain/demo/leash.rb").to_s, "-e", "Process.setpgid(0, Process.getpgid(Process.ppid)); Brain::Demo::Leash.hold!")

    assert_not status.success?
    assert_match "not the leader", out
  end

  private
    def pids_of(folder) = folder.data.join("pids").read.split.map(&:to_i)

    def sweep
      out, status = Open3.capture2e(RbConfig.ruby, Rails.root.join("bin/brain-demo").to_s, "sweep", @base.to_s, Brain::Demo::Folder.key(@owner))
      assert status.success?, out
    end
end
