require "test_helper"

# The memory runtime's commands (P5-01, review pitfalls 20 and 31): real processes, the machine's own small programs
# only (`/usr/bin/env`, `/bin/sh`, Ruby), so what is proven is what the kernel does: the child gets exactly the
# environment passed and none of Brain's descriptors, its arguments never reach a shell, a child left holding the pipe
# does not hold the caller, and a command past its deadline is stopped with its group.
class Memory::Runtime::MachineTest < ActiveSupport::TestCase
  setup { @machine = Memory::Runtime::Machine.new }

  test "the program holds the lock it is handed, after whoever started it let go too" do
    Dir.mktmpdir do |folder|
      path, pid = File.join(folder, "trava"), File.join(folder, "pid")
      lock = File.open(path, File::RDWR | File::CREAT).tap { it.flock(File::LOCK_EX) }
      working = Thread.new { @machine.run([ RbConfig.ruby, "-e", "File.write(ARGV.first + '.new', Process.pid); File.rename(ARGV.first + '.new', ARGV.first); sleep 60", pid ], env: {}, timeout: 60, lock:) }
      sleep 0.05 until File.exist?(pid)
      free = -> { File.open(path) { it.flock(File::LOCK_SH | File::LOCK_NB) } }

      # What the system does to a Brain that dies: its open files are closed, and nobody unlocks anything.
      lock.close
      assert_not free.(), "the program is still at work"
      Process.kill("KILL", File.read(pid).to_i)
      working.join
      assert free.()
    end
  end

  test "gives the program exactly the environment passed, none of Brain's own" do
    ENV["HINDSIGHT_API_LLM_API_KEY"] = "chave-vazada-demo"
    ENV["SECRET_KEY_BASE_DEMO"] = "segredo-demo"

    result = @machine.run([ "/usr/bin/env" ], env: { "PATH" => "/usr/bin:/bin", "HINDSIGHT_API_EMBEDDINGS_PROVIDER" => "openai" }, timeout: 10)

    assert result.ok?
    assert_equal [ "HINDSIGHT_API_EMBEDDINGS_PROVIDER=openai", "PATH=/usr/bin:/bin" ], result.out.lines(chomp: true).sort
  ensure
    ENV.delete("HINDSIGHT_API_LLM_API_KEY")
    ENV.delete("SECRET_KEY_BASE_DEMO")
  end

  test "hands the child none of Brain's descriptors, only its input, output and errors" do
    File.open(Rails.root.join("Gemfile")) do |held|
      held.close_on_exec = false # even one Ruby would have let through stays out (close_others)
      listed = @machine.run([ RbConfig.ruby, "-e", "puts Dir.children('/dev/fd').map(&:to_i).sort" ], env: {}, timeout: 30)

      assert listed.ok?
      assert_not_includes listed.out.lines.map(&:to_i), held.fileno
    end
  end

  test "never hands its arguments to a shell" do
    Dir.mktmpdir do |dir|
      planted = File.join(dir, "planted")
      result = @machine.run([ "/bin/echo", "x; touch #{planted}", "$(touch #{planted})", "`touch #{planted}`" ], env: {}, timeout: 10)

      assert result.ok?
      assert_equal "x; touch #{planted} $(touch #{planted}) `touch #{planted}`\n", result.out
      assert_not File.exist?(planted)
    end
  end

  test "runs a program alone in its argument list as itself, never through a shell" do
    result = @machine.run([ "/bin/echo" ], env: {}, timeout: 10)

    assert result.ok?
    assert_equal "\n", result.out
  end

  # A run without a working folder hands spawn none at all: `chdir.to_s` handed the empty folder, and the spawn
  # answered `Errno::ENOENT` for every command Brain starts.
  test "runs in the folder its chdir names, and in the caller's own when none is given" do
    Dir.mktmpdir do |dir|
      result = @machine.run([ "/bin/pwd" ], env: {}, timeout: 10, chdir: dir)

      assert result.ok?
      assert_equal "#{File.realpath(dir)}\n", result.out
    end

    result = @machine.run([ "/bin/pwd" ], env: {}, timeout: 10)
    assert result.ok?, "a run without chdir hands spawn no working folder: the empty one is Errno::ENOENT"
    assert_equal "#{File.realpath(Dir.pwd)}\n", result.out, "the child runs where the caller runs"
  end

  # The local decider's server (P5-08 part 2) outlives the step that starts it, with the same rules as a command.
  test "starts a detached program with exactly the environment passed, its output to a log only the owner reads" do
    Dir.mktmpdir do |dir|
      log = Pathname(dir).join("decider.log")
      ENV["SECRET_KEY_BASE_DEMO"] = "segredo-demo"

      assert @machine.spawn_detached([ "/usr/bin/env" ], env: { "PATH" => "/usr/bin:/bin", "BRAIN_DECIDER_ENV_FILE" => "/tmp/demo.env" }, log:)

      written = 200.times.lazy.map { sleep 0.05; log.read }.find { it.lines.size >= 2 }
      assert_equal [ "BRAIN_DECIDER_ENV_FILE=/tmp/demo.env", "PATH=/usr/bin:/bin" ], written.lines(chomp: true).sort
      assert_equal 0o600, log.stat.mode & 0o777

      assert_raises(ArgumentError) { @machine.spawn_detached([ "env" ], env: {}, log:) }
      assert_not @machine.spawn_detached([ "/nonexistent/python", "-I" ], env: {}, log:), "a program that is not there is a failure, never a raise"
    ensure
      ENV.delete("SECRET_KEY_BASE_DEMO")
    end
  end

  test "keeps the last start's log as one generation, and answers a child that tells when it exited" do
    Dir.mktmpdir do |dir|
      log = Pathname(dir).join("decider.log")
      log.write("a fornada de ontem\n")

      child = @machine.spawn_detached([ "/bin/echo", "a fornada de hoje" ], env: { "PATH" => "/usr/bin:/bin" }, log:)

      assert child.join(30), "the child exits"
      assert_not child.alive?
      assert_equal "a fornada de ontem\n", Pathname("#{log}.1").read
      assert_equal "a fornada de hoje\n", log.read
      assert_equal 0o600, log.stat.mode & 0o777, "the new log is made only the owner's"
    end
  end

  test "tells a lock a process holds from one nobody holds, without taking it from a holder" do
    Dir.mktmpdir do |dir|
      path = Pathname(dir).join("server.lock")
      assert_not @machine.lock_held?(path), "no file, no holder"
      assert_not path.exist?, "the probe makes no file"

      File.open(path, File::RDWR | File::CREAT, 0o600) do |holder|
        assert_not @machine.lock_held?(path)
        holder.flock(File::LOCK_EX)
        assert @machine.lock_held?(path)
        assert @machine.lock_held?(path), "the probe left the holder its lock"
      end
      assert_not @machine.lock_held?(path), "the system drops it when the holder lets go"
    end
  end

  test "refuses a program not named by its absolute path, and a command with no deadline" do
    assert_raises(ArgumentError) { @machine.run([ "echo", "oi" ], env: {}, timeout: 10) }
    assert_raises(ArgumentError) { @machine.run([ "/bin/echo", "oi" ], env: {}, timeout: nil) }
    assert_raises(ArgumentError) { @machine.run([ "/bin/echo", "oi" ], env: {}, timeout: 0) }
  end

  test "answers a failure, never raises, for a program that is not there" do
    result = @machine.run([ "/nonexistent/docker", "info" ], env: {}, timeout: 10)

    assert_not result.ok?
    assert_not result.timed_out?
  end

  test "feeds the program its input from memory" do
    result = @machine.run([ "/bin/sh", "-s", "--", "forno" ], env: { "PATH" => "/usr/bin:/bin" }, stdin: "echo \"$1 e farinha\"\n", timeout: 10)

    assert result.ok?
    assert_equal "forno e farinha\n", result.out
  end

  test "keeps the output and errors of a failed command, for its cause" do
    result = @machine.run([ "/bin/sh", "-c", "echo 'no space left on device' >&2; exit 3" ], env: {}, timeout: 10)

    assert_not result.ok?
    assert_equal 3, result.code
    assert_match "no space left on device", result.out
  end

  # Pitfall 20: a daemon a command starts keeps its output open; the command that exited is judged by its status.
  test "returns once the command exits, though a child it left running still holds the output" do
    result = @machine.run([ "/bin/sh", "-c", "sleep 20 & echo $!" ], env: { "PATH" => "/usr/bin:/bin" }, timeout: 60)
    child = result.out.to_i

    assert result.ok?
    assert child.positive?
    assert Process.kill(0, child), "the child still runs: the call did not wait for it"
  ensure
    Process.kill("KILL", child) if child&.positive?
  end

  test "stops a command past its deadline, with every process of its group" do
    child = stopped_child("sleep 60 & echo $! > PID; wait")

    assert gone?(child), "the group's child is dead (a zombie waiting to be reaped counts as dead)"
  end

  # The review's case: KILL went out only when the leader outlived TERM, so a grandchild that ignores TERM survived.
  test "kills a grandchild that ignores TERM, after the grace, though the leader died at once" do
    child = stopped_child("sh -c 'trap \"\" TERM; exec sleep 60' & echo $! > PID; wait")

    assert gone?(child), "a child ignoring TERM still goes, by the KILL after the grace"
  end

  test "keeps at most the output limit of a command that writes without end" do
    result = @machine.run([ RbConfig.ruby, "-e", "STDOUT.write('a' * 300_000)" ], env: {}, timeout: 30)

    assert result.ok?
    assert_equal Memory::Runtime::Machine::OUTPUT_LIMIT, result.out.bytesize
  end

  test "says whether a loopback port is free by binding it, and leaves it free" do
    server = TCPServer.new("0.0.0.0", 0)
    taken = server.addr[1]

    assert_not @machine.port_free?(taken)
    server.close
    assert @machine.port_free?(taken)
  end

  # --- the stop of the local decider's group (P5-10c): the kernel's answers, for real

  test "names the machine's processes as the kernel does now, each pid with its whole command line" do
    child = Process.spawn("/bin/sleep", "30", pgroup: true)
    # A forked child is its spawner's image until it execs: a loaded machine shows it late (pitfall 30's window).
    entry = 40.times.lazy.map { sleep 0.05; @machine.processes.find { it.pid == child } }.find { it&.command&.include?("sleep") }

    assert entry, "the process we spawned is in the kernel's answer"
    assert_includes entry.command, "/bin/sleep 30"
  ensure
    reap_group(child)
  end

  test "answers who has a file open, by their pids, and nobody when lsof is not there" do
    skip "no lsof on this machine; the stop's refusals without it are tested on the fake (the lock held, the kernel naming nobody)" unless
      Memory::Runtime::Machine.lsof_programs.any? { File.file?(it) && File.executable?(it) }

    Dir.mktmpdir do |dir|
      path = Pathname(dir).join("server.lock")
      File.open(path, "w") do |held|
        assert_includes @machine.open_pids(path), Process.pid, "the caller holding it open is named"
        assert_empty @machine.open_pids(Pathname(dir).join("outra.lock")), "a file nobody has open names nobody"
      end

      Memory::Runtime::Machine.lsof_programs = []
      assert_empty @machine.open_pids(path), "no lsof, no answer: the stop refuses, and signals nothing"
    end
  ensure
    Memory::Runtime::Machine.lsof_programs = Memory::Runtime::Machine::LSOF_PROGRAMS
  end

  test "says whether a pid leads its process group" do
    leader = Process.spawn("/bin/sleep", "30", pgroup: true)
    plain = Process.spawn("/bin/sleep", "30")

    assert @machine.group_leader?(leader)
    assert_not @machine.group_leader?(plain), "a plain child runs in its spawner's group"
    assert_not @machine.group_leader?(999_999_999), "a pid that is gone leads nothing"
  ensure
    reap(leader)
    reap(plain)
  end

  # The test spawns the sleeps in groups of their own and signals THOSE groups, by the pid it spawned — never by a
  # name, never a port's holder it did not spawn. The third sleep proves no other group is touched.
  test "stops a group it identified as its own: the term, then the kill when the term is not enough" do
    child = Process.spawn("/bin/sleep", "60", pgroup: true)
    stubborn = Process.spawn(RbConfig.ruby, "-e", "trap('TERM', 'IGNORE'); sleep 60", pgroup: true)
    other = Process.spawn("/bin/sleep", "60", pgroup: true)

    @machine.stop_group!(child, grace: 2)
    assert gone?(child), "the group the stop named is gone after the term"

    @machine.stop_group!(stubborn, grace: 2)
    assert gone?(stubborn), "one that ignores the term still goes, by the kill after the grace"
    assert_not gone?(other), "a group the stop never named is untouched"
  ensure
    reap_group(child)
    reap_group(stubborn)
    reap_group(other)
  end

  private
    # Runs the script (PID in it names the file the child's pid goes to) past a short deadline, with a short grace, and
    # answers the pid of the child it left. The deadline leaves a loaded machine time to start the shell (pitfall 30).
    def stopped_child(script)
      Dir.mktmpdir do |dir|
        pid_file = File.join(dir, "child")
        result = Memory::Runtime::Machine.new(term_grace: 1).run([ "/bin/sh", "-c", script.gsub("PID", pid_file) ],
          env: { "PATH" => "/usr/bin:/bin" }, timeout: 5)

        assert result.timed_out?
        assert_not result.ok?
        File.read(pid_file).to_i.tap { assert it.positive? }
      end
    end

    # Dead, or a zombie its new parent has not reaped yet (a container's PID 1 may never reap it), polled for a while.
    def gone?(pid)
      100.times do
        return true if dead_or_zombie?(pid)
        sleep 0.05
      end
      false
    ensure
      Process.kill("KILL", pid) rescue nil # rubocop:disable Style/RescueModifier
    end

    def dead_or_zombie?(pid)
      if File.directory?("/proc/self")
        stat = File.read("/proc/#{pid}/stat")
        stat[stat.rindex(")") + 2] == "Z"
      else
        state = IO.popen([ "/bin/ps", "-o", "stat=", "-p", pid.to_s ], &:read).strip
        state.empty? || state.start_with?("Z")
      end
    rescue Errno::ENOENT, Errno::ESRCH
      true
    end

    def reap(pid)
      Process.kill("KILL", pid)
      Process.wait(pid)
    rescue Errno::ESRCH, Errno::ECHILD, Errno::EPERM
      nil
    end

    def reap_group(pid)
      Process.kill("KILL", -pid)
      Process.wait(pid)
    rescue Errno::ESRCH, Errno::ECHILD, Errno::EPERM
      reap(pid)
    end
end
