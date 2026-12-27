require "etc"

# What the memory runtime (Memory::Runtime) reads of this machine and the commands it runs on it. Tests hand the runtime a
# fake with the same methods (test/support/fake_runtime_machine.rb), as Saúde's tests hand Health::Checks a fake machine,
# so no test installs, starts or stops anything here.
#
# Every command is an argument list run with no shell, the program by its absolute path, under a deadline:
# - the environment is only what the caller passes (`unsetenv_others`), never Brain's own, where keys may live;
# - the child gets /dev/null for its input and no descriptor of Brain's but the pipe it writes to (`close_others`);
# - a program it leaves running (a daemon `orb start` wakes) may keep that pipe open, so the read has the same deadline:
#   a command that exited is judged by its status, with whatever it wrote by then (pitfall 20);
# - a command that outlives its deadline is stopped with its whole process group: TERM, a grace while the group
#   leaves, then KILL to whatever is left, always, so a child that ignores TERM goes too. A process the system does not
#   let Brain signal (the root child of `pkexec`) survives that; the runtime knows which steps run as root and says so.
class Memory::Runtime::Machine
  Result = Data.define(:ok, :out, :code, :timed_out) do
    def self.failed(out = "", timed_out: false) = new(ok: false, out:, code: nil, timed_out:)

    def ok? = ok

    def timed_out? = timed_out
  end

  # One process of this machine, as the kernel names it: its pid, and its whole command line.
  ProcessEntry = Data.define(:pid, :command) do
    def self.from(line)
      match = line.match(/\A\s*(\d+)\s+(.+)\z/) or return nil
      new(pid: match[1].to_i, command: match[2].strip)
    end
  end

  # The most a command's output is kept: enough for the cause of a failure, never a flood in memory.
  OUTPUT_LIMIT = 64.kilobytes
  # The descriptor a program finds the lock it inherits on.
  LOCK_FD = 3

  # How long a command that exited may leave its output pipe held by a child before the read gives up.
  READ_GRACE = 2

  # How long a stopped group gets between TERM and KILL.
  TERM_GRACE = 5

  # How often a stopping group is asked whether it is gone.
  GROUP_POLL = 0.05

  # Where lsof lives, by its fixed paths: the stop of the local decider asks it who has the lock file open.
  LSOF_PROGRAMS = %w[ /usr/sbin/lsof /usr/bin/lsof ].freeze

  # What the process table's read may keep: a busy machine's `ps` is wider than a failure's cause (OUTPUT_LIMIT).
  PROCESS_TABLE_LIMIT = 1.megabyte

  # The lsof a test replaces with none (its own constant goes back after each test).
  cattr_accessor :lsof_programs, default: LSOF_PROGRAMS

  def initialize(term_grace: TERM_GRACE)
    @term_grace = term_grace
  end

  def platform
    Brain::Platform.current
  end

  def home
    Pathname(Dir.home)
  end

  def user
    Etc.getpwuid(Process.uid).name
  end

  # The installed Brain's data folder, or the checkout's storage/ (Health::Machine).
  def data_dir
    Health::Checks.machine.data_dir
  end

  def exist?(path)
    File.exist?(path)
  end

  def executable?(path)
    File.file?(path) && File.executable?(path)
  end

  # The program's absolute path in the folders of `path`, or nil.
  def which(name, path:)
    path.split(File::PATH_SEPARATOR).map { File.join(it, name) }.find { executable?(it) }
  end

  # Whether nothing listens on the loopback port, IPv4 and IPv6 (Outbound::Loopback): a bind is the test, and nothing
  # connects anywhere.
  def port_free?(port)
    Outbound::Loopback.port_free?(port)
  end

  def rename(from, to)
    File.rename(from, to)
  end

  # Removes an app copy the runtime staged, and nothing else: only a path of the staging name is ever removed.
  def remove_staged(path)
    if path.to_s.match?(/\A#{Regexp.escape(Memory::Runtime::OrbStack::STAGING)}\h{16}\z/)
      FileUtils.rm_rf(path)
    else
      raise ArgumentError, "not a staged copy: #{path.inspect}"
    end
  end

  def pause(seconds)
    sleep seconds
  end

  # Runs the program with exactly `env`, and answers a Result. `stdin` is text the program reads (a script checked in
  # memory, so the bytes judged are the bytes run); `output: false` sends its output to /dev/null, for a program that
  # starts a daemon whose output nobody reads; `chdir` is the folder it runs in (a restricted agent's, Harness::Machine);
  # `limit` caps what is kept of its output (a full `ps` table is bigger than a failure's cause needs); `lock` is an open file it inherits,
  # so a lock on it stands until the program ends too, though Brain died before (a restricted agent's, Harness::Session).
  def run(argv, env:, timeout:, stdin: nil, output: true, chdir: nil, limit: OUTPUT_LIMIT, lock: nil)
    argv = argv.map(&:to_s)
    raise ArgumentError, "a command runs by its absolute path: #{argv.first.inspect}" unless argv.first&.start_with?("/")
    deadline = deadline_in(timeout)

    feed, input = stdin ? IO.pipe : [ File::NULL, nil ]
    reading, writing = output ? IO.pipe : [ nil, File::NULL ]
    begin
      # `[program, program]` is never handed to a shell, whatever the arguments hold; no `chdir` hands spawn none
      # (`nil.to_s` would be the empty folder, `Errno::ENOENT`).
      pid = Process.spawn(env, [ argv.first, argv.first ], *argv.drop(1), unsetenv_others: true, close_others: true,
        pgroup: true, in: feed, out: writing, err: writing, **{ chdir: chdir&.to_s, LOCK_FD => lock }.compact)
    ensure
      feed.close if input
      writing.close if reading
    end

    finish pid, input, stdin, reading, deadline, limit
  rescue SystemCallError => error
    Result.failed(error.message)
  ensure
    [ input, reading ].compact.each { it.close unless it.closed? }
  end

  # Starts a server that outlives the step that starts it (the local decider, Memory::Runtime::Mlx): the same rules as
  # `run` (absolute path, no shell, exactly `env`, no descriptor of Brain's), in a process group of its own, its input
  # /dev/null and its output to `log`, a file only the owner reads, the previous start's kept as `<log>.1`, so the log
  # never grows past two starts. Brain never signals it by its pid (pitfall 14), and whether it runs is the lock it
  # holds. Answers its child, the thread that reaps it, which tells the starting step whether it already exited (a
  # server that dies as it loads is a failure at once, not a wait); nil when it could not be spawned.
  def spawn_detached(argv, env:, log:)
    argv = argv.map(&:to_s)
    raise ArgumentError, "a command runs by its absolute path: #{argv.first.inspect}" unless argv.first&.start_with?("/")

    rotate(log)
    File.open(log, File::WRONLY | File::APPEND | File::CREAT, 0o600) do |out|
      out.chmod(0o600)
      pid = Process.spawn(env, [ argv.first, argv.first ], *argv.drop(1), unsetenv_others: true, close_others: true,
        pgroup: true, in: File::NULL, out:, err: out)
      Process.detach(pid)
    end
  rescue SystemCallError
    nil
  end

  # Whether a process holds the flock on the file now (Memory::Runtime::Lock#held?): a shared probe, given back at once,
  # never a file made or removed. The answer may change the moment it is given.
  def lock_held?(path)
    File.open(path, File::RDONLY) do |file|
      if file.flock(File::LOCK_SH | File::LOCK_NB)
        file.flock(File::LOCK_UN)
        false
      else
        true
      end
    end
  rescue Errno::ENOENT
    false
  end

  # The machine's processes, as the kernel names them now (`ps`): each pid with its whole command line. Asked at
  # the moment it is needed, never kept — a remembered pid is how the wrong thing gets killed (ADR-0020 item 5).
  # The table of a busy machine is bigger than a failure's cause, so the read takes its own limit; a table past
  # even that reads short, and the stop refuses rather than guess (MEMORY table, newest pids last).
  def processes
    result = run([ "/bin/ps", "axo", "pid=,command=" ], env: { "PATH" => "/usr/bin:/bin:/usr/sbin:/sbin", "LANG" => "C" },
      timeout: 30, limit: PROCESS_TABLE_LIMIT)
    return [] unless result.ok?

    result.out.lines.filter_map { ProcessEntry.from(it.chomp) }
  end

  # The pids with `path` open right now (lsof's F output): the first question of a stop — who holds the decider's
  # lock file — asked of the kernel at stop time. Empty when lsof is missing, fails, or names nobody.
  def open_pids(path)
    program = lsof_programs.find { executable?(it) } or return []
    result = run([ program, "-Fpn", path.to_s ], env: { "LANG" => "C" }, timeout: 30)
    return [] unless result.ok?

    result.out.lines.select { it.start_with?("p") }.filter_map { it.delete_prefix("p").to_i.presence }.uniq
  end

  # Whether the pid leads its process group (the decider's server is spawned in a group of its own): the guard
  # before a group is signalled.
  def group_leader?(pid)
    Process.getpgid(pid) == pid
  rescue Errno::ESRCH
    false
  end

  # Stops a group Brain identified as its own (Memory::Runtime::Mlx#stop): TERM, the grace while any of the group
  # is left, then KILL whatever is left, always — the grammar a run's deadline uses, for a group the kernel named
  # now, never a remembered one.
  def stop_group!(pid, grace: TERM_GRACE)
    signal_group("TERM", pid)
    deadline = deadline_in(grace)
    sleep GROUP_POLL while group_alive?(pid) && left(deadline).positive?
    signal_group("KILL", pid)
  end

  private
    # One generation: the last start's log becomes `<log>.1`, over the one before.
    def rotate(log)
      File.rename(log, "#{log}.1")
    rescue Errno::ENOENT
      nil
    end

    def finish(pid, input, stdin, reading, deadline, limit)
      waiter = Process.detach(pid)
      writer = input && Thread.new { give(input, stdin) }.tap { it.report_on_exception = false }
      out = String.new(encoding: Encoding::BINARY)
      reader = reading && Thread.new { read_capped(reading, out, limit) }.tap { it.report_on_exception = false }

      if waiter.join(left(deadline))
        reader&.join(READ_GRACE)
        Result.new(ok: waiter.value.success?, out: text(out), code: waiter.value.exitstatus, timed_out: false)
      else
        stop_group(pid, waiter)
        Result.failed(text(out), timed_out: true)
      end
    ensure
      [ reader, writer ].compact.each(&:kill)
    end

    # A program that exits without reading all its input is judged by its status, not by the broken pipe.
    def give(input, text)
      input.write(text)
    rescue Errno::EPIPE, IOError
      nil
    ensure
      input.close unless input.closed?
    end

    def read_capped(io, out, limit)
      loop do
        chunk = io.readpartial(16.kilobytes)
        out << chunk.byteslice(0, limit - out.bytesize) if out.bytesize < limit
      end
    rescue EOFError, IOError
      out
    end

    def text(out)
      out.dup.force_encoding(Encoding::UTF_8).scrub
    end

    # TERM, the grace while any of the group is left, then KILL whatever is left, always. macOS answers EPERM for a
    # group of zombies, so a refusal counts as alive: at worst the grace runs out before the KILL.
    def stop_group(pid, waiter)
      stop_group!(pid, grace: @term_grace)
      waiter.join(@term_grace)
    end

    def signal_group(signal, pid)
      Process.kill(signal, -pid)
    rescue Errno::ESRCH, Errno::EPERM
      nil
    end

    def group_alive?(pid)
      Process.kill(0, -pid)
      true
    rescue Errno::ESRCH
      false
    rescue Errno::EPERM
      true
    end

    def deadline_in(seconds)
      raise ArgumentError, "every command has a deadline" unless seconds.is_a?(Numeric) && seconds.positive?

      Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
    end

    def left(deadline)
      [ deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC), 0 ].max
    end
end
