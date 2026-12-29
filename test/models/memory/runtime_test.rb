require "test_helper"

# The memory runtime (P5-01, B-04, spec/05 §1) on a fake machine (FakeRuntimeMachine): every install, start, verify and
# repair as the live jobs the owner sees, with nothing installed, started or stopped on the computer that runs the tests.
# The Hindsight it talks to is FakeHindsight, and LM Studio's server a WebMock stub, both on loopback.
class Memory::RuntimeTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  MODEL = Memory::Runtime::LmStudio::MODEL
  PINNED = Memory::Runtime::Compose::PINNED_IMAGE
  OLDER = "ghcr.io/vectorize-io/hindsight@sha256:#{"b" * 64}"
  HEALTHY = %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"running","Health":"healthy"})
  # Passed on when the host sets them: rootless Docker's runtime folder, a local Docker socket (Compose).
  LOCAL_DOCKER_KEYS = %w[ XDG_RUNTIME_DIR DOCKER_HOST ].freeze
  STOPPED = %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"exited","Health":""})
  ORBSTACK_IMAGE = "imagem do OrbStack de demonstração".b
  LM_STUDIO_SCRIPT = "#!/bin/bash\necho 'instalando o LM Studio de demonstração'\n".b
  DOCKER_SCRIPT = "#!/bin/sh\necho 'instalando o Docker de demonstração'\n".b

  setup do
    @machine = FakeRuntimeMachine.new.installed!
    Memory::Runtime.machine = @machine
    extensions(:hindsight).update!(enabled: true)
    @hindsight = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@hindsight)
    @lm_studio_up = true
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return do
      @lm_studio_up ? { status: 200, body: { data: [ { id: MODEL }, { id: "qwen/qwen3-4b-2507" } ] }.to_json } : { status: 503, body: "" }
    end
    @machine.answer(/ compose .* ps /, HEALTHY)
    Memory::Runtime::Installer.pins = {
      "orbstack_arm64" => pin("orbstack_arm64", "https://cdn-updates.orbstack.dev/arm64/OrbStack_demo.dmg", bytes: ORBSTACK_IMAGE.bytesize),
      "lm_studio" => pin("lm_studio", "https://lmstudio.ai/install.sh", sha256: Digest::SHA256.hexdigest(LM_STUDIO_SCRIPT)),
      "docker" => pin("docker", "https://get.docker.com/", sha256: Digest::SHA256.hexdigest(DOCKER_SCRIPT))
    }
  end

  teardown do
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    Memory::Runtime::Installer.pins = Memory::Runtime::Installer::PINS
    FileUtils.rm_rf(@machine.data_dir)
  end

  test "defines the install, the verify, the apply, a slot's test, the banks' sync and rebuild, and one job per repair, each an owner act" do
    assert_equal Memory::Runtime::Kinds.names.sort, Run.kinds.keys.grep(/\Amemory_/).sort
    assert_equal 17, Memory::Runtime::Kinds.names.size
    assert_equal Memory::Runtime::REPAIRS, Memory::Runtime::Kinds::REPAIR_KINDS.keys
    Memory::Runtime::Kinds.names.each do |name|
      kind = Run.kinds.fetch(name)
      assert_equal "owner_act", kind.as
      assert kind.steps.all?(&:idempotent), "#{name}: a resumed run takes every step up again"
      assert_kind_of Run::Kind, kind
      if name == "memory_slot_test"
        assert_equal %w[ server probe ], kind.steps.map(&:key), "#{name}: the slot test's steps are its own"
      elsif name == "memory_sync" || name == "memory_rebuild"
        assert_equal 1, kind.steps.size, "#{name}: the banks' job is its one step"
      elsif name == "memory_update"
        assert_equal %w[ export pull server verify ], kind.steps.map(&:key), "#{name}: the archive, the pin, the server, the banks"
      elsif name == "memory_renew"
        assert_equal %w[ lm_studio_start old pull server health bank store recall forget send ], kind.steps.map(&:key), "#{name}: everything is sent once the new server is checked"
      else
        assert_equal %w[ health bank store recall forget ], kind.steps.map(&:key).last(5)
      end
      assert_not_includes kind.title, "translation missing", name
      kind.steps.each { assert I18n.exists?("runs.kinds.#{name}.steps.#{it.key}"), "#{name}.#{it.key}" }
    end
  end

  test "lets the owner, his relayed words and the system start a memory job, never an agent alone or an unattended run" do
    %i[ owner relay system ].each do |who|
      run = acting_as(who) { Run.start(:memory_verify) }
      assert run.queued?, who
      run.update!(status: "concluido")
    end
    %i[ agent unattended ].each do |who|
      assert_raises(Brain::Error) { acting_as(who) { Run.start(:memory_verify) } }
    end
  end

  test "installs everything on a clean Mac, saying macOS will ask before the command that makes it ask" do
    clean_mac
    run = start(:memory_install)
    @machine.on_run = ->(call) do
      if call.line.match?(%r{\A/usr/bin/open -g -a})
        assert_equal "rodando", run.steps.find_by(key: "runtime_start").reload.state, "announced before macOS asks"
        assert_match "senha", run.steps.find_by(key: "runtime_start").label
      end
    end

    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    assert_equal [ "feito" ] * 12, run.steps.map(&:state)
    assert @machine.exist?(Memory::Runtime::OrbStack::APP)
    assert_equal [ "hdiutil attach", "codesign --verify", "codesign --display", "spctl --assess", "ditto", "hdiutil detach", "open -g" ],
      @machine.lines.filter_map { it[%r{\A/usr/(?:s?bin)/(hdiutil (?:attach|detach)|codesign --\w+|spctl --assess|ditto|open -g)}, 1] }
    assert @machine.commands_matching(%r{/\.lmstudio/bin/lms get #{MODEL} --yes}).one?
    assert @machine.commands_matching(%r{/\.lmstudio/bin/lms server start}).one?
    assert_equal [ PINNED ], @machine.commands_matching(/ compose .* up /).map { it.env["BRAIN_HINDSIGHT_IMAGE"] }
    assert_equal 8890, runtime.state.port
    assert_nil @hindsight.banks.dig("brain", :documents, "BRAIN-VERIFY"), "the test document is deleted"
    assert_empty @machine.data_dir.join("tmp/installers").glob("*.{dmg,sh}"), "no installer is left behind"
  end

  # P5-12: the runtime has a build for it, and LM Studio has none, so the vectors are a cloud's and nothing of LM Studio is asked for.
  test "installs on a clean Intel Mac with OrbStack's own build for it, and nothing of LM Studio" do
    @machine.platform_kind = "intel_mac"
    clean_mac
    image = "https://cdn-updates.orbstack.dev/amd64/OrbStack_demo.dmg"
    Memory::Runtime::Installer.pins = Memory::Runtime::Installer.pins.merge("orbstack_amd64" => pin("orbstack_amd64", image, bytes: ORBSTACK_IMAGE.bytesize))
    stub_request(:get, image).to_return(body: ORBSTACK_IMAGE)
    acting_as(:owner) { MemorySetup.current.configure(mode: "embed", slots: { embeddings: { provider: "openai", key: "chave-vetores-demo-0081" } }) } # secret-scan: allow
    run = start(:memory_install)

    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    assert_requested :get, image, times: 1
    assert_not_requested :get, "https://lmstudio.ai/install.sh"
    assert_not_requested :get, Memory::Runtime::LmStudio::MODELS_URL
    assert_empty @machine.commands_matching(/lms|no-modify-path/)
  end

  test "refuses an OrbStack whose app is not signed by OrbStack's team, and copies nothing" do
    clean_mac
    @machine.answer(%r{codesign --display}, "Identifier=dev.kdrag0n.MacVirt\nTeamIdentifier=ABCDE12345\n")
    run = start(:memory_install)

    run.execute_now

    assert run.reload.failed?
    assert_equal I18n.t("memory.runtime.failures.installer_unsigned"), run.steps.first.message
    assert_empty @machine.commands_matching(%r{/usr/bin/ditto})
    assert @machine.commands_matching(%r{hdiutil detach}).one?, "the image is let go"
  end

  test "finds everything in place and installs, downloads and asks nothing" do
    runtime.state.update(port: 8890, image: PINNED, made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    run = start(:memory_install)

    run.execute_now

    assert run.reload.succeeded?
    assert_empty @machine.commands_matching(%r{hdiutil|ditto|/usr/bin/open|/bin/bash|pkexec|lms (get|server start)})
    assert_empty @machine.commands_matching(/--force-recreate/), "an unchanged server is not recreated"
    assert_empty @machine.commands_matching(%r{lms}), "an LM Studio that serves the model is used as it is, read only"
  end

  test "installs Docker Engine on Linux from its pinned script, fed from memory, through the system's password prompt" do
    @machine.platform_kind = "linux"
    @machine.files = Set.new([ "/usr/bin/pkexec", "/usr/sbin/usermod", "/usr/bin/systemctl", @machine.home.join(".lmstudio/bin/lms").to_s ])
    stub_request(:get, "https://get.docker.com/").to_return(body: DOCKER_SCRIPT)
    started = false
    @machine.answer(%r{/usr/bin/pkexec /bin/sh -s}, ->(_) { @machine.files << "/usr/bin/docker"; true })
    @machine.answer(%r{systemctl start docker}, ->(_) { started = true })
    @machine.answer(/ info --format /, ->(_) { started && "29.8.2" })
    run = start(:memory_install)
    @machine.on_run = ->(call) do
      if call.line.start_with?("/usr/bin/pkexec")
        step = call.line.include?("systemctl") ? "runtime_start" : "runtime"
        assert_equal "rodando", run.steps.find_by(key: step).reload.state, "announced before the prompt"
        assert_match "senha", run.steps.find_by(key: step).label
      end
    end

    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    installer = @machine.commands_matching(%r{/usr/bin/pkexec /bin/sh -s}).sole
    assert_equal DOCKER_SCRIPT, installer.stdin, "the bytes checked are the bytes run"
    assert @machine.commands_matching(%r{/usr/bin/pkexec /usr/sbin/usermod -aG docker voce-demo}).one?
    assert @machine.commands_matching(%r{/usr/bin/pkexec /usr/bin/systemctl start docker}).one?
  end

  test "says plainly that a Linux with no polkit cannot ask for the password, and runs nothing as root" do
    @machine.platform_kind = "wsl2"
    @machine.files = Set[]
    stub_request(:get, "https://get.docker.com/").to_return(body: DOCKER_SCRIPT)
    run = start(:memory_install)

    run.execute_now

    assert run.reload.failed?
    assert_equal I18n.t("memory.runtime.failures.no_admin_prompt"), run.steps.first.message
    assert_empty @machine.commands_matching(/pkexec|sudo/)
  end

  test "asks for no password to start a Docker that runs but refuses Brain, and says what to do" do
    @machine.platform_kind = "linux"
    @machine.files = Set.new(%w[ /usr/bin/docker /usr/bin/pkexec /usr/bin/systemctl ])
    denied = "permission denied while trying to connect to the Docker daemon socket at unix:///var/run/docker.sock"
    @machine.answer(/ info --format /, Memory::Runtime::Machine::Result.new(ok: false, out: denied, code: 1, timed_out: false))

    failure = assert_raises(Run::Failure) { runtime.start_runtime }

    assert_equal I18n.t("memory.runtime.failures.runtime_permission"), failure.message
    assert_empty @machine.commands_matching(/pkexec/)
  end

  test "takes Docker Desktop, or a docker that answers, as the runtime, and installs no OrbStack beside it" do
    @machine.files = Set.new([ Memory::Runtime::OrbStack::DOCKER_DESKTOP ])
    runtime.install_runtime

    @machine.files = Set.new([ "/usr/local/bin/docker" ])
    runtime.install_runtime

    assert_empty @machine.commands_matching(/hdiutil|ditto/)
  end

  # The review's case: a `docker` alone that does not answer is no runtime; OrbStack is installed.
  test "installs OrbStack where only a docker command that does not answer is left" do
    clean_mac
    @machine.files = Set.new([ "/usr/local/bin/docker" ])
    @machine.answer(/ info --format /, false)

    runtime.install_runtime

    assert @machine.commands_matching(/hdiutil attach/).one?
    assert @machine.exist?(Memory::Runtime::OrbStack::APP)
  end

  test "starts the Docker Desktop that is there, and names it when it does not come up" do
    @machine.files = Set.new([ Memory::Runtime::OrbStack::DOCKER_DESKTOP, "/usr/local/bin/docker" ])
    @machine.answer(/ info --format /, false)

    failure = assert_raises(Run::Failure) { runtime.start_runtime }

    assert_equal I18n.t("memory.runtime.failures.docker_desktop_stopped"), failure.message
    assert_equal [ "/usr/bin/open -g -a #{Memory::Runtime::OrbStack::DOCKER_DESKTOP}" ], @machine.lines.grep(%r{/usr/bin/open})
  end

  test "fails at once, waiting for nothing, when no runtime app is there to start" do
    @machine.files = Set.new([ "/usr/local/bin/docker" ])
    @machine.answer(/ info --format /, false)

    assert_equal I18n.t("memory.runtime.failures.runtime_missing"), assert_raises(Run::Failure) { runtime.start_runtime }.message
    assert_empty @machine.commands_matching(%r{/usr/bin/open|orb start})
    assert_equal 0, @machine.pauses
  end

  test "copies OrbStack under a staging name and renames it into place, and removes a copy that failed" do
    clean_mac
    runtime.install_runtime
    staged, final = @machine.renamed.sole
    assert_match %r{\A/Applications/\.OrbStack\.app\.brain-\h{16}\z}, staged
    assert_equal Memory::Runtime::OrbStack::APP, final
    assert_equal staged, @machine.commands_matching(%r{/usr/bin/ditto}).sole.argv.last

    clean_mac
    @machine.answer(%r{/usr/bin/ditto}, ->(argv) { @machine.files << argv.last; false })
    assert_raises(Run::Failure) { runtime.install_runtime }
    assert_not @machine.exist?(Memory::Runtime::OrbStack::APP)
    assert_equal @machine.commands_matching(%r{/usr/bin/ditto}).last.argv.last, @machine.removed.last
  end

  test "refuses to remove anything but a staged copy" do
    machine = Memory::Runtime::Machine.new

    [ Memory::Runtime::OrbStack::APP, "/Applications", "/Applications/.OrbStack.app.brain-../x", "#{Memory::Runtime::OrbStack::STAGING}zz" ].each do |path|
      assert_raises(ArgumentError, path) { machine.remove_staged(path) }
    end
  end

  test "says the password prompt was refused when pkexec answers 126 or 127, and nothing ran as root" do
    @machine.platform_kind = "linux"
    @machine.files = Set.new(%w[ /usr/bin/pkexec /usr/sbin/usermod /usr/bin/systemctl ])
    stub_request(:get, "https://get.docker.com/").to_return(body: DOCKER_SCRIPT)

    [ 126, 127 ].each do |code|
      @machine.answer(%r{/usr/bin/pkexec /bin/sh -s}, Memory::Runtime::Machine::Result.new(ok: false, out: "", code:, timed_out: false))
      assert_equal I18n.t("memory.runtime.failures.admin_refused"), assert_raises(Run::Failure) { runtime.install_runtime }.message, code
    end
    assert_empty @machine.commands_matching(/usermod/)
  end

  test "says a timed-out step it could not stop may still finish, when it runs as administrator" do
    @machine.platform_kind = "linux"
    @machine.files = Set.new(%w[ /usr/bin/docker /usr/bin/pkexec /usr/bin/systemctl ])
    @machine.answer(/ info --format /, false)
    @machine.answer(/systemctl start docker/, Memory::Runtime::Machine::Result.failed(timed_out: true))

    assert_equal I18n.t("memory.runtime.failures.timed_out_unstopped"), assert_raises(Run::Failure) { runtime.start_runtime }.message
    @machine.answer(/ compose .* up /, Memory::Runtime::Machine::Result.failed(timed_out: true))
    assert_equal I18n.t("memory.runtime.failures.timed_out"), assert_raises(Run::Failure) { runtime.start_server }.message, "Brain's own steps it stops"
  end

  test "refuses to start or pull where Docker's context points at another machine" do
    @machine.answer(/ context inspect /, "ssh://forno-demo")

    assert_equal I18n.t("memory.runtime.failures.remote_runtime"), assert_raises(Run::Failure) { runtime.start_server }.message
    assert_equal I18n.t("memory.runtime.failures.remote_runtime"), assert_raises(Run::Failure) { runtime.pull_image }.message
    assert_empty @machine.commands_matching(/ compose .* (up|pull) /)
    assert_not @machine.data_dir.join(Memory::EnvFile::FILE_NAME).exist?
  end

  test "says the runtime did not come up when it never answers after its start" do
    @machine.answer(/ info --format /, false)

    assert_equal I18n.t("memory.runtime.failures.runtime_stopped"), assert_raises(Run::Failure) { runtime.start_runtime }.message
    assert @machine.commands_matching(/orb start/).one?
    assert_equal Memory::Runtime::RUNTIME_START_WAIT / Memory::Runtime::POLL, @machine.pauses
  end

  test "writes the env file with only HINDSIGHT_API_* variables just before the container is created, and removes it after" do
    planted = "chave-de-fora-demo"
    ENV["HINDSIGHT_API_LLM_API_KEY"] = planted
    ENV["BRAIN_HINDSIGHT_IMAGE"] = "ghcr.io/vectorize-io/hindsight:latest"
    env_file = @machine.data_dir.join(Memory::EnvFile::FILE_NAME)
    seen = nil
    @machine.on_run = ->(call) do
      if call.line.match?(/ compose .* up /)
        seen = env_file.read
        assert_equal 0o600, env_file.stat.mode & 0o777
      end
    end

    runtime.start_server

    assert_not_empty seen.lines
    assert seen.lines.all? { it.match?(/\AHINDSIGHT_API_[A-Z0-9_]+=/) }, seen
    assert_not env_file.exist?, "the file is gone once the container is up"
    up = @machine.commands_matching(/ compose .* up /).sole
    assert_equal %w[ BRAIN_HINDSIGHT_IMAGE BRAIN_HINDSIGHT_PORT HOME LANG PATH ], (up.env.keys - LOCAL_DOCKER_KEYS).sort
    assert_equal PINNED, up.env["BRAIN_HINDSIGHT_IMAGE"]
    assert_includes up.argv.each_cons(2).to_a, [ "--env-file", env_file.to_s ]
    assert @machine.calls.none? { |call| call.env.values.include?(planted) || call.argv.include?(planted) || call.stdin.to_s.include?(planted) }
    assert_not_includes seen, planted
  ensure
    ENV.delete("HINDSIGHT_API_LLM_API_KEY")
    ENV.delete("BRAIN_HINDSIGHT_IMAGE")
  end

  test "removes the env file when the container fails to start too" do
    @machine.answer(/ compose .* up /, false)

    assert_raises(Run::Failure) { runtime.start_server }
    assert_not @machine.data_dir.join(Memory::EnvFile::FILE_NAME).exist?
  end

  test "adds the full-mode file in full mode" do
    Memory::Runtime.new(setup: MemorySetup.new(mode: "full")).start_server

    up = @machine.commands_matching(/ compose .* up /).sole
    assert_equal [ Memory::Runtime::Compose::FILE.to_s, Memory::Runtime::Compose::FULL_FILE.to_s ],
      up.argv.each_cons(2).select { it.first == "-f" }.map(&:last)
  end

  test "keeps its port while its own container holds it, and takes the next free one when another program does" do
    @machine.busy_ports << 8890
    runtime.state.update(port: 8890, image: PINNED)
    runtime.start_server
    assert_equal "8890", @machine.commands_matching(/ compose .* up /).last.env["BRAIN_HINDSIGHT_PORT"]

    @machine.answer(/ compose .* ps /, "")
    @machine.busy_ports.merge [ 8891, 8892 ]
    runtime.start_server
    up = @machine.commands_matching(/ compose .* up /).last
    assert_equal "8893", up.env["BRAIN_HINDSIGHT_PORT"]
    assert_includes up.argv, "--force-recreate"
    assert_equal 8893, runtime.state.port
    assert_equal "http://127.0.0.1:8893", Memory::Runtime.server_url
    assert_equal "http://127.0.0.1:8893", Brain::Extensions.memory_server_url
  end

  test "moves to another free port on the port repair, and says so when none is free" do
    runtime.state.update(port: 8890, image: PINNED)
    run = start(:memory_repair_port)
    run.execute_now

    assert run.reload.succeeded?
    assert_equal 8891, runtime.state.port

    @machine.busy_ports.merge((8890...8990).to_a)
    assert_equal I18n.t("memory.runtime.failures.port_busy"), assert_raises(Run::Failure) { runtime.repair("port") }.message
  end

  test "rolls back to the image before, and refuses when there is none" do
    runtime.state.update(port: 8890, image: OLDER)
    runtime.start_server(image: PINNED)
    assert_equal [ PINNED, OLDER ], [ runtime.state.image, runtime.state.previous_image ], "an older pin is the way back"

    runtime.repair("rollback")
    up = @machine.commands_matching(/ compose .* up /).last
    assert_equal OLDER, up.env["BRAIN_HINDSIGHT_IMAGE"]
    assert_includes up.argv, "--force-recreate"
    assert_equal [ OLDER, nil ], [ runtime.state.image, runtime.state.previous_image ]

    runtime.state.update(image: PINNED, previous_image: nil)
    assert_equal I18n.t("memory.runtime.failures.no_previous_image"), assert_raises(Run::Failure) { runtime.repair("rollback") }.message
  end

  # The review's nit: after a rollback, the next start, pull or recreate must not bring the failed image back.
  test "stays on the image it rolled back to" do
    runtime.state.update(port: 8890, image: PINNED, previous_image: OLDER)
    runtime.repair("rollback")

    runtime.start_server
    runtime.repair("recreate")
    runtime.repair("pull")
    assert_equal [ OLDER ], @machine.commands_matching(/ compose .* (up|pull) /).map { it.env["BRAIN_HINDSIGHT_IMAGE"] }.uniq
    assert_equal OLDER, runtime.state.image
  end

  test "never rolls back to an image that is not Hindsight's by digest, whatever the state file says" do
    runtime.state.update(port: 8890, image: PINNED, previous_image: "ghcr.io/vectorize-io/hindsight:latest")

    assert_equal I18n.t("memory.runtime.failures.no_previous_image"), assert_raises(Run::Failure) { runtime.repair("rollback") }.message
    assert_empty @machine.commands_matching(/ compose .* up /)
  end

  # P5-10g: a caller names the image (the update names the file's pin, never `current_image`), and
  # after a rollback the way back is the image the state already runs.
  test "pulls and starts the image a caller names, over current_image, and after a rollback goes back to the image the state runs" do
    runtime.state.update(port: 8890, image: OLDER, previous_image: nil)

    runtime.pull_image(image: PINNED)
    runtime.start_server(recreate: true, image: PINNED)
    assert_equal [ PINNED, PINNED ], @machine.commands_matching(/ compose .* (pull|up) /).map { it.env["BRAIN_HINDSIGHT_IMAGE"] }
    assert_equal [ PINNED, OLDER ], [ runtime.state.image, runtime.state.previous_image ]

    runtime.state.update(image: OLDER, previous_image: nil)
    runtime.start_server(rollback: true, image: OLDER)
    assert_equal [ OLDER, nil ], [ runtime.state.image, runtime.state.previous_image ]
    assert_equal "d311bdee313f", Memory::Runtime.short_image(PINNED)
  end

  test "pulls the image again and recreates the server on the pull repair" do
    run = start(:memory_repair_pull)
    run.execute_now

    assert run.reload.succeeded?
    assert_equal [ "pull", "up" ], @machine.commands_matching(/ compose /).map { it.argv[it.argv.index(Memory::Runtime::Compose::FILE.to_s) + 1] } - [ "ps" ]
    assert_includes @machine.commands_matching(/ compose .* up /).sole.argv, "--force-recreate"
  end

  test "tells a second worker the server is busy while another holds its lock, and touches nothing" do
    run = start(:memory_repair_recreate)

    runtime.lock.hold { run.execute_now }

    assert run.reload.failed?
    assert_equal I18n.t("memory.runtime.failures.busy"), run.steps.first.message
    assert_empty @machine.commands_matching(/ compose .* (up|pull) /)
  end

  test "names the cause a command's output shows, never the output itself" do
    {
      "Error response from daemon: Bind for 127.0.0.1:8890 failed: port is already allocated" => :port_busy,
      "write /var/lib/docker/tmp/x: no space left on device" => :disk_full,
      "Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running?" => :runtime_stopped,
      "failed to copy: httpReadSeeker: failed open: unexpected EOF" => :download_interrupted,
      "dependency failed to start: container brain3-hindsight is unhealthy" => :server_unhealthy
    }.each do |out, cause|
      @machine.answer(/ compose .* up /, Memory::Runtime::Machine::Result.new(ok: false, out:, code: 1, timed_out: false))
      failure = assert_raises(Run::Failure) { runtime.start_server }

      assert_equal I18n.t(cause, scope: "memory.runtime.failures"), failure.message, out
      assert_no_match %r{/|docker\.sock|compose}, failure.message
    end

    @machine.answer(/ compose .* up /, Memory::Runtime::Machine::Result.failed(timed_out: true))
    assert_equal I18n.t("memory.runtime.failures.timed_out"), assert_raises(Run::Failure) { runtime.start_server }.message
  end

  test "starts LM Studio's server when it is off, and says so when it does not come up" do
    @lm_studio_up = false
    @machine.answer(%r{lms server start}, ->(_) { @lm_studio_up = true })
    runtime.start_lm_studio
    assert @machine.commands_matching(%r{lms server start}).sole.then { !it.output }, "nobody reads the daemon's output"

    @lm_studio_up = false
    @machine.answer(%r{lms server start}, true)
    assert_equal I18n.t("memory.runtime.failures.lm_studio_stopped"), assert_raises(Run::Failure) { runtime.start_lm_studio }.message
  end

  test "leaves LM Studio alone when the embeddings slot is not local" do
    MemorySetup.create!(mode: "embed", providers: { "embeddings" => "cohere" })
    @lm_studio_up = false
    local = Memory::Runtime.new

    local.install_lm_studio
    local.download_model
    local.start_lm_studio
    assert_empty @machine.commands_matching(/lms/)
    assert_not_requested :get, Memory::Runtime::LmStudio::MODELS_URL
  end

  test "runs the verify sequence against the server at the port the runtime picked" do
    runtime.state.update(port: 8893, image: PINNED)
    run = start(:memory_verify)

    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    assert_requested :get, "http://127.0.0.1:8893/health"
    assert_requested :post, "http://127.0.0.1:8893/v1/default/banks/brain/memories"
    assert_equal "chunks", @hindsight.banks.dig("brain", :config, "retain_extraction_mode"), "a missing bank is created"
    assert_nil @hindsight.banks.dig("brain", :documents, "BRAIN-VERIFY")
    assert EgressEntry.where(purpose: "memory.server").all? { it.classification == "local" && it.host == "127.0.0.1" }
  end

  test "stops the verify sequence at the check that fails, with the provider's cause" do
    stub_request(:get, "http://127.0.0.1:8890/health").to_return(status: 200, body: { status: "unhealthy", database: "disconnected" }.to_json)
    run = start(:memory_verify)

    run.execute_now

    assert run.reload.failed?
    assert_equal %w[ falhou a-fazer a-fazer a-fazer a-fazer ], run.steps.map(&:state)
    assert_equal I18n.t("hindsight.checks.unhealthy"), run.steps.first.message
  end

  test "says in words that the server did not answer, never an exception's name" do
    stub_request(:get, "http://127.0.0.1:8890/health").to_raise(Errno::ECONNREFUSED)
    run = start(:memory_verify)

    run.execute_now

    assert_equal I18n.t("hindsight.checks.unreachable"), run.reload.steps.first.message
    assert_no_match(/Errno|::/, run.steps.first.message)
  end

  test "says memory is off when there is no provider to verify" do
    extensions(:hindsight).update!(enabled: false)
    run = start(:memory_verify)

    run.execute_now

    assert_equal I18n.t("memory.runtime.failures.memory_off"), run.reload.steps.first.message
  end

  test "diagnoses what is wrong, worst first, and changes nothing" do
    runtime.state.update(made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    assert runtime.diagnose.ok?

    @lm_studio_up = false
    assert_equal [ "lm_studio_stopped", "start_lm_studio" ], diagnosis
    @machine.answer(/ compose .* ps /, %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"running","Health":"unhealthy"}))
    assert_equal [ "lm_studio_stopped", "start_lm_studio" ], diagnosis, "no server gets well without the vectors it asks for (#406)"
    @lm_studio_up = true
    assert_equal [ "server_unhealthy", "recreate" ], diagnosis
    @machine.answer(/ compose .* ps /, STOPPED)
    assert_equal [ "server_stopped", "start_server" ], diagnosis
    @machine.answer(/ compose .* ps /, "")
    assert_equal [ "server_missing", "install" ], diagnosis
    @machine.answer(/ info --format /, false)
    assert_equal [ "runtime_stopped", "start_runtime" ], diagnosis
    @machine.files.subtract([ Memory::Runtime::OrbStack::APP, @machine.home.join(".orbstack/bin/docker").to_s ])
    assert_equal [ "runtime_missing", "install" ], diagnosis

    assert_empty @machine.commands_matching(/ (up|pull|start|stop|down|rm|create) /)
  end

  test "runs a checkout's server under its own project, container and ports, never the installed Brain's" do
    Memory::Runtime.development = true
    runtime.start_server

    up = @machine.commands_matching(/ compose .* up /).sole
    assert_equal [ "-p", "brain-dev" ], up.argv[2, 2]
    assert_equal [ Memory::Runtime::Compose::FILE.to_s, Memory::Runtime::Compose::DEV_FILE.to_s ], up.argv.each_cons(2).select { it.first == "-f" }.map(&:last)
    assert_equal "18890", up.env["BRAIN_HINDSIGHT_PORT"]
    assert_equal "http://127.0.0.1:18890", Memory::Runtime.server_url
    assert @machine.data_dir.join("tmp/memory/brain-dev.lock").exist?
  ensure
    Memory::Runtime.development = false
  end

  test "reads Compose's answer as lines of JSON or as one array" do
    @machine.answer(/ compose .* ps /, "[#{HEALTHY}]")
    assert_equal :healthy, runtime.server_status

    @machine.answer(/ compose .* ps /, "#{STOPPED}\n")
    assert_equal :exited, runtime.server_status
  end

  # The owner's containers and services are never named, stopped or removed (B-10, AGENTS.md), whatever runs.
  test "only ever works on its own project, never stops, removes or kills anything, and never stops LM Studio" do
    clean_mac
    start(:memory_install).execute_now
    Memory::Runtime::REPAIRS.each do |repair|
      runtime.state.update(previous_image: OLDER) if repair == "rollback"
      start(:"memory_repair_#{repair}").execute_now
    end
    runtime.diagnose

    docker = @machine.calls.select { it.argv.first.end_with?("/docker") }
    assert docker.any?
    assert docker.select { it.argv.second == "context" }.all? { it.argv.third == "inspect" }, "a context is only read"
    volumes = docker.select { it.argv.second == "volume" }.map { it.argv.drop(2) }.uniq
    assert_equal [ [ "ls", "--filter", "name=brain3-memory-data-", "--format", "{{.Name}}" ] ], volumes, "volumes are only listed, and only Brain's own (#406)"
    assert docker.select { it.argv.second == "ps" }.all? { it.argv.include?("label=com.docker.compose.project=brain3-memory") }, "only its own container is looked at (#406)"
    docker.reject { it.argv.second.in?(%w[ info context volume ps ]) }.each do |call|
      assert_equal [ "compose", "-p", "brain3-memory", "--project-directory", @machine.data_dir.to_s ], call.argv[1, 5], call.line
      assert call.argv.each_cons(2).select { it.first == "-f" }.all? { it.last.start_with?("/") }, call.line
    end
    forbidden = /\b(stop|down|rm|kill|restart|unload|unload-all|prune|rmi)\b|container_name|segundo-cerebro|\b8888\b/
    assert_empty @machine.lines.grep(forbidden)
    assert @machine.calls.all? { it.timeout.positive? }
  end

  private
    def runtime
      Memory::Runtime.new
    end

    def start(kind)
      acting_as(:owner) { Run.start(kind) }
    end

    def diagnosis
      runtime.diagnose.then { [ it.problem, it.repair ] }
    end

    def pin(name, url, **checks)
      Memory::Runtime::Installer::Pin.new(name:, url:, **checks)
    end

    # A Mac with nothing of the runtime's: no OrbStack, no LM Studio, no server, no model.
    def clean_mac
      @machine.files = Set[]
      @lm_studio_up = false
      started = false
      downloaded = false
      lms = @machine.home.join(".lmstudio/bin/lms").to_s
      stub_request(:get, "https://cdn-updates.orbstack.dev/arm64/OrbStack_demo.dmg").to_return(body: ORBSTACK_IMAGE)
      stub_request(:get, "https://lmstudio.ai/install.sh").to_return(body: LM_STUDIO_SCRIPT)
      @machine.answer(%r{codesign --display}, "Identifier=dev.kdrag0n.MacVirt\nTeamIdentifier=HUAQ24HBR6\n")
      @machine.answer(%r{/usr/bin/ditto}, ->(argv) { @machine.files << argv.last; true })
      @machine.answer(%r{/usr/bin/open -g -a}, ->(_) { started = true; @machine.files << @machine.home.join(".orbstack/bin/docker").to_s; true })
      @machine.answer(/ info --format /, ->(_) { started && "29.8.2" })
      @machine.answer(%r{/bin/bash -s -- --no-modify-path}, ->(_) { @machine.files << lms; true })
      @machine.answer(%r{lms ls}, ->(_) { downloaded ? MODEL : "" })
      @machine.answer(%r{lms get}, ->(_) { downloaded = true })
      @machine.answer(%r{lms server start}, ->(_) { @lm_studio_up = true })
    end
end
