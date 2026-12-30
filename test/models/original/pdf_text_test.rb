require "test_helper"

# The PDF's reader and the ceilings the kernel keeps on it (ADR-0026, #68). What the reader could do is played by programs
# written here, each in place of bin/brain-pdf-text; the files that broke Brain are made by BakeryPdf and read by the real
# one. Nothing here says how long anything takes: only what comes out, by the mechanism that ends a read, and that nothing
# is left alive.
class Original::PdfTextTest < ActiveSupport::TestCase
  READER = Original::PdfText
  # What a reader does first: it says it is ready, takes the word (the room, and whether it is the second reader, which proves
  # nothing more), and says on 5 what it holds. The seconds of processor are the kernel's; a plaything of a reader ignores them.
  PROTOCOL = <<~RUBY
    $stdout.sync = true
    puts "ready"
    room, seconds, word = $stdin.gets.to_s.split
    exit 43 unless room.to_i.positive?
    saying = IO.for_fd(5, "w")
  RUBY

  setup do
    @folder = Dir.mktmpdir("brain-pdf")
    @limits = %i[ seconds memory wait wall script ].index_with { READER.public_send(it) }
  end

  teardown do
    @limits.each { |name, value| READER.public_send("#{name}=", value) }
    FileUtils.rm_rf(@folder)
  end

  test "reads an ordinary compressed PDF, accents and pages, in a process that is gone afterwards" do
    assert_match(/Orçamento da reforma.*\n\n.*Página 2/m, read(BakeryPdf.bytes(BakeryPdf::BUDGET)))
    assert_gone
    assert_equal "a fornada", read(BakeryPdf.page(Zlib::Deflate.deflate("BT /F1 12 Tf 72 700 Td (a fornada) Tj ET"), filters: "/FlateDecode"))
    assert_equal "", read(BakeryPdf.bytes(BakeryPdf::SCAN))
  end

  test "says that a damaged file is unreadable, and by whose word" do
    error = assert_raises(READER::Unreadable) { read("%PDF-1.4\nnada") }
    assert_equal [ :unreadable, "unreadable: PDF::Reader::MalformedPDFError" ], [ error.why, error.message ]
  end

  test "ends, on the memory it takes, each of the files that took a gigabyte, with Brain blind to it" do
    { far_apart: BakeryPdf.far_apart, predicted: BakeryPdf.predicted }.each do |name, bytes|
      assert_operator bytes.bytesize, :<, 1.megabyte, name
      error = assert_raises(READER::Unreadable, name.to_s) { read(bytes) }

      assert_equal :memory, error.why, name.to_s
      assert error.message.start_with?("memory"), name.to_s
      assert_gone
    end
  end

  test "ends, by the system's mark, one that takes past it while Brain is busy" do
    skip "the mark is the Mac's (`taskpolicy`); Linux keeps the ceiling with the reader's own rlimits" unless File.executable?("/usr/sbin/taskpolicy")

    READER.wall = 3
    appetite = (READER.memory + READER::MARGIN + READER::BARE) * 4
    # One allocation, whose filling crosses the mark at once: the mark counts what is touched, small pieces and large
    # alike, so the kill is a property of the memory taken, not of the seconds the machine spends building it (#184).
    play "\"x\" * #{appetite}; sleep"
    while_brain_busy do
      error = assert_raises(READER::Unreadable) { read }

      assert_equal [ :memory, "memory: the system stopped it" ], [ error.why, error.message ], "the kernel ended it, not Brain"
      assert_gone
      # The mark's own word, by the keeper's answer for its reader — 137, its `wait` for one the system killed with 9,
      # the model's own reading in `signal`: a plain refusal in the interpreter would have the reader leave by its own
      # exit, and the keeper would answer 1 instead.
      assert_equal 137, @status.exitstatus, "the mark ended it, not a plain refusal in the interpreter"
    end
  end

  test "reads an honest one that was slow to start: the wall measures the work from when the reader is at work" do
    # The clock is the test's, forty seconds on once the reader starts and forty more once it is at work: each is within the
    # wall by a third of it, however busy the machine, and the two together are past it.
    READER.wall = 60
    starting, working = %w[ comecando trabalhando ].map { File.join(@folder, it) }
    play "File.write(#{working.dump}, ''); sleep 0.5; print \"text 2\\nok\"", first: "File.write(#{starting.dump}, ''); sleep 0.2; "
    clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) + 40 * [ starting, working ].count { |mark| File.exist?(mark) } }

    while_brain_busy { assert_equal "ok", read(clock:), "a slow start is not the file's fault (ADR-0026, #184)" }
  end

  test "ends by the processor's signal past its seconds, and says pdf_time for it" do
    play "Process.kill(:XCPU, $$); sleep"
    error = assert_raises(READER::Unreadable) { read }

    assert_equal :time, error.why
    assert_gone
  end

  test "on Linux the kernel ends the reader at its seconds of processor" do
    skip "on a Mac the proof holds the room, and the reader refuses before any of the file; the reader's own ceiling is Linux's" unless File.readable?("/proc/self/status")

    # The ceiling itself, on the reader alone, with no fake in the way: one number holds the whole interpreter, and no clock
    # inside it is trusted, so `seconds` is the kernel's to end (RLIMIT_CPU), whatever the machine is doing.
    status = read_directly(BakeryPdf.ops, room: READER.memory + READER::MARGIN, seconds: 3) do |said, answer|
      assert_equal [ "ready" ], answer.read.lines.map(&:chomp), "it never answered"
    end

    assert_equal Signal.list.fetch("XCPU"), status.termsig
  end

  test "ends, unreadable, a file whose shape is one number too long to convert" do
    error = assert_raises(READER::Unreadable) { read(BakeryPdf.long_number) }

    # The shape guard says so on Linux, where the ceiling is the reader's own; the mark says so first on macOS. Either way it
    # is never a success, and the answer keeps under the file's SHA.
    assert error.why.in?([ :unreadable, :memory ]), error.message
    assert_gone
  end

  # CVE-2026-159134 (#436). The library stops at 50,000 forms drawn; were that to go, the processor's seconds and Brain's wall
  # still end it. Each is met here alone, and after each the next file is read as usual.
  test "ends a small file whose forms draw one another without end, by the library's own count, and reads the next" do
    assert_operator BakeryPdf.nested.bytesize, :<, 10.kilobytes
    error = assert_raises(READER::Unreadable) { read(BakeryPdf.nested) }

    assert_equal [ :unreadable, "unreadable: PDF::Reader::MalformedPDFError" ], [ error.why, error.message ]
    assert_reads_the_next
  end

  test "ends the same file by the processor's seconds when the library counts nothing, and reads the next" do
    # The wall is far off: a busy machine takes long to give a second of its processor.
    READER.seconds, READER.wall = 1, 120
    count_no_forms
    error = assert_raises(READER::Unreadable) { read(BakeryPdf.nested) }

    assert_equal :time, error.why
    assert_reads_the_next
  end

  test "ends the same file by Brain's wall when nothing else does, and reads the next" do
    # The clock is the test's, past the wall once the reader is among the forms: a slow start is not taken for it.
    READER.wall = 60
    among = File.join(@folder, "entre-os-formularios")
    count_no_forms(mark: among)
    clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) + (File.exist?(among) ? 61 : 0) }
    error = assert_raises(READER::Interrupted) { read(BakeryPdf.nested, clock:) }

    assert_equal [ :slow, true ], [ error.why, File.exist?(among) ]
    assert_reads_the_next
  end

  test "reads nothing when no ceiling can be held: one that keeps the room, one that leaves in its proof, one that never starts" do
    play "exit 43", saying: "prove\nnone\n"
    assert_equal [ :no_limit, "no_limit: it holds more than the room" ], the_why, "it holds all it asked for, so nothing here ends it"

    # It left while its proof ran, gone before the keeper could answer for it: whichever way that race ends, it is no_limit.
    play "exit! 1", saying: "prove\n"
    assert_equal :no_limit, the_why.first
    play "", first: "exit; "
    assert_equal [ :no_limit, "no_limit: it did not start" ], the_why
  end

  test "on Linux it reads nothing when no ceiling could be set" do
    skip "the reader sets its ceilings itself on Linux alone (/proc); on this Mac the mark is the keeper's" unless File.readable?("/proc/self/status")

    status = read_directly(BakeryPdf.bytes(BakeryPdf::BUDGET), room: READER.memory + READER::MARGIN, ceiling: true) do |said, answer|
      assert_nil said.gets, "it never said it was reading, and the file stayed untouched"
      assert_equal [ "ready" ], answer.read.lines.map(&:chomp), "and it said nothing past being ready"
    end

    assert_equal 43, status.exitstatus
  end

  test "on Linux the kernel refuses at once the memory past the room, and the reader says memory" do
    skip "on this Mac nothing would refuse it here: the mark is the keeper's, and bare the file takes the gigabyte of #68" unless File.readable?("/proc/self/status")

    status = read_directly(BakeryPdf.far_apart, room: READER.memory + READER::MARGIN) do |said, answer|
      assert_equal [ "prove", "reading" ], [ said.gets&.chomp, said.gets&.chomp ], "its ceilings are its own, read back, and it went on to read"
      assert_equal [ "ready", "memory" ], answer.read.lines.map(&:chomp)
    end

    assert_equal 0, status.exitstatus
  end

  test "reads an honest one while Brain is busy: the wall's time ends a read, the work's does not" do
    READER.seconds = 0.1
    play "sleep 0.5; print \"text 2\\nok\""
    while_brain_busy { assert_equal "ok", read, "the seconds of processor are the kernel's, and Brain busy is not the file's doing" }
  end

  test "tells of another PDF at work at once, and starts nothing of its own while it waits" do
    READER.wait = 0.05
    started = File.join(@folder, "comecou")
    play "File.write(#{started.dump}, $$.to_s); sleep"
    was = READER::TURN.length
    READER::TURN.push(true)

    assert_equal :busy, assert_raises(READER::Interrupted) { read }.why
    READER::TURN.pop
    assert_equal was, READER::TURN.length, "no reader of its own went in"
    assert_not File.exist?(started), "no reader started for what it refused"
  end

  test "never cuts a text in silence: one too long is not read" do
    play "print 'text 9999999\\n'; loop { print 'x' * 100_000 }"
    error = assert_raises(READER::Unreadable) { read }
    assert_equal [ :too_long, "too_long: killed" ], [ error.why, error.message ]
    assert_gone

    READER.script = @limits[:script]
    assert_equal "too_long", assert_raises(READER::Unreadable) { read(BakeryPdf.far_apart(6_000_000)) }.message, "by the reader's own count"
  end

  test "believes no answer that is not whole" do
    [ 'print "text 10\nmetade"', "print 'qualquer coisa'", "print ''" ].each do |answer|
      assert_equal :stopped, the_why(answer).first, "nothing of it is answered as the text"
    end

    play "Process.kill(:ABRT, $$); sleep"
    assert_equal :memory, assert_raises(READER::Unreadable) { read }.why, "a reader broken in the middle is one the system stopped"
  end

  test "does not blame the file for a reader that somebody stopped, or for one that is not there" do
    play "Process.kill(:TERM, $$); sleep"
    assert_equal [ :stopped, "stopped: TERM" ], the_why

    assert_equal [ :missing, "missing" ], the_why_of(READER.new(File.join(@folder, "nada.pdf")))
  end

  test "gives it nothing of Brain's: no environment, no path, no other descriptor" do
    ENV["FORNADA_DEMO"] = "da padaria"
    port = TCPServer.new("127.0.0.1", 0).tap { it.close_on_exec = false }
    play <<~RUBY
      held = begin; IO.for_fd(#{port.fileno}, autoclose: false); true; rescue SystemCallError; false; end
      said = [ ENV.keys.sort, ARGV, held ].inspect
      print "text \#{said.bytesize}\\n\#{said}"
    RUBY
    said = read

    assert_no_match(/FORNADA_DEMO|PATH|HOME|SECRET|RAILS|BUNDLE|GEM/, said)
    assert_no_match(/#{Regexp.escape(@folder)}/, said)
    assert said.end_with?(", false]"), said
  ensure
    ENV.delete("FORNADA_DEMO")
    port&.close
  end

  test "leaves no reader when who asked is stopped in the middle" do
    was = READER::TURN.length
    asking = at_work { Thread.new { read } }
    asking.kill.join
    assert_gone
    assert_equal was, READER::TURN.length, "it kept nothing of its own in the turn"
  end

  # Killed, Brain runs no line of its own: the system closes its end of the keeper's pipe.
  test "leaves no reader when Brain itself is killed" do
    brain = <<~RUBY
      held, leash = IO.pipe
      said, pids = IO.pipe
      Process.spawn("/bin/sh", "-c", ARGV[0], "keeper", "/bin/sleep", "600", in: held, out: File::NULL, err: pids, 3 => File::NULL, 4 => File::NULL, 6 => File::NULL, 7 => File::NULL, close_others: true, pgroup: true)
      $stdout.puts said.gets
      $stdout.flush
      sleep
    RUBY
    out, theirs = IO.pipe
    pid = Process.spawn(RbConfig.ruby, "--disable=gems", "-e", brain, format(READER::KEEPER, ""), out: theirs, close_others: true)
    @reader = Integer(out.gets, 10)
    assert alive?(@reader)

    Process.kill(:KILL, pid)
    Process.wait(pid)
    assert_gone
  ensure
    out&.close
    theirs&.close
    # Whatever happened above, nothing of this test stays behind: the stand-in least of all.
    if defined?(pid) && pid
      (Process.kill(:KILL, pid) rescue nil)
      (Process.wait(pid) rescue nil)
    end
  end

  private
    def read(bytes = "%PDF-1.4", clock: nil)
      path = File.join(@folder, "arquivo.pdf").tap { File.binwrite(it, bytes) }
      asked = READER.new(path)
      asked.define_singleton_method(:clock, &clock) if clock
      asked.read
    ensure
      @reader = asked&.instance_variable_get(:@reader)
      # How the reader ended, by the keeper's own end — its `wait` answers for its reader: the mark's test says it was
      # the system that ended it (137), not the reader by its own exit (1).
      @status = asked&.instance_variable_get(:@status)
    end

    # The reader on its own, as the keeper hands it the file (3), the word (4) and its word (5), with no mark around it:
    # `ceiling` starts it through a wrapper that lowers its own hard ceiling of address to its boot and a little, so the
    # kernel refuses the reader's own setrlimit, whatever the machine boots at.
    def read_directly(bytes, room:, seconds: 30, ceiling: false, script: @limits[:script])
      path = File.join(@folder, "arquivo.pdf").tap { File.binwrite(it, bytes) }
      said, theirs_said = IO.pipe
      theirs_word, mine_word = IO.pipe
      answer, theirs_answer = IO.pipe
      File.open(path, "rb") do |file|
        lowered = <<~RUBY if ceiling
          boot = File.read("/proc/self/status")[/VmSize:\\s+(\\d+)/, 1].to_i * 1024
          Process.setrlimit(:AS, boot + 192 * 1024 * 1024, boot + 192 * 1024 * 1024)
          exec(*ARGV)
        RUBY
        reader = [ RbConfig.ruby, "--disable=gems", "-EUTF-8", *READER.load_path.flat_map { [ "-I", it ] }, script, READER::CHARACTERS.to_s ]
        command = lowered ? [ RbConfig.ruby, "--disable=gems", "-e", lowered, "--", *reader ] : reader
        pid = Process.spawn(*command, in: theirs_word, out: theirs_answer, err: File::NULL, 3 => file, 5 => theirs_said,
          unsetenv_others: true, close_others: true)
        begin
          # The parent's copies of what the reader writes go, or no end of file ever comes to say it left.
          theirs_said.close
          theirs_answer.close
          mine_word.puts "#{room} #{seconds}"
          yield said, answer
          Process.wait2(pid).last
        end
      end
    ensure
      [ said, mine_word, answer, theirs_said, theirs_word, theirs_answer ].each { |io| io.close unless io.closed? }
    end

    # A program in the reader's place: the protocol first, then its own words. `saying` is what it holds of the ceiling,
    # said and closed, as the real one does.
    def play(program, first: "", saying: "prove\nreading\n")
      READER.script = File.join(@folder, "leitor.rb").tap do |file|
        File.write(file, first + PROTOCOL + "saying.write(#{saying.dump})\nsaying.close\n" + program)
      end
    end

    # The real reader, with the library's count of the forms a page draws taken away. It leaves `mark` at the thousandth.
    def count_no_forms(mark: File::NULL)
      READER.script = File.join(@folder, "leitor-sem-conta.rb").tap do |file|
        File.write(file, <<~RUBY)
          require "pdf/reader"
          PDF::Reader::PageState.send(:remove_const, :MAX_FORM_XOBJECTS_DRAWN)
          PDF::Reader::PageState::MAX_FORM_XOBJECTS_DRAWN = Float::INFINITY
          PDF::Reader::PageState.prepend(Module.new do
            def invoke_xobject(...)
              File.write(#{mark.dump}, "") if @forms_drawn == 1_000
              super
            end
          end)
          load #{@limits[:script].dump}
        RUBY
      end
    end

    # With what a test set put back: the turn is free, and nothing of the last reader is in the way.
    def assert_reads_the_next
      assert_gone
      @limits.each { |name, value| READER.public_send("#{name}=", value) }
      assert_equal "a fornada", read(BakeryPdf.page("BT /F1 12 Tf 72 700 Td (a fornada) Tj ET"))
      assert_gone
    end

    def the_why(answer = nil)
      play(answer) if answer
      error = assert_raises(READER::Interrupted) { read }

      [ error.why, error.message ]
    end

    def the_why_of(asked)
      error = assert_raises(READER::Interrupted) { asked.read }

      [ error.why, error.message ]
    ensure
      @reader = asked.instance_variable_get(:@reader) if asked.instance_variable_defined?(:@reader)
    end

    # Threads that hold Brain's interpreter, as other requests do: none of it reaches the reader, a process of its own.
    def while_brain_busy
      threads = 2.times.map { Thread.new { (1..).each { |n| n } } }
      yield
    ensure
      threads.each(&:kill).each(&:join)
    end

    # The block's work, once the reader in it was given the word.
    def at_work
      started = File.join(@folder, "comecou")
      play "File.write(#{started.dump}, $$.to_s); sleep"
      yield.tap { wait_until { File.size?(started) }; @reader = Integer(File.read(started), 10) }
    end

    def assert_gone
      wait_until { !alive?(@reader) }
    end

    def alive?(pid)
      Process.kill(0, pid)
      true
    rescue Errno::ESRCH
      false
    end

    # As long as it takes on a slow machine: only a wait that would never end fails.
    def wait_until
      600.times { return if yield; sleep 0.05 }
      flunk "it never came"
    end
end
