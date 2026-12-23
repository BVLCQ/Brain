require "test_helper"

# The PDF's reader and the limits kept on it from outside (ADR-0026, #68). What the reader could do is played by programs
# written here, each in place of bin/brain-pdf-text; the files that broke Brain are made by BakeryPdf and read by the real one.
# Nothing here says how long anything takes: only what comes out, and that nothing is left alive.
class Original::PdfTextTest < ActiveSupport::TestCase
  READER = Original::PdfText
  # What a reader does first: it says it is ready, and waits for the word.
  READY = "$stdout.sync = true; puts 'ready'; $stdin.gets\n"

  setup do
    @folder = Dir.mktmpdir("brain-pdf")
    @limits = %i[ seconds memory wait script ].index_with { READER.public_send(it) }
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

  test "kills the reader on the memory it takes, for each of the files that took a gigabyte" do
    { far_apart: BakeryPdf.far_apart, predicted: BakeryPdf.predicted, bomb: BakeryPdf.bomb }.each do |name, bytes|
      assert_operator bytes.bytesize, :<, 1.megabyte, name
      assert_killed_for(:memory, name) { read(bytes) }
    end
  end

  test "kills it on the memory it asks for, before it is touched" do
    READER.seconds = 5
    play "asked_for = IO::Buffer.new(1_073_741_824, IO::Buffer::MAPPED); sleep"
    assert_killed_for(:memory) { read }
  end

  test "kills it on its time, though one number holds the whole interpreter" do
    READER.seconds = 0.5
    assert_killed_for(:time) { read(BakeryPdf.long_number) }
  end

  test "does not count the time it takes to start as the file's" do
    READER.seconds = 0.3
    play "print 'text 2\nok'", first: "sleep 1; "
    assert_equal "ok", read
  end

  test "never cuts a text in silence: one too long is not read" do
    play "print 'text 9999999\n'; loop { print 'x' * 100_000 }"
    assert_killed_for(:too_long) { read }
    READER.script = @limits[:script]
    assert_equal "too_long", assert_raises(READER::Unreadable) { read(BakeryPdf.far_apart(6_000_000)) }.message, "by the reader's own count"
  end

  test "believes no answer that is not whole" do
    [ "print 'text 10\nmetade'", "print 'qualquer coisa'", "print ''", "Process.kill(:ABRT, $$); sleep" ].each do |answer|
      play answer
      assert_equal :unreadable, assert_raises(READER::Unreadable, answer) { read }.why
    end
  end

  test "does not blame the file for a reader that was stopped, did not start, cannot be measured or finds another at work" do
    interrupted = -> { assert_raises(READER::Interrupted) { read }.message }

    play "Process.kill(:KILL, $$); sleep"
    assert_equal "the reader was stopped", interrupted.call
    play "", first: "exit; "
    assert_equal "the reader did not start", interrupted.call
    play "sleep"
    blind = Class.new(READER) { def measure = @looked ? nil : (@looked = [ 1, 1 ]) }
    asked = blind.new(File.join(@folder, "arquivo.pdf"))
    assert_equal "the reader could not be measured", assert_raises(READER::Interrupted) { asked.read }.message
    @reader = asked.instance_variable_get(:@reader)
    assert_gone
    assert_equal "Errno::ENOENT", assert_raises(READER::Interrupted) { READER.new(File.join(@folder, "nada.pdf")).read }.message

    READER.wait = 0.01
    READER::TURN.push(true)
    assert_equal "another PDF is being read", interrupted.call
  ensure
    READER::TURN.clear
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
    asking = at_work { Thread.new { read } }
    asking.kill.join
    assert_gone
    assert_empty READER::TURN
  end

  # Killed, Brain runs no line of its own: the system closes its end of the keeper's pipe.
  test "leaves no reader when Brain itself is killed" do
    brain = <<~RUBY
      held, leash = IO.pipe
      said, pids = IO.pipe
      Process.spawn("/bin/sh", "-c", ARGV[0], "keeper", "/bin/sleep", "600", in: held, out: File::NULL, err: pids, 3 => File::NULL, 4 => File::NULL, close_others: true, pgroup: true)
      $stdout.puts said.gets
      $stdout.flush
      sleep
    RUBY
    out, theirs = IO.pipe
    pid = Process.spawn(RbConfig.ruby, "--disable=gems", "-e", brain, READER::KEEPER, out: theirs, close_others: true)
    @reader = Integer(out.gets, 10)
    assert alive?(@reader)

    Process.kill(:KILL, pid)
    Process.wait(pid)
    assert_gone
  end

  private
    def read(bytes = "%PDF-1.4")
      path = File.join(@folder, "arquivo.pdf").tap { File.binwrite(it, bytes) }
      asked = READER.new(path)
      asked.read
    ensure
      @reader = asked&.instance_variable_get(:@reader)
    end

    # A program in the reader's place.
    def play(program, first: "")
      READER.script = File.join(@folder, "leitor.rb").tap { File.write(it, first + READY + program) }
    end

    # The block's work, once the reader in it was given the word.
    def at_work
      started = File.join(@folder, "comecou")
      play "File.write(#{started.dump}, $$.to_s); sleep"
      yield.tap { wait_until { File.size?(started) }; @reader = Integer(File.read(started), 10) }
    end

    def assert_killed_for(why, name = nil, &)
      error = assert_raises(READER::Unreadable, name.to_s, &)
      assert_equal [ why, "#{why}: killed" ], [ error.why, error.message ], name.to_s
      assert_gone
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
