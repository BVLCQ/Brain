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
    sleep Integer(limit) + Integer(grace) + 1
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

  # A process that is stopped runs no thread at all, as one held in C with Ruby's lock.
  test "kills one that not even its own thread can start again" do
    said, status = serve(3, 1, "Process.kill(:STOP, Process.pid)")

    assert_equal Signal.list["KILL"], status.termsig
    assert_match(/answers nothing/, said)
    assert_no_match(/de novo/, said)
  end

  test "leaves alone one that finished, though what the extension left running holds its line" do
    said, status = serve(5, 1, "fork { sleep 20 }")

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
    def serve(limit, grace, code)
      log = @folder.join("log").tap { it.write("") }
      pid = Process.spawn({ "DO_DONO" => "do dono" }, RbConfig.ruby, @server.to_s, "server", limit.to_s, grace.to_s, code, chdir: @folder.to_s, in: File::NULL, out: [ log.to_s, "a" ], err: [ :child, :out ])
      status = Timeout.timeout(60) { Process.wait2(pid).last }
      pid = nil
      [ log.read, status ]
    ensure
      if pid
        Process.kill(:KILL, pid)
        Process.wait(pid)
      end
    end
end
