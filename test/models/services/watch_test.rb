require "test_helper"

# Brain's watch over its services (P5-01, spec/01 §6): silent when all is well, the one safe repair started by itself
# once per stop, everything else left for Saúde, and out of the way of a memory job or a worker holding the lock.
class Services::WatchTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, DiskFixtures

  HEALTHY = %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"running","Health":"healthy"})
  STOPPED = %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"exited","Health":""})

  setup do
    @machine = FakeRuntimeMachine.new.installed!.answer(/ compose .* ps /, HEALTHY)
    Memory::Runtime.machine = @machine
    extensions(:hindsight).update!(enabled: true)
    state.update(made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return(body: { data: [ { id: Memory::Runtime::LmStudio::MODEL } ] }.to_json)
  end

  teardown do
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(@machine.data_dir)
  end

  test "notes that it looked and nothing else when all is well: no job, no event" do
    assert_no_difference -> { Run.count + Event.count } do
      watch
    end

    assert_nil state.watch["problem"]
    assert state.watch["checked_at"].present?
    assert_equal "ok", Health::Checks.memory.reason
    assert_requested :get, Memory::Runtime::LmStudio::MODELS_URL, times: 1
    assert_equal 1, EgressEntry.where(purpose: "memory.embeddings", classification: "local").count, "one local line per look"
  end

  test "starts Brain's own stopped server again, as the system, once per stop" do
    @machine.answer(/ compose .* ps /, STOPPED)

    assert_difference -> { Run.where(kind: "memory_repair_start_server").count }, 1 do
      watch
    end
    run = Run.last
    assert_equal [ "system", "server_stopped" ], [ run.presence, state.watch["problem"] ]
    assert_enqueued_with job: Run::ExecutionJob, args: [ run ]

    acting_as(:system) { run.execute_now }
    assert_no_difference -> { Run.count } do
      watch
    end
    assert_equal run.id, state.watch["run"], "a server still stopped after its repair is the owner's to look at"
  end

  # So the foot does not say for five minutes what was so before the repair.
  test "looks again as each job of the memory ends, well or not, and starts no repair from that look" do
    @machine.answer(/ compose .* ps /, STOPPED)
    watch
    run = Run.last
    state.update(watch: { "problem" => "runtime_stopped" })
    clear_enqueued_jobs

    acting_as(:system) { Run::ExecutionJob.perform_now(run) }
    assert_enqueued_with job: Services::WatchJob, args: [ { mend: false } ]
    assert_no_difference(-> { Run.count }) { perform_enqueued_jobs only: Services::WatchJob }
    assert_equal [ "server_stopped", nil ], state.watch.values_at("problem", "run")

    @machine.answers.shift
    acting_as(:system) { Services::Watch.run(mend: false) }
    assert_equal :on, Memory::Condition.new.state
  end

  test "asks for no look after a job that is not the memory's, and ends one well whose look could not be asked for" do
    demo = acting_as(:owner) { Run.start(:demo) }
    clear_enqueued_jobs
    Run::ExecutionJob.perform_now(demo)
    assert_no_enqueued_jobs only: Services::WatchJob

    verify = acting_as(:owner) { Run.start(:memory_verify) }
    just_before(Services::WatchJob, :perform_later) { raise IOError, "fila fora" }
    Run::ExecutionJob.perform_now(verify)
    assert_equal [ IOError ], take_after_commit_errors.map(&:class)
    assert_not verify.reload.active?
  end

  test "starts nothing by itself for any other problem, and leaves it for Saúde with its repair" do
    {
      [ / info --format /, false ] => [ "runtime_stopped", "start_runtime" ],
      [ / compose .* ps /, %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"running","Health":"unhealthy"}) ] => [ "server_unhealthy", "recreate" ],
      [ / compose .* ps /, "" ] => [ "server_missing", "install" ]
    }.each do |(pattern, answer), (problem, repair)|
      @machine.answer(pattern, answer)

      assert_no_difference -> { Run.count } do
        watch
      end
      assert_equal [ problem, repair ], state.watch.values_at("problem", "repair")
      finding = Health::Checks.memory
      assert_equal [ "aviso", "memory" ], [ finding.level, finding.fix ]
      assert_includes finding.cause, I18n.t(problem, scope: "memory.runtime.problems")
      @machine.answers.shift
    end

    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return(status: 503)
    assert_no_difference -> { Run.count } do
      watch
    end
    assert_equal "lm_studio_stopped", state.watch["problem"]
    # Whole arguments, never a fragment of a path: commands_matching joins the argv with spaces, and a temp folder's
    # random suffix that happens to end in "up" once faked " up " (about one run in 1,300 — CI caught it here). The
    # other users of commands_matching anchor " up " with a space in front, which a folder name cannot fake.
    assert "/tmp/brain-runtime-20261224-tvx8up -f compose.yaml ps --all".match?(/lms|up |pull|start/),
      "the old pattern flags a harmless status check whose folder ends in up — the flake, pinned"
    untouched = @machine.calls.reject do |call|
      call.argv.none? { |arg| %w[up pull start].include?(arg) || File.basename(arg) == "lms" }
    end
    assert_empty untouched, "the watch never touches LM Studio, never pulls, never prompts"
  end

  test "stays out of the way of a memory job that runs, and of a worker holding the server's lock" do
    @machine.answer(/ compose .* ps /, STOPPED)
    verify = acting_as(:owner) { Run.start(:memory_verify) }
    assert_no_difference -> { Run.count } do
      watch
    end
    assert_empty state.watch

    acting_as(:owner) { verify.cancel }
    Memory::Runtime.new.lock.hold do
      assert_no_difference -> { Run.count } do
        watch
      end
    end
    assert_empty @machine.calls
  end

  # The review's nit: a job a restart interrupted waits for the owner's Continuar, and must not keep the watch out forever.
  test "looks again past a memory job a restart interrupted" do
    @machine.answer(/ compose .* ps /, STOPPED)
    @machine.answer(/ compose .* up /, ->(_) { raise RunKinds::Crash, "the process died during the start" })
    interrupted = acting_as(:owner) { Run.start(:memory_repair_start_server) }
    assert_raises(RunKinds::Crash) { acting_as(:owner) { interrupted.execute_now } }
    assert interrupted.reload.interrupted?

    assert_difference -> { Run.where(kind: "memory_repair_start_server").count }, 1 do
      watch
    end
    assert_equal "server_stopped", state.watch["problem"]
  end

  test "reads memory as off on Saúde when the mode is none, whatever an older look found" do
    state.update(watch: { "problem" => "server_stopped", "repair" => "start_server" })
    MemorySetup.create!(mode: "none")

    assert_equal "off", Health::Checks.memory.reason
  end

  test "says on Saúde that nobody looked yet over a look from while the memory was off, or an old one, and never that it is off" do
    [ { "checked_at" => Time.current.iso8601, "off" => true }, { "checked_at" => 1.hour.ago.iso8601 } ].each do |watch|
      state.update(watch:)
      assert_equal [ "ok", "unchecked" ], Health::Checks.memory.then { [ it.level, it.reason ] }, watch.inspect
    end
  end

  test "looks at nothing while memory is off" do
    MemorySetup.create!(mode: "none")

    watch

    assert_empty @machine.calls
    assert state.watch["off"]
    assert_equal "off", Health::Checks.memory.reason
  end

  # P5-10c: with memory off, one fact is still Brain's business — a local decider's server the owner no longer
  # chose, still holding its lock. Noted for Saúde, which offers the stop; the watch itself starts nothing.
  test "notes a decider's server that still runs for a decider no one chose, with memory off, and starts nothing" do
    MemorySetup.create!(mode: "none")
    @machine.decider_installed!
    held = hold_decider_lock

    assert_no_difference -> { Run.count } do
      watch
    end

    assert_empty @machine.calls, "the look runs no command: it asks the lock"
    assert state.watch["off"]
    assert_equal "decider_stop", state.watch.dig("decider", "repair")
    finding = Health::Checks.memory
    assert_equal [ "aviso", "memory" ], [ finding.level, finding.fix ]
    assert_includes finding.cause, I18n.t("memory.runtime.problems.decider_still_running")

    held.flock(File::LOCK_UN)
    held.close
    watch
    assert_nil state.watch["decider"], "the entry does not outlive the fact it named"
    assert_equal "off", Health::Checks.memory.reason
  ensure
    held.close unless held.nil? || held.closed?
  end

  test "offers the stop of a decider's server left running, for Saúde, when memory is on and it is no longer chosen" do
    MemorySetup.current.update!(providers: { "decider" => "hindsight" }, consents: { "decider" => Time.current.iso8601 })
    @machine.decider_installed!
    held = hold_decider_lock

    assert_no_difference -> { Run.count } do
      watch
    end

    assert_equal [ "decider_still_running", "decider_stop" ], state.watch.values_at("problem", "repair")
    assert_nil state.watch["run"], "a stop is never the watch's own repair"
    finding = Health::Checks.memory
    assert_equal [ "aviso", "memory" ], [ finding.level, finding.fix ]
  ensure
    held.close unless held.nil? || held.closed?
  end

  test "says memory is off on Saúde while no memory extension is on, whatever an older look found" do
    state.update(watch: { "problem" => "server_stopped", "repair" => "start_server" })
    extensions(:hindsight).update!(enabled: false)

    assert_equal [ "ok", "off", I18n.t("health.checks.memory.off") ], Health::Checks.memory.then { [ it.level, it.reason, it.cause ] }
    assert_no_match(/translation missing/i, Health::Checks.memory.cause)
    watch
    assert_empty @machine.calls
  end

  test "runs every 5 minutes from the schedule, as the system" do
    schedule = YAML.load_file(Rails.root.join("config/recurring.yml")).dig("production", "services_watch")
    assert_equal({ "class" => "Services::WatchJob", "schedule" => "every 5 minutes" }, schedule)

    @machine.answer(/ compose .* ps /, STOPPED)
    Services::WatchJob.perform_now
    assert_equal "system", Run.last.presence
  end

  private
    def watch
      acting_as(:system) { Services::Watch.run }
    end

    def state
      Memory::Runtime::State.new(@machine.data_dir)
    end

    # Holds the local decider's lock as its server would, and tells the fake world who has the file open.
    def hold_decider_lock
      lock = @machine.data_dir.join("decider", "server.lock")
      lock.dirname.mkpath
      held = File.open(lock, File::RDWR | File::CREAT, 0o600)
      held.flock(File::LOCK_EX | File::LOCK_NB)
      @machine.open_pids_by_path[lock.to_s] = [ 4242 ]
      @machine.processes = [ Memory::Runtime::Machine::ProcessEntry.new(pid: 4242,
        command: "/algum/Brain/config/brain/decider/serve.py #{@machine.data_dir.join("decider/model")} 8870") ]
      held
    end
end
