# A PDF's text, read with pdf-reader (pure Ruby, the same on every system, N-10) in a process of its own (ADR-0026), since the
# file is whatever an agent or an unattended run saved: 688 bytes of it may ask for a gigabyte, and one number in it may hold the
# interpreter for a minute (#68). No limit the reader keeps on itself holds then, so both are kept here, where the file does not
# reach: past SECONDS, or past MEMORY as the system measures it, the reader is killed by its pid, and Brain goes on answering.
#
# - The reader (bin/brain-pdf-text) gets the file open, and nothing of Brain's: no environment, no path, no other descriptor.
# - Its memory is what it has resident, or what its virtual size grew by since before it saw the file, whichever is more. The
#   second says so before the pages are touched, and counts what a system short of memory compresses or swaps away.
# - It is started by a keeper, a line of `sh` at the other end of a pipe of Brain's: once that closes, because the read ended or
#   because Brain did, killed or not, the keeper kills the reader. A reader held by one number could not see it for itself.
# - One is read at a time (TURN), so what all of them take is what one may take. Whoever waits longer than WAIT is told so.
class Original::PdfText
  CHARACTERS = Original::Transcribable::TEXT_LIMIT
  class_attribute :seconds, default: 30
  class_attribute :memory, default: 256.megabytes
  class_attribute :wait, default: 2
  class_attribute :script, default: Rails.root.join("bin/brain-pdf-text").to_s
  # How long it has to start, before it sees the file; what is waited between two measures of it, short since a system may wait
  # twice as long as asked, and in 70 ms a file came and went with a gigabyte; how long it may run with no measure.
  START, LOOK, BLIND = 20, 0.005, 2

  KEEPER = <<~SH.freeze
    "$@" <&4 4<&- 2>/dev/null &
    exec 3<&- 4<&- >&-
    echo $! >&2
    exec 2>&-
    read -r _
    kill -9 $! 2>/dev/null
    wait $!
  SH
  TURN = Thread::SizedQueue.new(1)

  # The file could not be read, and most likely would not be the next time: `why` is unreadable, memory, time or too_long.
  class Unreadable < StandardError
    attr_reader :why

    def initialize(why, detail = nil)
      @why = why
      super([ why, detail ].compact.join(": "))
    end
  end

  # It was not read this time, which says nothing of the file: another one is being read, or the reader was stopped from outside.
  class Interrupted < StandardError; end

  def initialize(path)
    @path = path
  end

  # The text, page after page; raises Unreadable or Interrupted.
  def read
    TURN.push(true, timeout: wait) or raise Interrupted, "another PDF is being read"
    begin
      File.open(@path, "rb") { |file| read_in_a_process_of_its_own(file) }
    ensure
      TURN.pop
    end
  rescue SystemCallError => error
    raise Interrupted, error.class.name
  end

  private
    def read_in_a_process_of_its_own(file)
      start file
      answer = follow
      finish
      text_of answer
    ensure
      finish
    end

    def start(file)
      theirs = []
      mine = ->(end_of_theirs) { IO.pipe.then { |reading, writing| end_of_theirs == :read ? [ theirs.push(reading).last, writing ] : [ theirs.push(writing).last, reading ] } }
      held, @leash = mine.call(:read)
      word, @word = mine.call(:read)
      out, @out = mine.call(:write)
      pids, @pids = mine.call(:write)
      @out.binmode
      @keeper = Process.spawn({}, "/bin/sh", "-c", KEEPER, "brain-pdf-text", RbConfig.ruby, "--disable=gems", "-EUTF-8", *self.class.load_path.flat_map { [ "-I", it ] }, script, CHARACTERS.to_s,
        in: held, out:, err: pids, 3 => file, 4 => word, unsetenv_others: true, close_others: true, pgroup: true)
    ensure
      theirs.each(&:close)
    end

    # Everything the reader wrote. What it may hold is judged between two waits for it, however fast it writes.
    def follow
      started_by = clock + START
      @reader = Integer(line_of(@pids, started_by), 10)
      line_of(@out, started_by) == "ready" or raise Interrupted, "the reader did not start"
      @size_before = measure&.last or raise Interrupted, "the reader could not be measured"
      @measured_at = clock
      @deadline = clock + seconds
      @word.puts

      answer = "".b
      loop do
        judge
        @out.wait_readable(LOOK) or next
        answer << (@out.read_nonblock(1.megabyte, exception: false) || (return ended(answer))).then { it == :wait_readable ? "" : it }
        kill_for(:too_long) if answer.bytesize > CHARACTERS * 4 + 100
      end
    end

    def ended(answer)
      @ended = true
      answer
    end

    # A line the keeper or the reader writes before the file is seen: what goes wrong until then is not the file's doing.
    def line_of(io, deadline)
      line = +""
      until line.end_with?("\n")
        io.wait_readable([ deadline - clock, 0 ].max) or raise Interrupted, "the reader did not start"
        line << (io.read_nonblock(1, exception: false) || raise(Interrupted, "the reader did not start")).then { it == :wait_readable ? "" : it }
      end
      line.chomp
    end

    def judge
      kill_for(:time) if clock > @deadline

      if (resident, virtual = measure)
        @measured_at = clock
        kill_for(:memory) if [ resident, virtual - @size_before ].max > memory
      elsif clock - @measured_at > BLIND
        raise Interrupted, "the reader could not be measured"
      end
    end

    # What the reader has resident (or swapped out), and its virtual size, in bytes; nil once it is gone.
    def measure
      if File.exist?("/proc/self/status")
        sizes = File.read("/proc/#{@reader}/status").scan(/^(VmRSS|VmSwap|VmSize):\s+(\d+) kB/).to_h.transform_values(&:to_i)
        [ sizes.values_at("VmRSS", "VmSwap").compact.sum.kilobytes, sizes["VmSize"].kilobytes ] if sizes["VmSize"]
      else
        IO.popen([ "/bin/ps", "-o", "rss=,vsz=", "-p", @reader.to_s ], err: File::NULL, close_others: true, &:read).split.map { it.to_i.kilobytes }.presence
      end
    rescue SystemCallError
      nil
    end

    def kill_for(why)
      kill
      raise Unreadable.new(why, "killed")
    end

    # Until its output ended it is there, so the pid is its own.
    def kill
      Process.kill(:KILL, @reader) if @reader && !@ended
    rescue Errno::ESRCH
      nil
    end

    # Nothing is left: the reader is killed, unless it ended, and the keeper reaps it and is reaped.
    def finish
      return unless @keeper

      kill
      [ @leash, @word, @out, @pids ].each(&:close)
      @status = Process.wait2(@keeper).last
      @keeper = nil
    end

    def text_of(answer)
      head, text = answer.split("\n", 2)
      kind, detail = head.to_s.split(" ", 2)

      if kind == "text" && text.bytesize == detail.to_i
        text.force_encoding(Encoding::UTF_8)
      elsif kind.in?(%w[ too_long memory unreadable ])
        raise Unreadable.new(kind.to_sym, detail)
      elsif stopped_from_outside?
        raise Interrupted, "the reader was stopped"
      else
        raise Unreadable.new(:unreadable, "it broke the reader")
      end
    end

    # A signal somebody sends (Brain stopping, the owner), and not one a crash raises; the keeper answers 128 and the signal.
    def stopped_from_outside?
      signal = @status.termsig || @status.exitstatus.to_i - 128
      signal.in?(Signal.list.values_at("HUP", "INT", "TERM", "KILL"))
    end

    def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    # The folders of pdf-reader and of what it needs, as the bundle has them, so the reader starts without RubyGems.
    def self.load_path
      @load_path ||= specs_of("pdf-reader").flat_map(&:full_require_paths).uniq
    end

    def self.specs_of(name)
      spec = Gem.loaded_specs.fetch(name)
      [ spec, *spec.runtime_dependencies.flat_map { specs_of(it.name) } ]
    end
    private_class_method :specs_of
end
