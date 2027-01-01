require "test_helper"

# Who may apply an update (ADR-0003): the owner, in person. An agent, even relaying him, and an unattended run only look.
class Update::ApplyTest < ActiveSupport::TestCase
  include TaskTestHelper, ActiveJob::TestHelper

  setup do
    @defaults = [ Update::Apply.spawner, Update::Apply.availability, Update::Apply.systemd ]
    # No service manager to ask, on Linux too (RealServiceManager).
    Update::Apply.systemd = -> { false }
    Update::Apply.availability = -> { true }
    Update.state.write("available" => { "version" => "3.99.1", "package" => "brain-3.99.1-#{Update.platform}.tar.gz", "package_url" => "https://github.com/a", "sums_url" => "https://github.com/b" })
  end

  teardown { Update::Apply.spawner, Update::Apply.availability, Update::Apply.systemd = @defaults }

  test "starts for the owner and records an event that declares why it has no undo" do
    assert acting_as(:owner) { Update::Apply.new.save }

    event = Event.find_by!(action: "update_started")
    assert_equal [ "owner", { "from" => Brain::Constants::VERSION, "to" => "3.99.1" } ], [ event.presence, event.particulars ]
    assert Update::Apply.act_of("update_started").irreversible
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { event.undo } }
    assert_includes error.message, "update_started: não se desfaz — voltar à versão anterior perderia o que foi escrito depois da atualização"
    assert_enqueued_jobs 1, only: Update::ApplyJob
  end

  test "refuses an agent, an agent relaying the owner and an unattended run, before anything changes" do
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Update::Apply.new.save } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:relay) { Update::Apply.new.save } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Update::Apply.new.save } }

    assert_not Update.job.read
    assert_empty Event.where(action: "update_started")
    assert_empty enqueued_jobs
  end

  # As launchd ends a job: every process of the job's group, and no other (launchd.plist(5), AbandonProcessGroup).
  test "starts an updater that outlives the end of the service's whole process group" do
    said = Pathname(Dir.mktmpdir("brain-group-")).join("pid")
    updater = nil
    service = fork do
      Process.setpgrp
      @defaults.first.call([ RbConfig.ruby, "--disable-gems", "-e", "File.write(ARGV[0] + '.new', Process.pid); File.rename(ARGV[0] + '.new', ARGV[0]); sleep 60", said ], env: {})
      sleep 60
    ensure
      Process.exit!(0)
    end
    Timeout.timeout(30) { sleep 0.05 until said.exist? }
    updater = said.read.to_i

    Process.kill(:KILL, -service)
    Process.wait(service)

    assert_equal updater, Process.getpgid(updater), "it leads a group of its own"
    assert_equal 1, Process.kill(0, updater)
  ensure
    Process.kill(:KILL, updater) if updater
    FileUtils.rm_rf(said.dirname)
  end

  test "waits for the import of a Brain 2, and for the switch from it" do
    { Brain2::Import::KIND => :importing, Brain2::Switch::KIND => :switching, Brain2::Switch::BACK => :switching }.each do |kind, reason|
      run = acting_as(:owner) { Run.create!(kind:, arguments: {}, presence: "owner", actor_kind: "user") }

      assert_equal I18n.t(reason, scope: "update.errors"), assert_raises(Brain::Error::Validation) { acting_as(:owner) { Update::Apply.new.save } }.message
      assert_nil Update.job.read
      run.delete
    end
  end

  test "waits while a restore switches the folders, and starts the program that does either" do
    Backup::Restore.job.start({ "version" => "3.0.0" })
    assert_match "restauração", assert_raises(Brain::Error::Validation) { acting_as(:owner) { Update::Apply.new.save } }.message
    assert_nil Update.job.read

    spawned = []
    Update::Apply.spawner = ->(argv, env:) { spawned << [ argv.last, env["BRAIN_DATA_DIR"] ] }
    source, Update.app_dir_source = Update.app_dir_source, -> { Pathname("/app") }
    [ [], [ "restore" ] ].each { Update::Apply.launch(*it) }
    assert_equal [ [ Rails.root.join("bin/brain-updater").to_s, @health_machine.data_dir.to_s ], [ "restore", @health_machine.data_dir.to_s ] ], spawned
  ensure
    Update.app_dir_source = source if source
  end

  test "the daily check runs unattended, since it only looks" do
    stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]")

    acting_as(:unattended) { Update::CheckJob.perform_now }

    assert Update.state.checked_at
    assert_empty Event.where(action: "update_started")
  end

  test "keeps one job at a time, and lets one go whose process is gone before it touched anything" do
    job = Update.job
    job.start({ "version" => "3.99.1" })
    assert job.running?
    assert_raises(Brain::Updater::Job::Busy) { job.start({ "version" => "3.99.2" }) }

    travel_to 31.minutes.from_now
    assert_not job.running?
    assert job.start({ "version" => "3.99.2" })
  end

  test "never lets a second update start over one whose switch began and has no ending, however long ago; a done one blocks nothing" do
    job = Update.job
    job.start({ "version" => "3.99.1" })
    job.step(:stop, :done)
    job.journal!("storage_swapped")

    travel_to 3.days.from_now do
      assert_not job.running?
      assert job.unsettled?
      assert_raises(Brain::Updater::Job::Busy) { job.start({ "version" => "3.99.2" }) }
    end

    job.complete
    assert_not job.unsettled?
    assert job.start({ "version" => "3.99.2" })
  end

  test "does not take a recycled pid for the updater: its lock decides, and a different boot is never the same job" do
    job = Update.job
    job.start({ "version" => "3.99.1" })
    job.update { it.merge!("pid" => 1, "updater" => true) }
    assert_not job.running?, "pid 1 answers a signal, but it does not hold the updater's lock"

    other_boot = Brain::Updater::Job.new(job.path.dirname, boot: -> { "another-boot" })
    job.update { it.merge!("pid" => Process.pid, "updater" => false) }
    assert job.running?
    assert_not other_boot.running?, "a job written before a reboot is not running now"
  end
end
