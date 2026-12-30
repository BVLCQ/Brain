require "test_helper"
require "support/fake_tailscale"

# How the owner's Tailscale program is found and run (P8-17): the suite can never reach the real one, and whatever answers in its place
# is data with a time limit.
class Tailscale::ProgramTest < ActiveSupport::TestCase
  include FakeTailscale

  # The program of the computer the suite runs on is never found: with no place given, there is none, on each system.
  test "finds nothing in the test environment until a test says where, whatever this computer has" do
    { "test" => "true", "production" => "true" }.each do |env, nothing|
      assert_equal nothing, in_a_new_rails(env, "puts(Tailscale::Program.places.empty? && Rails.env.#{env}?)"), "as it loads in #{env}"
    end

    Tailscale::Program.places = {}
    Brain::Platform::KINDS.each do |kind|
      Brain::Platform.as(kind) { assert_equal :missing, assert_raises(Tailscale::Program::Failed) { Tailscale::Program.find }.why }
    end
    assert_equal problem(:missing), look.problem.title
    assert_empty calls
  end

  test "an installed Brain looks in fixed places alone, whole paths, and in Windows' under WSL2" do
    places = Tailscale::Program::PLACES
    assert_equal Brain::Platform::KINDS.sort, places.keys.sort
    assert places.values.flatten.all? { it.start_with?("/") }, "never by the PATH, where another program may have its name"
    assert_equal [ "/mnt/c/Program Files/Tailscale/tailscale.exe" ], places["wsl2"]
  end

  test "takes the first place that has it, a path with spaces too, and tells one that does not run from none" do
    spaced = @tailscale.join("Program Files").tap(&:mkpath).join("tailscale.exe")
    FileUtils.cp(program, spaced)
    FileUtils.cp(@tailscale.join("state.json"), spaced.dirname)
    use_places @tailscale.join("nada"), spaced, program
    assert_equal "Running", Tailscale::Program.find.json("status", "--json", "--peers=false")["BackendState"]
    assert_empty calls, "the second place answered"

    spaced.chmod(0o644)
    use_places spaced
    assert_equal :unusable, why { Tailscale::Program.find }
    use_places @tailscale
    assert_equal :missing, why { Tailscale::Program.find }, "a folder with its name is no program"
  end

  test "one that goes away, or is not a program, between the look and the run is a failure with words" do
    found = Tailscale::Program.find
    program.delete
    assert_equal :missing, why { found.call("status") }
    program.write("\x7FELF isto não é um programa")
    program.chmod(0o755)
    assert_equal :unusable, why { found.call("status") }
  end

  test "gives it a clean environment, nothing to read and no shell" do
    before, ENV["FORNO_SEGREDO"] = ENV["FORNO_SEGREDO"], "massa-madre-demo"
    look
    assert_equal [ [ "status", "--json", "--peers=false" ], [ "serve", "status", "--json" ] ], words
    calls.each do |call|
      assert_includes call["env"], "TAILSCALE_BE_CLI"
      assert_empty call["env"] - Tailscale::Program::KEPT - Tailscale::Program::ALWAYS.keys - %w[ __CF_USER_TEXT_ENCODING PWD SHLVL _ ]
    end
  ensure
    before ? ENV["FORNO_SEGREDO"] = before : ENV.delete("FORNO_SEGREDO")
  end

  test "ends one that hangs, with what it started, at the time limit" do
    behaves "hang"
    asked = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_equal :silent, why { Tailscale::Program.find.call("status", seconds: 1) }
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - asked, :<, 20, "it sleeps for sixty"
    assert_empty left_running

    late = Tailscale::Program.find(within: 0.1)
    before = calls.size
    sleep 0.2
    assert_equal :silent, why { late.call("status") }
    assert_equal before, calls.size, "the time of all it is asked is over, so nothing more is started"

    Tailscale::Program.patience = { look: 1, read: 60, write: 60 }
    asked = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_equal problem(:silent), look.problem.title
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - asked, :<, 20
    assert_equal({ look: 4.5, read: 10, write: 15 }, @patience)
    assert_operator @patience[:look], :<, @limit, "or the page says that nobody knows, and not what stops it"

    behaves "leave"
    assert_kind_of Hash, Tailscale::Program.find.json("status", "--json", "--peers=false"), "what it left running holds its output open"
    assert_empty left_running
  end

  test "an answer that is too long, no text, no JSON or another JSON is one Brain does not know" do
    [ [ "flood", { bytes: 1024 * 1024 + 1 } ], [ "flood", { bytes: 5 * 1024 * 1024 } ], [ "bytes", { hex: "fffe7b22" } ], [ "text", { text: "" } ], [ "text", { text: "[]" } ], [ "text", { text: "\"Running\"" } ],
      [ "text", { text: "error: not logged in" } ], [ "text", { text: "[" * 200 } ], [ "text", { text: "null" } ] ].each do |does, values|
      behaves does, **values
      assert_equal problem(:unread), look.problem.title, [ does, values ].inspect
    end
  end

  test "an answer past a megabyte is none, whatever it says" do
    behaves "flood", bytes: 1024 * 1024
    assert_equal 1024 * 1024, Tailscale::Program.find.call("status").bytesize
    behaves "flood", bytes: 1024 * 1024 + 1
    assert_equal :unread, why { Tailscale::Program.find.call("status") }
  end

  test "text that is not UTF-8 inside a good answer stops nothing" do
    behaves "bytes", when_asked: "status --json", hex: JSON.generate(status).sub("padaria demo", "padaria \xE7".b).unpack1("H*")
    assert_nil look.problem
    behaves "bytes", when_asked: "status --json", hex: JSON.generate(status).sub("\"DNSName\":\"padaria", "\"DNSName\":\"padari\xE7".b).unpack1("H*")
    assert_equal problem(:https), look.problem.title, "a name that is none is no name, and the rest is read"
  end

  test "nothing of what it says is in the error, or in what is reported" do
    behaves "text", text: "{ #{STRANGERS.join(" ")}"
    failed = assert_raises(Tailscale::Program::Failed) { Tailscale::Program.find.json("status") }
    assert_equal [ "tailscale: unread", nil ], [ failed.message, failed.cause ]
    behaves "fail", text: STRANGERS.join(" ")
    assert_equal "tailscale: unread", assert_raises(Tailscale::Program::Failed) { Tailscale::Program.find.call("status") }.message
  end

  private
    def why(&) = assert_raises(Tailscale::Program::Failed, &).why

    def left_running = `ps -axo command`.lines.grep(/#{Regexp.escape(@tailscale.to_s)}/)

    def in_a_new_rails(env, code)
      IO.popen([ { "RAILS_ENV" => env, "SECRET_KEY_BASE" => "0" * 64, "BRAIN_DATA_DIR" => @data_dir }, RbConfig.ruby, Rails.root.join("bin/rails").to_s, "runner", code, err: File::NULL, in: File::NULL, close_others: true ], &:read).lines.last.to_s.strip
    end
end
