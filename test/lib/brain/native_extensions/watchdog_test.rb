require "test_helper"

# The bound of a start that loads native code (issue 288), with a small program in the place of the server: it begins, hangs in one way or
# another, and is seen from outside, as a service manager sees it. The start of a real server that hangs is start_test's.
class Brain::NativeExtensions::WatchdogTest < ActiveSupport::TestCase
  Watchdog = Brain::NativeExtensions::Watchdog

  # `limit` and `grace` in seconds, then what the code of an extension does. The second time round it says what it found, and ends.
  SERVER = <<~RUBY
    require #{Rails.root.join("lib/brain/native_extensions/watchdog").to_s.inspect}
    if ENV["#{Watchdog::HUNG}"]
      puts "de novo \#{Process.pid} \#{ARGV.first(3).join(" ")} \#{ENV["DO_DONO"]} \#{Dir.pwd} \#{ENV.key?("DA_EXTENSAO")}"
      exit
    end
    ARGV.shift # as `rails server` takes its own name out
    limit, grace, code = ARGV
    puts "começou \#{Process.pid}"
    $stdout.flush
    dog = Brain::NativeExtensions::Watchdog.new(limit: Integer(limit), grace: Integer(grace)).start
    eval(code)
    dog.stop
    puts "pronto"
    $stdout.flush
    sleep Integer(ENV.fetch("DEPOIS"))
    puts "de pé"
  RUBY

  setup do
    @folder = Pathname(File.realpath(Dir.mktmpdir("brain-watchdog")))
    @server = @folder.join("server.rb").tap { it.write(SERVER) }
  end

  teardown { FileUtils.rm_rf(@folder) }

  test "starts a hung one again in its own place, with what it began with and nothing the extension changed" do
    change = "ENV['DO_DONO'] = 'mudado'; ENV['DA_EXTENSAO'] = '1'; Dir.chdir('/'); ARGV.clear; "
    { "a wait" => "sleep", "a tight loop" => "loop { }", "a loop that rescues all" => "begin; loop { }; rescue Exception; retry; end" }.each do |why, code|
      said, status = serve(1, 20, change + code)

      assert_predicate status, :success?, why
      pid = said[/começou (\d+)/, 1]
      assert_includes said, "de novo #{pid} server 1 20 do dono #{@folder} false", why
    end
  end

  # Each tick is late beside threads that never rest, so 32, 26 and 12 of them take some 4 s more: longer than the grace, as 90 are with the one
  # that ships. The process beside hears each all the same.
  test "starts again one that loops, however late its thread gets, before the process beside takes it for silent" do
    busy = { 1 => 32, 2 => 26, 4 => 12 }.map { |threads, limit| Thread.new { [ threads, *serve(limit, 3, "#{threads - 1}.times { Thread.new { loop { } } }; loop { }") ] } }

    busy.map(&:value).each do |threads, said, status|
      assert_predicate status, :success?, "#{threads} threads: #{said}"
      assert_match(/de novo/, said, "#{threads} threads")
    end
  end

  test "counts the time that passed and not its ticks, and of a laptop that slept only one long tick" do
    { "late ticks" => [ 1.5, 60 ], "a night between two of them" => [ 1.0, 86 ] }.each do |what, (tick, ticks)|
      times = 0
      dog = Class.new(Watchdog) do
        define_method(:sleep) { |_| times += 1 }
        define_method(:clock) { times * tick + (what.start_with?("a night") && times >= 10 ? 8.hours.to_i : 0) }
        define_method(:again) { }
      end.new(limit: 90)

      dog.send(:wait)
      assert_equal ticks, times, what
    end
  end

  # What a Mac that sleeps does to both: neither runs, and the clock goes on. They are held for longer than the grace, and the clock that counts
  # the limit wakes a night later. The one beside wakes first and hears nothing yet. A short sleep against a short limit asked a busy hosted Mac to be quick, and it was taken for a hang (#477).
  test "takes a start that slept for no hang, on either side" do
    code = <<~RUBY
      night = File.join(Dir.pwd, "night")
      dog.define_singleton_method(:clock) { super() + (File.exist?(night) ? #{8.hours.to_i} : 0) }
      server, beside = Process.pid, dog.instance_variable_get(:@beside).pid
      fork do
        [ server, beside ].each { Process.kill(:STOP, it); sleep 1 }
        sleep 10
        File.write(night, "")
        [ beside, server ].each { Process.kill(:CONT, it); sleep 2 }
      end
      sleep 0.1 until File.exist?(night)
      sleep 3
    RUBY
    said, status = serve(60, 8, code, after: 9)

    assert_predicate status, :success?, said
    assert_match(/pronto\nde pé/, said)
    assert_no_match(/de novo/, said)
  end

  test "ends the server it was told of and nobody else" do
    other = Process.spawn("sleep", "60")
    line, ours = IO.pipe
    beside = Process.spawn(RbConfig.ruby, "--disable=gems", Watchdog::DEADLINE, other.to_s, "1", in: line, err: File::NULL)
    Timeout.timeout(60) { Process.wait(beside) }

    assert_nil Process.wait(other, Process::WNOHANG)
  ensure
    [ line, ours ].compact.each(&:close)
    Process.kill(:KILL, other) && Process.wait(other) if other
  end

  # `brain open` gives up at 120 s, and the longest real start that was measured took 68.
  test "ends a hang before the icon gives up, and long after the slowest start that was seen" do
    assert_operator Watchdog::LIMIT + Watchdog::GRACE + Watchdog::LONGEST_TICK, :<, Rails.root.join("bin/brain").read[/up_timeout: seconds\("BRAIN_OPEN_UP_TIMEOUT", (\d+)\)/, 1].to_i
    assert_operator Watchdog::LIMIT, :>, 68
  end

  # A process that is stopped runs no thread at all, as one held in C with Ruby's lock.
  test "kills one that not even its own thread can start again" do
    said, status = serve(9, 3, "Process.kill(:STOP, Process.pid)")

    assert_equal Signal.list["KILL"], status.termsig
    assert_match(/answers nothing/, said)
    assert_no_match(/de novo/, said)
  end

  test "leaves alone one that finished, though what the extension left running holds its line" do
    said, status = serve(5, 2, "fork { sleep 20 }", after: 9)

    assert_predicate status, :success?
    assert_match(/pronto\nde pé/, said)
  end

  test "takes another limit only when it is a number of seconds" do
    before = ENV[Watchdog::LIMIT_VARIABLE]
    { nil => Watchdog::LIMIT, "" => Watchdog::LIMIT, "0" => Watchdog::LIMIT, "-3" => Watchdog::LIMIT, "2m" => Watchdog::LIMIT, "45\n" => Watchdog::LIMIT, "99999" => Watchdog::LIMIT, "45" => 45 }.each do |said, limit|
      ENV[Watchdog::LIMIT_VARIABLE] = said
      assert_equal limit, Watchdog.limit, said.inspect
    end
  ensure
    ENV[Watchdog::LIMIT_VARIABLE] = before
  end

  private
    # Its answer, and how it ended; one that never ends is killed, and the test says so.
    def serve(limit, grace, code, after: 0)
      log = @folder.join("log-#{SecureRandom.hex(4)}").tap { it.write("") }
      pid = Process.spawn({ "DO_DONO" => "do dono", "DEPOIS" => after.to_s }, RbConfig.ruby, @server.to_s, "server", limit.to_s, grace.to_s, code, chdir: @folder.to_s, in: File::NULL, out: [ log.to_s, "a" ], err: [ :child, :out ])
      status = Timeout.timeout(90) { Process.wait2(pid).last }
      pid = nil
      [ log.read, status ]
    ensure
      if pid
        Process.kill(:KILL, pid)
        Process.wait(pid)
      end
    end
end
