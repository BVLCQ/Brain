require "test_helper"
require "open3"

# The two programs a restore's switch runs in, as they run: Puma's config at Brain's start, and `bin/brain-updater restore`.
#
# The program itself is only run here on jobs it refuses before it reaches the service manager: the service it would stop is
# the Brain installed on this machine. A stand-in for each manager stays first on its PATH, and fails the test if it is asked.
class Brain::Updater::Restore::ProgramTest < ActiveSupport::TestCase
  setup do
    @rig = RestoreRig.new
    release = @rig.installation.app_dir.join("current").realpath
    %w[ config lib/brain ].each { release.join(it).mkpath }
    FileUtils.cp(Rails.root.join("config/puma.rb"), release.join("config/puma.rb"))
    FileUtils.cp_r(Rails.root.join("lib/brain/updater"), release.join("lib/brain/updater"))
    FileUtils.cp(Rails.root.join("lib/brain/storage_location.rb"), release.join("lib/brain/storage_location.rb"))
    @puma = release.join("config/puma.rb")
  end

  teardown { @rig.remove }

  test "a start after a cut in the middle goes back before Puma reads its own settings, and says so" do
    cut_at "storage_swapped"

    status, err = boot

    assert_equal @rig.whole("today"), @rig.brain
    assert_match "brain: the last restore was cut short: went back to what was there before.", err
    assert_match(/threads/, err, "went on to Puma's own settings")
    assert_not_equal 75, status.exitstatus
  end

  test "a start after the last rename keeps the restored Brain, and one before the first changes nothing; each says which" do
    { "current_swapped" => [ "copy", "it had finished, and stands" ], "staged" => [ "today", "nothing had changed" ] }.each do |state, (live, words)|
      @rig.prepare
      cut_at state, prepare: false

      _, err = boot

      assert_equal @rig.whole(live), @rig.brain
      assert_match words, err
      FileUtils.rm_rf(@rig.restore)
      @rig.installation.live_bytes.keys.each { |name| SQLite3::Database.new(@rig.data.join("storage", name).to_s) { it.execute("UPDATE rows SET v = 'today'") } }
      FileUtils.rm_rf(@rig.data.join("files"))
      @rig.send(:write_files, @rig.data.join("files"), "today")
    end
  end

  test "exits 0 while a restore switches, and for one it cannot settle, so the service manager does not loop" do
    cut_at "storage_swapped"
    holder = @rig.open_job
    holder.hold!
    status, err = boot
    assert_equal 0, status.exitstatus
    assert_match "a restore is swapping the folders right now", err

    holder.release
    FileUtils.rm_rf(@rig.kept)
    FileUtils.rm_rf(@rig.data.join("storage"))
    2.times do
      status, err = boot
      assert_equal 0, status.exitstatus
      assert_match "refusing to start: the last restore", err
    end
  end

  test "brain-updater restore works on the restore's own job, and refuses a new folder that is no Brain with nothing stopped" do
    @rig.prepare
    link_real_release
    @rig.staged.join("queue.sqlite3").binwrite("x" * 5000)

    program("restore")

    assert_equal [ "failed", "new_data" ], @rig.job.read.values_at("status", "reason"), @rig.restore.join("restore.log").read
    assert_match "restore ended: failed", @rig.restore.join("restore.log").read
    assert_not @rig.data.join("update/job.json").exist?
    assert_equal @rig.whole("today"), @rig.brain
    assert_not @rig.data.join("asked").exist?, "no service manager was asked for anything"
  end

  private
    def cut_at(state, prepare: true)
      @rig.prepare if prepare
      job = @rig.open_job
      job.define_singleton_method(:journal!) { |at| super(at).tap { Process.kill(:KILL, Process.pid) && sleep if at == state } }
      assert_equal 9, @rig.in_child { @rig.switch(job:) }.termsig
    end

    def boot
      env = { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => @rig.data.to_s, "PATH" => ENV.fetch("PATH") }
      _, err, status = Open3.capture3(env, RbConfig.ruby, @puma.to_s, unsetenv_others: true)
      [ status, err ]
    end

    # The release's own bundle checks the new folder, so the release is this checkout, by the version it says it is.
    def link_real_release
      name = "brain-#{Brain::Constants::VERSION}-#{Update.platform}"
      app = @rig.installation.app_dir
      app.join("current").delete
      FileUtils.rm_rf(app.join("versions", name))
      File.symlink(Rails.root, app.join("versions", name))
      File.symlink("versions/#{name}", app.join("current"))
      @rig.job.update { it["plan"].merge!("version" => Brain::Constants::VERSION, "name" => name) }
    end

    def program(*arguments)
      stubs = @rig.data.join("stubs").tap(&:mkpath)
      %w[ launchctl systemctl ].each do |tool|
        stubs.join(tool).write("#!/bin/sh\ntouch '#{@rig.data.join("asked")}'\nexit 1\n")
        stubs.join(tool).chmod(0o755)
      end
      env = { "BRAIN_DATA_DIR" => @rig.data.to_s, "BRAIN_APP_DIR" => @rig.installation.app_dir.to_s, "HOME" => @rig.installation.root.to_s,
        "PATH" => "#{stubs}:#{ENV.fetch("PATH")}", "GEM_HOME" => Gem.dir, "GEM_PATH" => Gem.path.join(":") }
      Open3.capture2e(env, RbConfig.ruby, Rails.root.join("bin/brain-updater").to_s, *arguments, unsetenv_others: true).first
    end
end
