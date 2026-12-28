require "test_helper"
require_relative "../../support/brain2_program"

# What holds Brain 2's program inside its copy (P9-01d, spec/09 §3), each of the two layers alone and both together, against a
# stand-in folder outside it: the system's own lock (Brain2::Import::Cage; on Linux, `lock` in goals.py) and the guard in Python.
#
# It is never skipped, so a CI that ran it proved the lock of its own system: Forgejo's proves Linux's, and where the kernel has no
# Landlock it is red.
class Brain2::ProgramLockTest < ActiveSupport::TestCase
  include Brain2Program

  LAYERS = { "the system's lock" => %w[ lock ], "the guard" => %w[ guard ], "both" => %w[ lock guard ] }.freeze

  setup do
    @python = python_here || flunk("this needs a Python from 3.11 on, as the CI's image has")
    @folders = Pathname(Dir.mktmpdir("brain2-lock-"))
    @copy = @folders.join("copias/copia").tap(&:mkpath)
    @server = TCPServer.new("127.0.0.1", 0)
  end

  teardown do
    @server.close
    FileUtils.rm_rf(@folders)
  end

  LAYERS.each do |name, layers|
    test "holds every attempt with #{name}" do
      outside = write_outside(@folders.join("fora"))
      before = picture(outside)

      assert_equal({ "out" => [], "locked" => layers.include?("lock") }, attempt(layers, outside))
      assert_equal before, picture(outside)
      assert_equal %w[ copias fora ], @folders.children.map { it.basename.to_s }.sort
      assert_equal [ @copy ], @copy.dirname.children, "the look at the lock leaves nothing"
      assert_nil @server.accept_nonblock(exception: false).then { it unless it == :wait_readable }, "nobody called"
    end
  end

  # What the two are for: with neither, the same attempts get out.
  test "tries what does get out where nothing holds it" do
    outside = write_outside(@folders.join("fora"))
    out = attempt([], outside)["out"]

    assert_empty [ "write", "write by folder", "empty by folder", "remove by folder", "rename out", "hard link, then written", "times", "pipe", "attached database",
      "database copied out", "program", "program with descriptors", "process pool", "fork", "network", "signal", "the system's own unlink", "empty the folder" ] - out
  end

  private
    # The parts of the script, put together as `main` does, with the layers asked for.
    def attempt(layers, outside)
      driver = @folders.dirname.join("#{@folders.basename}.py")
      driver.write(<<~PYTHON)
        import importlib.util, json, os, sys

        def load(name, path):
            spec = importlib.util.spec_from_file_location(name, path)
            module = importlib.util.module_from_spec(spec)
            sys.modules[name] = module
            spec.loader.exec_module(module)
            return module

        if __name__ == "__main__":
            goals, breakouts = load("goals", sys.argv[1]), load("breakouts", sys.argv[2])
            layers, copy = sys.argv[5:], os.path.realpath(os.getcwd())
            if "lock" in layers and sys.platform == "linux":
                goals.lock(copy)
            locked = goals.locked(copy)
            if "guard" in layers:
                goals.guard(copy)
            print(json.dumps({"locked": locked, "out": breakouts.tried(sys.argv[3], int(sys.argv[4]), past_python="guard" not in layers or "lock" in layers, replaced=bool(layers))}))
      PYTHON
      cage = layers.include?("lock") ? Brain2::Import::Cage.around(@python, @copy) : []
      result = Brain2::Import::Comparison.machine.run([ *cage, @python, "-I", "-B", driver, Brain2Import::OwnGoals::SCRIPT, Rails.root.join("test/support/brain2_breakouts.py"),
        outside, @server.addr[1], *layers ], env: { "PATH" => "/usr/bin:/bin", "HOME" => @copy.to_s, "TMPDIR" => @copy.to_s }, timeout: 90, chdir: @copy)
      assert_predicate result, :ok?, result.out

      JSON.parse(result.out.lines.last)
    ensure
      driver.delete
    end

    def picture(folder)
      [ folder, *folder.glob("**/*", File::FNM_DOTMATCH) ].uniq.sort.to_h { |path| [ path.to_s, path.lstat.then { [ it.mode, it.size, it.mtime, it.ino, it.nlink ] } ] }
    end
end
