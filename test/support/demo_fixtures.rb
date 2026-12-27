# A demo for the tests (P8-04j): a temporary folder of its own to make the demos in, a data folder that stands for the owner's,
# and the real supervisor over a stand-in for the demo's Brain (test/fixtures/files/demo). Whatever a test started is killed
# after it, by the locks' holders it named itself.
module DemoFixtures
  SUPERVISE = Rails.root.join("test/fixtures/files/demo/supervise.rb").to_s

  # Before the test's own `setup`, which runs inside super.
  def before_setup
    @base = Pathname(File.realpath(Dir.mktmpdir("brain-demo-test-", "/tmp")))
    @owner = @base.join("owner").tap { it.mkdir(0o700) }
    @started = []
    super
  end

  def after_teardown
    super
  ensure
    @started.each { |child| kill_if_running(child) }
    demo_folders.each { |folder| folder.ask_to_close if folder.held? && folder.proven? }
    demo_folders.each { |folder| wait_until("#{folder.path.basename} let go") { !folder.held? } }
    FileUtils.rm_rf(@base)
  end

  # One the test already killed may end between the question and the signal: gone is what this wants.
  def kill_if_running(child)
    Process.kill("KILL", child.pid) if child.alive?
  rescue Errno::ESRCH
  end

  def demo_folders = @base.glob("brain-demo-*").select { it.lstat.directory? }.map { Brain::Demo::Folder.new(it) }

  # A folder no supervisor has: what a demo cut short leaves.
  def left_folder(key: Brain::Demo::Folder.key(@owner))
    folder, lock = Brain::Demo::Folder.create(base: @base, key:)
    lock.close
    folder.path.join("data/storage").mkpath
    folder.path.join("data/storage/production.sqlite3").write("padaria")
    folder
  end

  def supervise(behaviour = "stays", lifetime: 600)
    folder, lock = Brain::Demo::Folder.create(base: @base, key: Brain::Demo::Folder.key(@owner))
    @started << Demo.spawner.call([ RbConfig.ruby, SUPERVISE, folder.path.to_s, behaviour, lifetime.to_s ], env: Brain::Demo::Environment.supervisor(folder), lock:)
    [ folder, @started.last ]
  ensure
    lock&.close
  end

  def wait_for_ready(folder) = wait_until("ready") { folder.status["state"] == "ready" }
  def running?(pid) = Brain::Updater::Liveness.alive?(pid)

  def wait_until(what, seconds: 90)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
    until yield
      flunk "waited #{seconds} s for: #{what}" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.05
    end
  end

  # Everything a folder is: each entry's kind, mode, inode, time of change and bytes, by its path inside.
  def picture_of(folder)
    folder = Pathname(folder)
    [ folder, *folder.glob("**/*", File::FNM_DOTMATCH) ].uniq.sort.to_h do |path|
      stat = path.lstat
      [ path.relative_path_from(folder).to_s, [ stat.ftype, stat.mode, stat.ino, stat.mtime, (Digest::SHA256.file(path).hexdigest if stat.file?) ] ]
    end
  end
end
