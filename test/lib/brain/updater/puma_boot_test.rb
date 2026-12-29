require "test_helper"
require "open3"
require "support/free_ports"

# config/puma.rb's reconciliation, run as Puma runs it: before any database opens, by renames, and with an exit that never
# makes the service manager start it again and again (spec/08 §5 rule 6).
class Brain::Updater::PumaBootTest < ActiveSupport::TestCase
  include FreePorts

  Killed = Class.new(Exception) # rubocop:disable Lint/InheritException

  setup do
    @installation = FakeInstallation.new
    @job = Brain::Updater::Job.new(@installation.data_dir.join("update"))
    # The new release's folder holds the real config and the updater's library, as an unpacked release does.
    @new = FakeRelease.new("3.0.1")
    @installation.install(@new)
    @folder = @installation.app_dir.join("versions", @new.name)
    FileUtils.mkdir_p(@folder.join("config"))
    FileUtils.cp(Rails.root.join("config/puma.rb"), @folder.join("config/puma.rb"))
    FileUtils.mkdir_p(@folder.join("lib/brain"))
    FileUtils.cp_r(Rails.root.join("lib/brain/updater"), @folder.join("lib/brain/updater"))
    %w[ storage_location phone_port ].each { FileUtils.cp(Rails.root.join("lib/brain/#{it}.rb"), @folder.join("lib/brain/#{it}.rb")) }
  end

  teardown { @installation.remove }

  test "exits 0, not 1, when it cannot settle by renames, so launchd and systemd do not restart it in a loop" do
    kill_after("storage_swapped")
    FileUtils.rm_rf(@installation.data_dir.join("storage"))
    FileUtils.rm_rf(@installation.data_dir.join("update/previous-#{@job.read["id"]}"))

    2.times do
      status, err = boot
      assert_equal 0, status.exitstatus
      assert_match "refusing to start", err
    end
    assert_equal [ "failed", "incomplete" ], @job.read.values_at("status", "rollback")
  end

  test "exits 75 so the service starts `current`, when the switch went back under a Puma that is the new version" do
    kill_after("storage_swapped")

    status, = boot

    assert_equal 75, status.exitstatus
    assert_equal "primary rows", @installation.database
    assert_equal "rolled_back", @job.read["journal"]
  end

  test "exits 0 and waits while the updater is alive in the middle of its swap, opening nothing" do
    kill_after("storage_swapped")
    holder = Brain::Updater::Job.new(@job.path.dirname)
    holder.hold!
    @job.update { it["boot_id"] = Brain::Updater::Boot.id }

    status, err = boot

    assert_equal 0, status.exitstatus
    assert_match "swapping the folders", err
    assert_equal "running", @job.read["status"]
  end

  test "the old version the updater starts on its way back boots, though the updater still holds its lock" do
    broken = FakeRelease.new("3.0.2", breaks: :health)
    @installation.install(broken)
    [ broken.name, "brain-3.0.0-#{Update.platform}" ].each { equip(@installation.app_dir.join("versions", it)) }
    @job.start({ "version" => "3.0.2", "name" => broken.name, "from" => "3.0.0" })
    boots = []
    test = self
    installation = @installation
    @installation.service.define_singleton_method(:restart) do
      # The Puma of the version `current` names, at its start, while this updater lives.
      boots << [ installation.current_name, *test.send(:boot, folder: installation.app_dir.join("current").realpath) ]
      super()
    end

    Brain::Updater::Applier.new(instance: @installation.launcher, job: @job, service: @installation.service, rails: @installation.rails,
      up: -> { @installation.up? }, served_version: -> { @installation.served_version }, sleeper: ->(_) { }, up_timeout: 1).call

    assert_equal [ "rolled_back", "done" ], @job.read.values_at("status", "rollback")
    old = boots.find { |name, _, _| name == "brain-3.0.0-#{Update.platform}" }
    assert old, boots.inspect
    _, _status, err = old
    assert_no_match(/swapping the folders|refusing to start/, err)
    assert_match(/threads/, err, "went past the settle, on to Puma's own settings")
  end

  test "exits 0 when even the job's own file cannot be written while it refuses, so the service manager does not loop (#270)" do
    kill_after("storage_swapped")
    FileUtils.rm_rf(@installation.data_dir.join("storage"))
    FileUtils.rm_rf(@installation.data_dir.join("update/previous-#{@job.read["id"]}"))
    # A full disk: no file may grow, so writing the job's last word raises (EFBIG, as ENOSPC would).
    full_disk = @installation.root.join("full_disk.rb").tap { it.write(%(Signal.trap("XFSZ", "IGNORE")\n)) }

    status, err = boot(env: { "RUBYOPT" => "-r#{full_disk}" }, rlimit_fsize: 0)

    assert_equal 0, status.exitstatus, err
    assert_match "could not be settled now", err
    assert_equal "running", @job.read["status"], "nothing was written"
  end

  test "exits 0 and leaves the journal when the disk refuses a rename now, for the next start to try again (#270)" do
    kill_after("storage_swapped")
    update = @installation.data_dir.join("update")
    before = @job.read.values_at("status", "journal")
    @installation.data_dir.chmod(0o555)

    status, err = boot

    assert_equal 0, status.exitstatus, err
    assert_match(/disk refused a rename|could not be settled now/, err)
    @installation.data_dir.chmod(0o755)
    assert_equal before, Brain::Updater::Job.new(update).read.values_at("status", "journal").then { [ it[0], it[1] == "rolling_back" ? "storage_swapped" : it[1] ] }
    assert_empty update.glob("refused-*"), "a refused rename is no refusal"
  ensure
    @installation.data_dir.chmod(0o755)
  end

  test "settles nothing for a demo, which runs the owner's release on a data folder of its own" do
    kill_after("storage_swapped")
    before = @job.read

    boot(env: { "BRAIN_DEMO" => "1" })

    assert_equal before, @job.read
  end

  # An update inside Brain runs no step of the installer, so an older install gets the window's address here (P8-03b).
  test "the installed Brain registers the window's address each time it starts, with its own folders" do
    link = with_puma(@installation.app_dir.join("current").realpath) { |link| wait_for { link.address } }

    assert_match(/\Abrain-[a-p]{12}\z/, link.address)
    assert_includes link.program.read, "BRAIN_APP_DIR='#{@installation.app_dir}'" if @installation.app_dir.realpath == @installation.app_dir
    assert_includes link.program.read, "/current/bin/brain' start"
  end

  test "a release that is not the one in use, and a demo, register none" do
    with_puma(@folder) { |link| assert_not link.root.exist? }
    with_puma(@installation.app_dir.join("current").realpath, "BRAIN_DEMO" => "1") { |link| assert_not link.root.exist? }
  end

  test "starts, and registers none, where current names a folder that is gone" do
    release = @installation.app_dir.join("current").realpath
    @installation.app_dir.join("current").delete
    @installation.app_dir.join("current").make_symlink(@installation.root.join("gone"))

    with_puma(release) { |link| assert_not link.root.exist? }
  end

  private
    # The real Puma on a free port with an empty app and the release's own config, on a home and a PATH where the system's
    # tools are stand-ins. It is up when it says so, a moment after its hooks ran.
    def with_puma(folder, env = {})
      equip(folder)
      bin, home = %w[ tools home ].map { @installation.root.join(it).tap(&:mkpath) }
      { "lsregister" => "exit 0", "xdg-mime" => %([ "$1" = default ] && echo "$2" >"$HOME/default"; [ "$1" = query ] && cat "$HOME/default"; exit 0),
        "update-desktop-database" => "exit 0", "powershell.exe" => "exit 0" }.each do |name, body|
        bin.join(name).tap { it.write("#!/bin/sh\n#{body}\n") }.chmod(0o755)
      end
      folder.join("probe.ru").write("run ->(_) { [ 200, {}, [] ] }\n")
      environment = { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => @installation.data_dir.to_s, "HOME" => home.to_s, "PORT" => "0", "BRAIN_PHONE_PORT" => free_run.to_s, "LANG" => "C.UTF-8",
        "PATH" => "#{bin}:/usr/bin:/bin", "BUNDLE_GEMFILE" => Rails.root.join("Gemfile").to_s, "BUNDLE_PATH" => ENV["BUNDLE_PATH"], "GEM_HOME" => ENV["GEM_HOME"] }.compact.merge(env)
      preload = Rails.root.join("lib/brain/launcher").then { |lib| %w[ instance runner start_link ].flat_map { |name| [ "-r", lib.join(name).to_s ] } }
      out = @installation.root.join("puma.out")
      pid = Process.spawn(environment, RbConfig.ruby, "-rbundler/setup", *preload, Gem.bin_path("puma", "puma"), "-C", folder.join("config/puma.rb").to_s, folder.join("probe.ru").to_s,
        unsetenv_others: true, chdir: folder.to_s, in: File::NULL, out: out.to_s, err: [ :child, :out ])
      wait_for { out.read.include?("Listening on") } or flunk out.read
      sleep 0.5
      instance = Brain::Launcher::Instance.new(env: environment, home:)
      Brain::Launcher::StartLink.new(instance, runner: Brain::Launcher::Runner.new).tap { yield it }
    ensure
      if pid
        Process.kill("TERM", pid)
        Process.wait(pid)
      end
    end

    def wait_for(seconds: 15)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      until (found = yield)
        return if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        sleep 0.1
      end
      found
    end

    # A release folder that holds the real config/puma.rb and the updater's library, as an unpacked release does.
    def equip(folder)
      FileUtils.mkdir_p(folder.join("config"))
      FileUtils.cp(Rails.root.join("config/puma.rb"), folder.join("config/puma.rb"))
      FileUtils.mkdir_p(folder.join("lib/brain"))
      FileUtils.rm_rf(folder.join("lib/brain/updater"))
      FileUtils.cp_r(Rails.root.join("lib/brain/updater"), folder.join("lib/brain/updater"))
      %w[ storage_location phone_port ].each { FileUtils.cp(Rails.root.join("lib/brain/#{it}.rb"), folder.join("lib/brain/#{it}.rb")) }
    end

    def kill_after(state)
      release = @installation.app_dir.join("versions", @new.name)
      @job.start({ "version" => "3.0.1", "name" => @new.name, "from" => "3.0.0" })
      @job.define_singleton_method(:journal!) { |at| super(at); raise Killed if at == state }
      assert_raises(Killed) do
        Brain::Updater::Applier.new(instance: @installation.launcher, job: @job, service: @installation.service, rails: @installation.rails,
          up: -> { @installation.up? }, served_version: -> { nil }, sleeper: ->(_) { }, up_timeout: 1).call
      end
      assert release.directory?
    end

    # `ruby config/puma.rb` as the new release's Puma would load it: the reconciliation comes first and may end it.
    def boot(folder: @folder, env: {}, **options)
      env = { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => @installation.data_dir.to_s, "PATH" => ENV.fetch("PATH") }.merge(env)
      _, err, status = Open3.capture3(env, RbConfig.ruby, folder.join("config/puma.rb").to_s, unsetenv_others: true, **options)
      [ status, err ]
    end
end
