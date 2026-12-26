require "test_helper"

# The local decider (P5-08 part 2, N-11, L-15) on a fake MLX runtime: installed, started, verified and repaired as live
# jobs on a fake machine (FakeRuntimeMachine), with nothing installed, downloaded or started on the computer that runs
# the tests. Its server is a WebMock stub on its loopback port, which "comes up" once the fake machine spawns it.
class Memory::Runtime::MlxTest < ActiveSupport::TestCase
  include DeciderLock

  Mlx = Memory::Runtime::Mlx

  DECIDER = "http://127.0.0.1:8870"
  PYTHON = "/opt/homebrew/bin/python3.13"

  setup do
    @machine = FakeRuntimeMachine.new
    Memory::Runtime.machine = @machine
    extensions(:hindsight).update!(enabled: true)
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })
    pin_decider_lock
    @up = []
    @locks = []
    # The fake server does what serve.py does first: it takes the decider's lock, and exits at once when another holds it.
    @machine.answer(%r{/decider/serve\.py }, ->(argv) { hold_server_lock ? (@up << Integer(argv.last); true) : :exited })
    stub_request(:get, %r{\Ahttp://127\.0\.0\.1:\d+/v1/systemone\z}).to_return do |request|
      @up.include?(request.uri.port) ? { status: 405, body: "" } : raise(Errno::ECONNREFUSED)
    end
    @judgement = stub_request(:post, %r{\Ahttp://127\.0\.0\.1:\d+/v1/systemone\z})
      .to_return(body: JSON.generate(answers: { same_task: { answer: "no", reason: "uma é o forno, a outra é farinha" } }))
  end

  teardown do
    @locks.each(&:close)
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(@machine.data_dir)
  end

  test "defines the decider's install, verify, its stop and one job per repair, each an owner act" do
    assert_equal Memory::Runtime::Kinds.decider_names.sort, Run.kinds.keys.grep(/\Adecider_/).sort
    assert_equal 7, Memory::Runtime::Kinds.decider_names.size
    Memory::Runtime::Kinds.decider_names.each do |name|
      kind = Run.kinds.fetch(name)
      assert_equal "owner_act", kind.as
      assert kind.steps.all?(&:idempotent), "#{name}: a resumed run takes every step up again"
      assert_equal (name == "decider_stop" ? "stop" : "decide"), kind.steps.last.key, name
      assert_not_includes kind.title, "translation missing", name
      kind.steps.each { assert I18n.exists?("runs.kinds.#{name}.steps.#{it.key}"), "#{name}.#{it.key}" }
    end
  end

  test "installs the local decider on a clean Mac with Apple Silicon, pinned, isolated, and asks it one judgement" do
    clean_mac

    run = start(:decider_install)
    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    assert_equal %w[ python venv packages model server key start decide ], run.steps.map(&:key)

    packages = @machine.commands_matching(/ -m pip install .*--requirement /).sole.argv
    assert_equal [ decider.python, "-I", "-m", "pip", "install" ], packages.first(5)
    assert_includes packages, "--require-hashes"
    assert_includes packages, "--only-binary=:all:"
    assert_includes packages, "--no-deps"
    assert_equal Mlx.lock_file.to_s, packages.last

    model = @machine.commands_matching(%r{/venv/bin/hf download }).sole.argv
    assert_equal [ "download", Mlx::REPOSITORY, "--revision", Mlx::REVISION ], model[1, 4]
    assert_match(/\A\h{40}\z/, Mlx::REVISION, "a full commit, never a branch")
    server = @machine.commands_matching(/ --no-index /).sole.argv
    assert_equal decider.model_dir.join("serving").to_s, server.last

    @machine.calls.each do |call|
      assert_equal File::NULL, call.env["PIP_CONFIG_FILE"], call.line if call.line.match?(/pip|hf download|serve\.py/)
      assert_equal File::NULL, call.env["NETRC"], "no .netrc of the owner's: #{call.line}" if call.line.match?(/pip|hf download|serve\.py/)
      assert_equal "1", call.env["PYTHONNOUSERSITE"], call.line if call.line.match?(/pip|serve\.py/)
      assert call.env.keys.none? { it.match?(/\A(PIP_INDEX|PIP_EXTRA|HF_TOKEN|PYTHONPATH)/) }, call.line
    end

    assert decider.installed?
    assert_equal 0o600, decider.env_file.stat.mode & 0o777
    assert_equal 0o700, decider.folder.stat.mode & 0o777
    key = decider.key
    assert key.start_with?(Mlx::KEY_PREFIX)
    assert @machine.calls.none? { it.line.include?(key) || it.env.values.any? { |value| value.include?(key) } }, "the key is in no argv or env"

    spawned = @machine.commands_matching(/serve\.py/).sole
    assert_equal [ decider.python, "-I", Mlx::LAUNCHER.to_s, decider.model_dir.to_s, "8870" ], spawned.argv
    assert_equal decider.env_file.to_s, spawned.env["BRAIN_DECIDER_ENV_FILE"]
    assert_equal server_lock.to_s, spawned.env["BRAIN_DECIDER_LOCK"]
    assert_equal decider.folder.join(Mlx::LOG).to_s, spawned.output
    assert_equal 8870, runtime.state.decider_port

    assert_requested(:post, "#{DECIDER}/v1/systemone", times: 1) { it.headers["Authorization"] == "Bearer #{key}" }
    assert EgressEntry.where(purpose: "memory.decider").all? { it.classification == "local" }, "nothing of the decider leaves the machine"
  end

  test "finds the decider in place and installs, downloads and starts nothing" do
    @machine.decider_installed!
    runtime.state.update(decider_port: 8870)
    hold_server_lock
    @up << 8870

    start(:decider_install).execute_now

    assert_empty @machine.commands_matching(/pip install|hf download|serve\.py| -m venv/)
    assert_equal DeciderLock::KEY, decider.key, "a key that is there is kept"
  end

  test "refuses to install from a lock that pins nothing, or pins loosely, running no command" do
    [ [], [ "mlx-lm>=0.32.2" ], [ "mlx-lm==0.32.2" ], [ "mlx-lm==0.32.2 --hash=sha256:abc" ], [ "mlx-lm==0.32.2 --hash=sha256:#{"a" * 64}" ] ].each do |lines|
      lock = pin_decider_lock(*lines)
      lock.write("# nothing pinned\n") if lines.empty?
      assert_not Mlx.pinned?, lines.inspect

      run = start(:decider_install)
      run.execute_now

      assert run.reload.failed?
      assert_equal I18n.t("memory.runtime.failures.decider_unpinned"), run.steps.first.message
    end
    assert_empty @machine.calls
  end

  test "keeps the repository's lock pinned or empty, never floating" do
    Mlx.lock_file = Mlx::LOCK
    assert Mlx.packages.all? { Mlx::PINNED_LINE.match?(it) }, "every line of the lock is name==version with its hashes"
  end

  test "refuses to install or start the local decider off a Mac with Apple Silicon, running nothing" do
    %w[ intel_mac linux wsl2 ].each do |kind|
      @machine.platform_kind = kind

      %i[ decider_install decider_repair_start ].each do |job|
        run = start(job)
        run.execute_now
        assert_equal I18n.t("memory.runtime.failures.decider_unsupported"), run.reload.steps.first.message, "#{kind} #{job}"
      end
    end
    assert_empty @machine.calls
  end

  test "says plainly when no Python 3.12 or 3.13 is there, naming only the versions it takes" do
    @machine.files << "/opt/homebrew/bin/python3.12"
    @machine.answer(/python3\.12 -I -c/, "False\n")

    run = start(:decider_install)
    run.execute_now

    message = run.reload.steps.first.message
    assert_equal I18n.t("memory.runtime.failures.decider_python_missing"), message
    assert_no_match(%r{/|--}, message, "no path or flag on screen (L-07)")
    Mlx::PYTHONS.map { it[/3\.\d+/] }.uniq.each { assert_includes message, it }
    assert_no_match(/mais nov/, message, "a newer Python than the list takes is refused, so the words never promise one")
  end

  test "makes a venv whose Python went away again, cleared, and installs everything over it" do
    @machine.decider_installed!
    @machine.files.delete(decider.python)
    clean_mac
    marker = decider.folder.join(Mlx::MARKER)
    seen = nil
    @machine.on_run = ->(call) { seen = [ marker.exist?, call.argv ] if call.line.match?(/ -m venv /) }

    run = start(:decider_install)
    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    assert_equal false, seen.first, "the marker goes before the venv is made again, so a kill reads as not installed"
    assert_includes seen.last, "--clear", "a venv over a dangling Python is made whole, not kept"
    [ /--require-hashes/, %r{hf download}, / --no-index / ].each { assert @machine.commands_matching(it).one?, it.inspect }
    assert decider.installed?
  end

  test "fails the packages step visibly, with a plain cause, when pip refuses a hash" do
    clean_mac
    @machine.answer(/ -m pip install .*--requirement /, Memory::Runtime::Machine::Result.new(ok: false, out: "THESE PACKAGES DO NOT MATCH THE HASHES", code: 1, timed_out: false))

    run = start(:decider_install)
    run.execute_now

    assert run.reload.failed?
    step = run.steps.find_by!(key: "packages")
    assert_equal I18n.t("memory.runtime.failures.decider_packages_failed"), step.message
    assert_not decider.installed?, "no marker before the install is done"
  end

  test "refuses a key file that is there but cannot be read, and never writes over it" do
    @machine.decider_installed!
    decider.env_file.delete
    decider.env_file.mkpath

    error = assert_raises(Run::Failure) { decider.key }
    assert_equal I18n.t("memory.runtime.failures.decider_key_unreadable"), error.message
    assert_raises(Run::Failure) { decider.ensure_key }
    assert decider.env_file.directory?

    decider.env_file.rmdir
    decider.env_file.write("OUTRA_COISA=1\n")
    assert_raises(Run::Failure) { decider.key }
  end

  test "starts on its port while free, else the next free one, never the memory server's or a reserved one" do
    @machine.decider_installed!
    runtime.state.update(port: 8871)
    @machine.busy_ports.merge([ 8870, 8872 ])

    decider.start

    assert_equal 8873, runtime.state.decider_port
    assert_equal "http://127.0.0.1:8873", decider.url
  end

  test "takes a recorded port that answers without Brain's lock for another program's, and starts its own elsewhere" do
    @machine.decider_installed!
    runtime.state.update(decider_port: 8870)
    @up << 8870
    @machine.busy_ports << 8870

    decider.start

    assert @machine.commands_matching(/serve\.py/).one?, "started its own"
    assert_equal 8871, runtime.state.decider_port
  end

  test "never takes a program already answering on a port it never recorded for its decider" do
    @machine.decider_installed!
    @up << 8870
    @machine.busy_ports << 8870

    decider.start

    assert @machine.commands_matching(/serve\.py/).one?, "started its own"
    assert_equal 8871, runtime.state.decider_port
  end

  # Was the port repair's test: that repair left the old server running, with the model in memory, so it is gone until
  # a stop exists; what it guarded (one server per decider) is held here.
  test "never starts a second server while Brain's holds the lock: waits for it, says it is still loading, then takes it" do
    @machine.decider_installed!
    runtime.state.update(decider_port: 8870)
    hold_server_lock

    run = start(:decider_repair_start)
    run.execute_now

    assert run.reload.failed?
    assert_equal I18n.t("memory.runtime.failures.decider_loading"), run.steps.first.message
    assert_no_match(%r{/|--}, run.steps.first.message, "no path or flag on screen (L-07)")
    assert_equal Mlx::START_WAIT / Memory::Runtime::POLL, @machine.pauses, "it waited for the loading one"

    @up << 8870
    start(:decider_repair_start).execute_now

    assert_empty @machine.commands_matching(/serve\.py/), "never a second server, loading or up"
    assert_equal 8870, runtime.state.decider_port
    assert_requested :post, "#{DECIDER}/v1/systemone", times: 1
  end

  test "fails visibly when no port is free, or the decider never answers" do
    @machine.decider_installed!
    @machine.busy_ports.merge(8870...8890)
    assert_equal I18n.t("memory.runtime.failures.decider_port_busy"), assert_raises(Run::Failure) { decider.start }.message

    @machine.busy_ports.clear
    @machine.answer(%r{/decider/serve\.py }, true)
    run = start(:decider_repair_start)
    run.execute_now

    assert run.reload.failed?
    assert_equal I18n.t("memory.runtime.failures.decider_unhealthy"), run.steps.first.message
    assert_equal Mlx::START_WAIT / Memory::Runtime::POLL, @machine.pauses
  end

  test "fails at once, with a cause of its own, when the server exits as it starts" do
    @machine.decider_installed!
    @machine.answer(%r{/decider/serve\.py }, :exited)

    run = start(:decider_repair_start)
    run.execute_now

    assert run.reload.failed?
    assert_equal I18n.t("memory.runtime.failures.decider_exited"), run.steps.first.message
    assert_not_equal I18n.t("memory.runtime.failures.decider_unhealthy"), run.steps.first.message
    assert_equal 0, @machine.pauses, "no wait for a server that is gone"
  end

  test "refuses to start a decider that is not installed, or whose install a Brain with another lock left" do
    assert_equal I18n.t("memory.runtime.failures.decider_missing"), assert_raises(Run::Failure) { decider.start }.message

    @machine.decider_installed!
    pin_decider_lock("mlx-lm==0.32.3 --hash=sha256:#{"d" * 64}")
    assert_not decider.installed?, "a lock that changed reads as not installed"
  end

  test "downloads the model again, or the packages again, on their repairs, then starts it" do
    @machine.decider_installed!

    start(:decider_repair_model).execute_now
    start(:decider_repair_packages).execute_now

    assert @machine.commands_matching(%r{hf download}).one?
    assert @machine.commands_matching(/--require-hashes/).one?
    assert_requested :post, "#{DECIDER}/v1/systemone", times: 2
  end

  test "diagnoses the decider after the memory server: not installed, stopped, or well" do
    @machine.installed!.answer(/ compose .* ps /, %({"Service":"hindsight","State":"running","Health":"healthy"}))
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return(body: { data: [ { id: Memory::Runtime::LmStudio::MODEL } ] }.to_json)

    assert_equal [ "decider_missing", "decider_install" ], diagnosis, "a server Brain does not know hides no decider"
    runtime.state.update(made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    @machine.decider_installed!
    assert_equal [ "decider_stopped", "decider_start" ], diagnosis
    @up << 8870
    assert_equal [ "decider_stopped", "decider_start" ], diagnosis, "an answer on the port without Brain's lock is not its decider"
    hold_server_lock
    assert_equal [ nil, nil ], diagnosis

    MemorySetup.sole.update!(providers: { "decider" => "hindsight" })
    @up.clear
    assert_equal [ "decider_still_running", "decider_stop" ], diagnosis,
      "a hosted decider whose server still holds the lock is a stop to offer, never a start"

    @locks.each(&:close)
    @locks.clear
    assert_equal [ nil, nil ], diagnosis, "a hosted decider whose server is gone is nobody's business"
  end

  test "starts the stopped decider again from the watch, as the system, once per stop, and Saúde offers its install" do
    @machine.installed!.answer(/ compose .* ps /, %({"Service":"hindsight","State":"running","Health":"healthy"}))
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return(body: { data: [ { id: Memory::Runtime::LmStudio::MODEL } ] }.to_json)

    assert_no_difference -> { Run.count } do
      acting_as(:system) { Services::Watch.run }
    end
    finding = Health::Checks.memory
    assert_equal [ "aviso", "memory" ], [ finding.level, finding.fix ]
    assert_includes finding.cause, I18n.t("memory.runtime.problems.decider_missing")
    fixed = acting_as(:owner) { Health::Fix[:memory].run(Health::Checks.machine) }
    assert_equal "decider_install", Run.find(fixed.particulars["run"]).kind

    acting_as(:owner) { Run.find(fixed.particulars["run"]).cancel }
    @machine.decider_installed!
    assert_difference -> { Run.where(kind: "decider_repair_start").count }, 1 do
      acting_as(:system) { Services::Watch.run }
    end
    assert_equal [ "system", "decider_stopped" ], [ Run.last.presence, runtime.state.watch["problem"] ]
    assert_no_difference -> { Run.count } do
      acting_as(:system) { Services::Watch.run }
    end
  end

  test "lets the owner, his relayed words and the system start a decider job, never an agent alone or an unattended run" do
    %i[ owner relay system ].each do |who|
      run = acting_as(who) { Run.start(:decider_verify) }
      assert run.queued?, who
      run.update!(status: "concluido")
    end
    %i[ agent unattended ].each do |who|
      assert_raises(Brain::Error) { acting_as(who) { Run.start(:decider_verify) } }
    end
  end

  # --- the stop (P5-10c, ADR-0028)

  test "stops the server that holds the lock, and nothing else: the term goes out, and the lock is free at the end" do
    @machine.decider_installed!
    pid = server_running!
    runtime.state.update(decider_port: 8870)

    decider.stop

    assert_equal [ [ pid, "TERM" ] ], @machine.signals, "the group the kernel named, and no other signal"
    assert_includes @machine.stopped_pids, pid
    assert_not decider.running?, "the stop is done when the lock is free"
    assert_equal 0, @machine.pauses, "a server that lets the lock go at once is not waited on"
    assert_equal 8870, runtime.state.decider_port, "the port stays, for the way back"
    assert_equal DeciderLock::KEY, decider.key, "the venv, the model and the key stay, for the way back"
  end

  test "says it is already stopped, and signals nothing, though a port answers for another program" do
    @machine.decider_installed!
    @up << 8870
    @machine.busy_ports << 8870

    error = assert_raises(Run::Skipped) { decider.stop }

    assert_equal I18n.t("memory.runtime.skips.decider_not_running"), error.message
    assert_empty @machine.signals, "a port that answers while nobody holds the lock is another program's"
  end

  test "never signals a holder whose command line is not Brain's launcher" do
    @machine.decider_installed!
    other_holder(command: "/bin/vim notas.txt")

    assert_equal I18n.t("memory.runtime.failures.decider_foreign_command"),
      assert_raises(Run::Failure) { decider.stop }.message
    assert_empty @machine.signals
  end

  test "never takes another Brain's decider server for its own: the command line must name this runtime's model folder" do
    @machine.decider_installed!
    other_holder(model: "/Biblioteca/Outro-Brain/decider/model")

    assert_equal I18n.t("memory.runtime.failures.decider_foreign_command"),
      assert_raises(Run::Failure) { decider.stop }.message
    assert_empty @machine.signals, "two Brain installs on one machine never stop each other's server"
  end

  test "refuses, and signals nothing, when the lock is held but the kernel names no holder of ours" do
    @machine.decider_installed!
    hold_server_lock or raise "the lock was already held"

    assert_equal I18n.t("memory.runtime.failures.decider_holder_unknown"),
      assert_raises(Run::Failure) { decider.stop }.message, "lsof missing or naming nobody is a refusal, never a guess"
    assert_empty @machine.signals

    # A launcher-shaped process in ps's answer is not a holder: nobody has the lock file open, and the ps list
    # alone never earns a signal.
    @machine.processes = [ serving_process(pid: 4242) ]
    assert_equal I18n.t("memory.runtime.failures.decider_holder_unknown"),
      assert_raises(Run::Failure) { decider.stop }.message
    assert_empty @machine.signals
  end

  test "refuses, and signals nothing, when more than one process would answer for the lock" do
    @machine.decider_installed!
    hold_server_lock or raise "the lock was already held"
    @machine.open_pids_by_path[server_lock.to_s] = [ 4242, 4243 ]
    @machine.processes = [ serving_process(pid: 4242), serving_process(pid: 4243) ]

    assert_equal I18n.t("memory.runtime.failures.decider_holder_ambiguous"),
      assert_raises(Run::Failure) { decider.stop }.message
    assert_empty @machine.signals
  end

  test "re-reads the holder before any signal: a pid whose command changed between the reads is refused" do
    @machine.decider_installed!
    hold_server_lock or raise "the lock was already held"
    @machine.open_pids_by_path[server_lock.to_s] = [ 7 ]
    reads = [ [ serving_process(pid: 7) ], [ serving_process(pid: 7, command: "/bin/vim notas.txt") ] ]
    @machine.processes = -> { reads.shift }

    assert_equal I18n.t("memory.runtime.failures.decider_holder_changed"),
      assert_raises(Run::Failure) { decider.stop }.message, "a pid reused between the reads never gets the signal"
    assert_empty @machine.signals
  end

  test "fails with words when the server does not let the lock go, and says it still runs" do
    @machine.decider_installed!
    pid = server_running!
    @machine.stubborn_pids = [ pid ]

    error = assert_raises(Run::Failure) { decider.stop }

    assert_equal I18n.t("memory.runtime.failures.decider_stop_failed"), error.message
    assert_equal [ [ pid, "TERM" ], [ pid, "KILL" ] ], @machine.signals, "the kill comes after the grace, always"
    assert decider.running?, "the lock is still held: the stop is not done"
    assert_equal Mlx::STOP_WAIT / Memory::Runtime::POLL, @machine.pauses
  end

  test "stops it as asked, or says it was already stopped, in the job's words" do
    @machine.decider_installed!
    pid = server_running!
    run = start(:decider_stop)
    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    assert_equal [ [ pid, "TERM" ] ], @machine.signals
    assert_not decider.running?

    @machine.signals.clear
    run = start(:decider_stop)
    run.execute_now

    assert run.reload.succeeded?
    step = run.steps.find_by!(key: "stop")
    assert_equal "pulado", step.state
    assert_equal I18n.t("memory.runtime.skips.decider_not_running"), step.message
    assert_empty @machine.signals, "the second stop had nothing to signal"
  end

  test "the port repair stops it and brings it back on its own port, then asks it one judgement" do
    @machine.decider_installed!
    server_running!
    runtime.state.update(decider_port: 8871)

    start(:decider_repair_port).execute_now

    assert_equal [ [ 4242, "TERM" ] ], @machine.signals, "the old server went first"
    assert_equal 8870, runtime.state.decider_port, "its own port was free again"
    spawned = @machine.commands_matching(/serve\.py/).sole
    assert_equal [ decider.python, "-I", Mlx::LAUNCHER.to_s, decider.model_dir.to_s, "8870" ], spawned.argv
    assert_requested :post, "#{DECIDER}/v1/systemone", times: 1
  end

  test "diagnoses the move back when it serves on a port it had to take, and its own is free again" do
    @machine.decider_installed!
    hold_server_lock or raise "the lock was already held"
    @up << 8871
    runtime.state.update(decider_port: 8871)

    assert_equal [ "decider_port_moved", "decider_port" ], decider.diagnose
    @machine.busy_ports << 8870
    assert_nil decider.diagnose, "its own port busy: where it is is all well"
  end

  private
    def runtime
      Memory::Runtime.new
    end

    def decider
      runtime.decider
    end

    def start(kind)
      acting_as(:owner) { Run.start(kind) }
    end

    def diagnosis
      runtime.diagnose.then { [ it.problem, it.repair ] }
    end

    def server_lock
      decider.folder.join("server.lock")
    end

    # Holds the decider's lock as its server does for as long as it runs; false when another holds it.
    def hold_server_lock
      server_lock.dirname.mkpath
      file = File.open(server_lock, File::RDWR | File::CREAT, 0o600)
      if file.flock(File::LOCK_EX | File::LOCK_NB)
        @locks << file
        true
      else
        file.close
        false
      end
    end

    # A server as the kernel names it at stop time: it holds the lock (a real flock, as hold_server_lock does),
    # it has the lock file open, and its command line names Brain's launcher and this runtime's model folder.
    def server_running!(pid: 4242)
      hold_server_lock or raise "the lock was already held"
      @machine.open_pids_by_path[server_lock.to_s] = [ pid ]
      @machine.processes = [ serving_process(pid:) ]
      @machine.on_stop = ->(_stopped) { @locks.each(&:close); @locks.clear }
      pid
    end

    # A lock held by a process the kernel names, whose command line is not ours to signal.
    def other_holder(command: nil, model: nil)
      hold_server_lock or raise "the lock was already held"
      @machine.open_pids_by_path[server_lock.to_s] = [ 4242 ]
      @machine.processes = [ serving_process(pid: 4242, command:, model:) ]
    end

    def serving_process(pid:, command: nil, model: nil)
      Memory::Runtime::Machine::ProcessEntry.new(pid:,
        command: command || [ decider.python, "-I", Mlx::LAUNCHER.to_s, model || decider.model_dir.to_s, "8870" ].join(" "))
    end

    # A Mac with Apple Silicon and Homebrew's Python 3.13, and nothing of the decider's yet.
    def clean_mac
      venv = decider.venv
      @machine.files << PYTHON
      @machine.answer(/python3\.13 -I -c/, "True\n")
      @machine.answer(/ -m venv /, ->(_) { @machine.files << venv.join("bin/python").to_s << venv.join("bin/hf").to_s; true })
    end
end
