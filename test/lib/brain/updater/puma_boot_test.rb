require "test_helper"
require "open3"

# config/puma.rb's reconciliation, run as Puma runs it: before any database opens, by renames, and with an exit that never
# makes the service manager start it again and again (spec/08 §5 rule 6).
class Brain::Updater::PumaBootTest < ActiveSupport::TestCase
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
    FileUtils.cp(Rails.root.join("lib/brain/storage_location.rb"), @folder.join("lib/brain/storage_location.rb"))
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

  private
    # A release folder that holds the real config/puma.rb and the updater's library, as an unpacked release does.
    def equip(folder)
      FileUtils.mkdir_p(folder.join("config"))
      FileUtils.cp(Rails.root.join("config/puma.rb"), folder.join("config/puma.rb"))
      FileUtils.mkdir_p(folder.join("lib/brain"))
      FileUtils.rm_rf(folder.join("lib/brain/updater"))
      FileUtils.cp_r(Rails.root.join("lib/brain/updater"), folder.join("lib/brain/updater"))
      FileUtils.cp(Rails.root.join("lib/brain/storage_location.rb"), folder.join("lib/brain/storage_location.rb"))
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
    def boot(folder: @folder)
      env = { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => @installation.data_dir.to_s, "PATH" => ENV.fetch("PATH") }
      _, err, status = Open3.capture3(env, RbConfig.ruby, folder.join("config/puma.rb").to_s, unsetenv_others: true)
      [ status, err ]
    end
end
