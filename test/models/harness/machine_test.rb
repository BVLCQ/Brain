require "test_helper"

# What Agentes reads of this machine (Harness::Machine): only an installed Brain works on the owner's own home, his PATH
# and the installer's wrapper; a checkout, a test and the bakery-demo preview get the checkout's scratch home, no PATH
# and the checkout's CLI. Nothing here reads or writes the real home: an installed machine is judged by what it names.
class Harness::MachineTest < ActiveSupport::TestCase
  setup do
    @scratch = Pathname(Dir.mktmpdir("brain-scratch-home-")).join("agents-home")
    @machine = Harness::Machine.new(scratch: @scratch)
  end

  teardown { FileUtils.rm_rf(@scratch.dirname) }

  test "works on the checkout's scratch home, with no PATH and the checkout's CLI, when Brain is not installed" do
    assert_not @machine.own_home?
    assert_equal Rails.root.join(Harness::Machine::SCRATCH), Harness::Machine.new.instance_variable_get(:@scratch)
    root = @machine.home.root
    assert_equal @scratch.realpath.to_s, root, "made on first use"
    assert_equal "", @machine.path
    assert_equal Rails.root.join("bin/brain").to_s, @machine.command
    assert_equal [ "C.UTF-8", @machine.home.root ], @machine.environment.values_at("LANG", "HOME")
    assert_equal %w[ HOME LANG LC_ALL PATH ], @machine.environment.keys.sort, "nothing else of Brain's own environment"
  end

  test "names the owner's home, PATH and the installer's wrapper on an installed Brain, and never on the preview" do
    @health_machine.installed = true
    assert @machine.own_home?
    assert_equal ENV["PATH"].to_s, @machine.path
    assert_equal Brain::Launcher::Instance.new.command_path.to_s, @machine.command

    Rails.configuration.x.preview = true
    assert_not @machine.own_home?
  ensure
    Rails.configuration.x.preview = false
  end

  test "seeds the demo's agents in the scratch home, and refuses to on the owner's" do
    @machine.seed_demo
    assert Harness::Agent.fetch("claude-code").detected?(home: @machine.home, path: "")
    assert Harness::Agent.fetch("codex").detected?(home: @machine.home, path: "")
    assert_not Harness::Agent.fetch("hermes").detected?(home: @machine.home, path: "")

    @health_machine.installed = true
    assert_raises(Brain::Error::Usage) { @machine.seed_demo }
  end

  test "demo:reset puts the scratch home back after Conectar wrote in it, so the demo's agents are detected again" do
    assert_includes Rails.root.join("lib/tasks/demo.rake").read, "Harness.machine.seed_demo"

    @machine.seed_demo
    FileUtils.rm_rf(@scratch.join(".codex"))
    @scratch.join(".claude").mkpath
    @scratch.join(".claude", "leftover").write("conectado")

    @machine.seed_demo

    assert Harness::Agent.fetch("claude-code").detected?(home: @machine.home, path: "")
    assert Harness::Agent.fetch("codex").detected?(home: @machine.home, path: "")
    assert_empty @scratch.join(".claude").children
    assert_empty @scratch.join(".codex").children
  end

  test "makes a working folder of its own, 0700, and removes only one it made" do
    folder = @machine.work_dir
    assert folder.to_s.start_with?(@scratch.to_s), "under the scratch home, never a project of the owner's"
    assert_equal 0o700, folder.stat.mode & 0o777
    assert_equal 0o700, folder.dirname.stat.mode & 0o777

    @machine.remove_work_dir(folder)
    assert_not folder.exist?

    decoy = folder.dirname.join("not-made-by-brain")
    FileUtils.mkdir_p(decoy)
    [ @scratch, folder.dirname, decoy, folder.dirname.join("..", "x" * 16) ].each do |path|
      assert_raises(ArgumentError, path.to_s) { @machine.remove_work_dir(path) }
    end
    assert decoy.directory?, "nothing else is touched"
  end

  test "answers no working folders when agents-work cannot be read or is not a folder" do
    original = Dir.method(:children)
    folder = @scratch.join("agents-work")
    FileUtils.mkdir_p(folder.dirname)
    FileUtils.touch(folder)
    assert_empty @machine.work_dirs, "a file by that name is not a folder of working folders"

    Dir.singleton_class.define_method(:children) do |path|
      path.to_s == folder.to_s ? raise(Errno::EACCES) : original.call(path)
    end
    assert_empty @machine.work_dirs, "a folder the OS refuses to list answers none, never an error"
  ensure
    Dir.singleton_class.define_method(:children, original)
    FileUtils.rm_rf(folder)
  end
end
