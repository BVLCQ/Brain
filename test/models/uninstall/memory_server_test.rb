require "test_helper"
require_relative "../../support/fake_docker"

# The memory server in an uninstall (P8-20): what goes is what is proved to be this Brain's, and what stays is said.
class Uninstall::MemoryServerTest < ActiveSupport::TestCase
  MOMENT = "20261230101500"

  setup do
    @machine = FakeRuntimeMachine.new(data_dir: Pathname(Dir.mktmpdir("dados-da-padaria-")).realpath)
    @docker = FakeDocker.new(@machine)
    Memory::Runtime.machine = @machine
  end

  teardown { FileUtils.rm_rf(@machine.data_dir) }

  test "takes the container, and leaves the volumes while he keeps his data" do
    remembered
    container = @docker.serve(@machine.data_dir)

    assert_equal :ours, server.standing
    assert_equal FakeDocker::FIRST, server.volumes
    assert_empty server.call(data: false)

    assert_empty @docker.containers
    assert_equal FakeDocker::FIRST, @docker.volumes
    assert_equal [ "stop -t 30 #{container.id}", "rm --force #{container.id}", "network rm brain3-memory_default" ], @docker.did(/docker (stop|rm|network)/).map { it.split("docker ").last }
  end

  test "takes the volumes too with his data, those of a memory started over and those it left included" do
    fresh = Memory::Runtime::Compose.volume_names("brain3-memory", MOMENT)
    remembered(volumes: MOMENT, left: FakeDocker::FIRST)
    @docker.volumes.concat(FakeDocker::FIRST)
    @docker.serve(@machine.data_dir, volumes: fresh)
    told = nil

    assert_empty server.call(data: true) { told = @docker.volumes.dup }

    assert_empty @docker.volumes
    assert_equal (FakeDocker::FIRST + fresh).sort, told.sort, "Brain forgets what the server had before the first volume goes"
  end

  test "never touches another Brain's server, nor the volumes that one uses" do
    remembered
    @docker.serve("/outra/pasta")

    assert_equal :other, server.standing
    left = server.call(data: true) { flunk "nothing is forgotten" }

    assert_equal %i[ volumes_in_use ], left.map(&:key)
    assert_match(%r{contêiner brain3-hindsight, da pasta /outra/pasta\..*nome antigo da sua, apague primeiro o contêiner}, left.sole.to_s)
    assert_equal [ 1, FakeDocker::FIRST ], [ @docker.containers.size, @docker.volumes ]
    assert_empty @docker.did(/docker (stop|rm|network rm|volume rm)/)
  end

  test "takes its own of two, and keeps the volumes both had" do
    remembered
    @docker.serve("/outra/pasta", name: "outro")
    @docker.serve(@machine.data_dir)

    assert server.keeps_volumes?
    assert_equal %i[ volumes_in_use ], server.call(data: true).map(&:key)
    assert_equal %w[ outro ], @docker.containers.map(&:name)
    assert_empty @docker.did(/network rm/), "the other one's network"
    assert_equal FakeDocker::FIRST, @docker.volumes
  end

  test "keeps the volumes where another Brain may be on this computer" do
    remembered
    @docker.serve(@machine.data_dir)

    left = server(shared: true).call(data: true)

    assert_empty @docker.containers
    assert_equal FakeDocker::FIRST, @docker.volumes
    assert_match(/brain3-memory_brain3-hindsight-data.*outro Brain deste computador/, left.sole.to_s)
  end

  test "takes one that stopped, and sees no other project's nor another service's" do
    remembered
    @docker.serve(@machine.data_dir, name: "seu-projeto", project: "forno")
    @docker.serve(@machine.data_dir, name: "banco", service: "banco")
    assert_not server.container?
    @docker.serve(@machine.data_dir, running: false)
    assert server.container?

    server.call(data: false)

    assert_equal %w[ seu-projeto banco ], @docker.containers.map(&:name)
  end

  test "takes the volumes of the memory before a try, and of the try that did not hold, by the state file alone" do
    before, tried = [ 28, 29 ].map { |day| Time.utc(2026, 12, day, 10, 15).strftime("%Y%m%d%H%M%S") }.map { |moment| [ moment, Memory::Runtime::Compose.volume_names("brain3-memory", moment) ] }
    { former: before, tried: }.each do |kept, (moment, names)|
      remembered(former: nil, tried: nil, kept => { volumes: moment })
      @docker.volumes.replace(names)

      assert_equal [ :ours, false ], [ server.standing, server.container? ], kept
      assert_empty server.call(data: true), kept
      assert_empty @docker.volumes, kept
    end
  end

  test "leaves alone volumes of the project that nothing proves are its own, and says so" do
    @docker.volumes.concat(FakeDocker::FIRST).push("brain3-memory-notas", "segundo-cerebro_hindsight-data")

    assert_equal :unsure, server.standing
    assert_equal FakeDocker::FIRST, server.volumes
    server.call(data: true)

    assert_equal 4, @docker.volumes.size
  end

  test "tells its folder through a link, and no folder from an empty label" do
    link = Pathname(Dir.mktmpdir).join("atalho").tap { it.make_symlink(@machine.data_dir) }
    @docker.serve(link)
    assert_equal :ours, server.standing

    @docker.containers.clear
    @docker.serve("")
    remembered
    Dir.chdir(@machine.data_dir) { assert_equal :other, server.standing, "an empty path is the folder Brain runs from" }
  ensure
    FileUtils.rm_rf(link.dirname)
  end

  # Each cut leaves a Brain that is asked again: what it finds then is what is still there, by the state file where the container went.
  test "finishes after a cut between any two steps" do
    %w[ stop rm network volume ].each do |step|
      @docker.containers.clear
      @docker.volumes.clear
      remembered
      @docker.serve(@machine.data_dir)
      @docker.before = ->(argv) { raise Interrupt if argv.first == step && argv[1] != "ls" }
      assert_raises(Interrupt, step) { server.call(data: true) }

      @docker.before = nil
      assert_equal :ours, server.standing, "after a cut at #{step}"
      assert_empty server.call(data: true), step
      assert_equal [ [], [] ], [ @docker.containers, @docker.volumes ], step
    end
  end

  test "says what stayed when Docker is off, points elsewhere, stops in the middle or does not let go" do
    remembered
    container = @docker.serve(@machine.data_dir)
    @docker.off = true
    assert_equal :silent, server.standing
    assert_equal %i[ server volumes ], server.call(data: true).map(&:key)
    assert_equal %i[ server ], server.call(data: false).map(&:key)

    @docker.off = false
    @machine.answer(/ context inspect /, "tcp://nuvem.exemplo:2375")
    assert_equal :silent, server.standing
    assert_match(/aponta para outra máquina/, server.call(data: false).sole.to_s)
    @machine.answers.shift

    @docker.stuck << container.id
    assert_equal %i[ container volumes ], server.call(data: true).map(&:key)
    @docker.stuck.replace([ FakeDocker::FIRST.last ])
    assert_equal [ [ :volumes, FakeDocker::FIRST.last ] ], server.call(data: true).map { [ it.key, it.values[:names] ] }

    @docker.stuck.clear
    @docker.serve(@machine.data_dir)
    @docker.before = ->(argv) { @docker.off = true if argv.first == "rm" }
    assert_equal %i[ server volumes ], server.call(data: true).map(&:key)
  end

  test "asks about nothing where Brain never had a server, whatever Docker says or fails at" do
    assert_equal :none, server.standing
    @docker.off = true
    assert_equal :none, server.standing
    @machine.files.clear
    assert_equal :none, server.standing
    @docker.off = false
    @machine.installed!
    @docker.serve("/outra/pasta")
    assert_equal :none, server.standing
    @machine.answer(/docker/, ->(_) { raise ArgumentError, "a fault of Brain's own" })
    assert_equal :none, server.standing
    remembered
    assert_equal :silent, server.standing
    assert_equal %i[ server ], server.call(data: false).map(&:key)
  end

  test "is busy while a worker has the project's lock, and touches nothing then" do
    remembered
    @docker.serve(@machine.data_dir)

    Memory::Runtime.new.lock.hold do
      assert server.busy?
      assert_equal %i[ server_busy ], server.call(data: false).map(&:key)
    end
    assert_not server.busy?
    assert_equal 1, @docker.containers.size
  end

  test "stops the local decider, and says when it did not stop" do
    assert_empty server.stop_decider, "none here"
    decider = Memory::Runtime.new.decider
    @machine.decider_installed!
    File.open(decider.server_lock, File::RDWR | File::CREAT) do |held|
      held.flock(File::LOCK_EX)
      @machine.open_pids_by_path = { decider.server_lock.to_s => [ 41 ] }
      assert_match(/decisor local continua ligado/, server.stop_decider.sole.to_s)

      @machine.processes = [ Memory::Runtime::Machine::ProcessEntry.new(pid: 41, command: "python #{Memory::Runtime::Mlx::LAUNCHER_MARK} #{decider.model_dir} 8870") ]
      @machine.on_stop = ->(_) { held.flock(File::LOCK_UN) }
      assert_empty server.stop_decider
    end
    assert_equal [ 41 ], @machine.stopped_pids
  end

  private
    def server(shared: false) = Uninstall::MemoryServer.new(shared:)

    # What the runtime's state file says after a server was made here.
    def remembered(**state)
      Memory::Runtime::State.new(@machine.data_dir).update(image: Memory::Runtime::Compose::PINNED_IMAGE, port: 8890, volumes: nil, left: nil, **state)
    end
end
