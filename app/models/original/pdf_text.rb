# A PDF's text, read with pdf-reader (pure Ruby, the same on every system, N-10) in a process of its own (ADR-0026), since the
# file is whatever an agent or an unattended run saved: 688 bytes of it may ask for a gigabyte, and one number in it may hold the
# interpreter for a minute (#68). The kernel keeps its ceilings, whatever Brain is doing: `memory` and MARGIN more than a bare
# reader, and `seconds` of processor. Brain only looks at the clock on the wall, for the reason he is told.
#
# - The reader (bin/brain-pdf-text) gets the file open, and nothing of Brain's: no environment, no path, no other descriptor.
# - On macOS the keeper starts it under `taskpolicy -m`, the system's high-water mark, which counts what it touches, small pieces
#   and large alike. There RLIMIT_AS is not enough: 900 MB in small pieces grew the size it measures by 4 MB. On Linux the reader
#   sets RLIMIT_AS and RLIMIT_DATA itself. It proves the ceiling before it touches the file, and reads nothing without one.
# - The processor's time is the file's doing, and the wall's is not: a busy computer, or one that slept, is no fault of the file.
# - It is started by a keeper, a line of `sh` at the other end of a pipe of Brain's: once that closes, because the read ended or
#   because Brain did, killed or not, the keeper kills the reader. A reader held by one number could not see it for itself.
# - One is read at a time (TURN), so what all of them take is what one may take. Whoever waits longer than `wait` is told so.
class Original::PdfText
  CHARACTERS = Original::Transcribable::TEXT_LIMIT
  class_attribute :memory, default: 256.megabytes
  class_attribute :seconds, default: 30
  # The wall holds a start alone until the reader says `reading`; from there it measures the work again (ADR-0026, #184),
  # so a slow start on a busy computer is never Brain's word over the mark's. With `wait`, no longer than a request could
  # take before (52 s); past the wall twice only while a start takes the whole of it.
  class_attribute :wall, default: 50
  # Short: a second one answers at once that another is being read, and no web thread stands in line.
  class_attribute :wait, default: 0.5
  class_attribute :script, default: Rails.root.join("bin/brain-pdf-text").to_s
  # What the kernel may refuse before Brain says so itself, and so can name memory; and what a bare Ruby takes, that the
  # high-water mark counts from its first byte.
  MARGIN, BARE = 128.megabytes, 48.megabytes
  # What is waited between two looks at the clock on the wall.
  LOOK = 0.005

  # The reader runs under `%s`, the system's high-water mark on macOS (nothing elsewhere). Descriptor 3 is the file and 4 the
  # word, as Brain hands them; the reader says `reading` on 5, which the keeper copies from 7; and 2 is the keeper's own, with
  # the reader's pid.
  KEEPER = <<~SH.freeze
    %s"$@" <&4 4<&- 3<&6 6<&- 5<&7 7<&- 2>/dev/null &
    exec 3<&- 4<&- 6<&- 7<&- >&-
    echo $! >&2
    exec 2>&-
    read -r _
    kill -9 $! 2>/dev/null
    wait $!
  SH
  # On this Mac. `utility` is the lowest standing: what it takes of the processor is what nobody else wants, and a busy machine
  # slows it as it would any other program, by the same clock on the wall.
  HIGH_WATER = "/usr/sbin/taskpolicy -m %d -c utility ".freeze

  TURN = Thread::SizedQueue.new(1)
  # Signals that somebody sends (the system short of memory, Brain stopping, the owner), and not a crash.

  # The file could not be read, and most likely would not be the next time: `why` is unreadable, memory, time or too_long.
  class Unreadable < StandardError
    attr_reader :why

    def initialize(why, detail = nil)
      @why = why
      super([ why, detail ].compact.join(": "))
    end
  end

  # It was not read, which says nothing of the file. `why`: another one is being read (busy), the wall's time ran out (slow), the
  # system closed the reader (stopped), the file is gone (missing), or the reader could not start here or prove its ceiling
  # (no_limit).
  class Interrupted < StandardError
    attr_reader :why

    def initialize(why, detail = nil)
      @why = why
      super([ why, detail ].compact.join(": "))
    end
  end

  def initialize(path)
    @path = path
  end

  # The text, page after page; raises Unreadable or Interrupted.
  def read
    TURN.push(true, timeout: wait) or raise Interrupted.new(:busy)
    begin
      File.open(@path, "rb") { |file| read_in_a_process_of_its_own(file) }
    ensure
      TURN.pop
    end
  rescue Errno::ENOENT
    raise Interrupted.new(File.exist?(@path) ? :no_limit : :missing)
  rescue SystemCallError => error
    raise Interrupted.new(:no_limit, error.class.name)
  end

  private
    def read_in_a_process_of_its_own(file)
      # The start's arm: it holds only until the reader is at work, where `follow` arms the wall again (#184).
      @deadline = clock + wall
      start file
      # On macOS the first reader ends in the proof of the ceiling, under the system's high-water mark, and a second one reads.
      answer = follow
      # On macOS the first reader ends in the proof of the ceiling, under the system's high-water mark, and a second one reads.
      answer = (start file; follow(already: true)) if answer == :proved
      text_of answer
    ensure
      finish
    end

    # Five pipes: the keeper's leash (Brain writes none of it, only holds it), the word to the reader, its answer, the keeper's line
    # with the reader's pid, and the reader's word that its ceiling held. Brain holds one end of each and the keeper the other.
    def start(file)
      pipes = Array.new(5) { IO.pipe }
      @lines = {}
      @leash, @word = pipes.first(2).map(&:last)
      leash, word = pipes.first(2).map(&:first)
      @out, @pids, @saw = pipes.drop(2).map(&:first)
      out, pids, saw = pipes.drop(2).map(&:last)
      @out.binmode
      high_water = File.executable?("/usr/sbin/taskpolicy") ? format(HIGH_WATER, (memory + MARGIN + BARE) / 1.megabyte) : ""
      @keeper = Process.spawn("/bin/sh", "-c", format(KEEPER, high_water), "brain-pdf-text", RbConfig.ruby, "--disable=gems", "-EUTF-8", *self.class.load_path.flat_map { [ "-I", it ] }, script, CHARACTERS.to_s,
        in: leash, out:, err: pids, 4 => word, 6 => file, 7 => saw, unsetenv_others: true, close_others: true, pgroup: true)
    ensure
      [ leash, word, out, pids, saw ].compact.each { it.close unless it.closed? }
    end

    # What the reader wrote, once it proved its ceiling: the text, or :proved, that it ended in proving it.
    def follow(already: false)
      @reader = Integer(line_of(@pids), 10)
      line_of(@out) == "ready" or raise Interrupted.new(:no_limit, "it did not start")
      @word.puts [ memory + MARGIN, seconds, ("already" if already) ].compact.join(" ")

      # Brain's write end of this pipe is shut (in `start`), so a reader that left says so at once.
      first = line_of(@saw)
      raise Interrupted.new(:no_limit, "it could not start") unless first == (already ? "reading" : "prove")
      # The proof ends the first reader on macOS, under the system's high-water mark, and a second one reads; one that says it holds
      # all of the room, or leaves in any other way before reading, has no ceiling here.
      unless already
        second = line_of(@saw)
        if second.nil?
          finish
          # The keeper answers the reader's end as its own: 137 when the mark killed it, anything else when it left by itself.
          raise Interrupted.new(:no_limit, "it left in its proof") unless signal_status == 137

          return :proved
        end
        raise Interrupted.new(:no_limit, "it holds more than the room") if second == "none"
        raise Interrupted, :no_limit unless second == "reading"
      end

      # At work: the reader said `reading`, its ceiling held — the wall measures the work from here, its start spent
      # nothing of it (ADR-0026: a slow start is not the file's fault; #184).
      @deadline = clock + wall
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
    # A line of `io`, or nil once its writer is gone (an end of file before the line ends). Whatever else it wrote stays in
    # `@lines`, for its next line: Brain busy, two of them come in one piece.
    def line_of(io)
      line = (@lines[io] ||= +"")
      until line.end_with?("\n")
        io.wait_readable([ @deadline - clock, 0 ].max) or raise Interrupted, :slow
        read = io.read_nonblock(1.kilobyte, exception: false)
        return if read.nil?

        line << read unless read == :wait_readable
      end
      line.slice!(/\A.*\n/).chomp
    end

    def judge
      raise Interrupted, :slow if clock > @deadline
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
      [ @leash, @word, @out, @pids, @saw ].each { it.close unless it.closed? }
      @status = Process.wait2(@keeper).last
      @keeper = nil
    end

    def text_of(answer)
      head, text = answer.split("\n", 2)
      kind, detail = head.to_s.split(" ", 2)

      if kind == "text" && text && text.bytesize == detail.to_i
        text.force_encoding(Encoding::UTF_8)
      elsif kind.in?(%w[ too_long memory unreadable ])
        raise Unreadable.new(kind.to_sym, detail)
      else
        # What ended it is the keeper's to say, and only once it is reaped: the answer ended without one.
        finish
        if signal == "XCPU"
          raise Unreadable, :time
        elsif %w[ KILL ABRT SEGV ].include?(signal) || @status.exitstatus == 1
          # The system's ceiling ended it (it said it was reading, so its proof was done), or memory was refused deep in a library
          # or in the interpreter, where no Ruby error says so.
          raise Unreadable.new(:memory, "the system stopped it")
        else
          raise Interrupted.new(:stopped, signal)
        end
      end
    end

    # The keeper's own end, which answers the reader's: its signal as 128 and the number, or the code it left with.
    def signal_status = @status.exitstatus.to_i

    # What ended the reader, by its name (EXIT when it left by itself).
    def signal = (number = signal_status - 128) > 0 ? Signal.signame(number) : "EXIT"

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
