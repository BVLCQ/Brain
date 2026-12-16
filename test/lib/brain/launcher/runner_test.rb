require "test_helper"

# The launcher's tools run as argument lists with a deadline (spec/08 §3): `brain open` and the installer's last step
# return on time even when a tool leaves a program running, as xdg-open leaves the browser it started.
class Brain::Launcher::RunnerTest < ActiveSupport::TestCase
  setup { @runner = Brain::Launcher::Runner.new }

  test "returns what the tool wrote, its stdin given, and its status" do
    result = @runner.run("sh", "-c", "tr a-z A-Z; exit 3", stdin: "forno & farinha\n")

    assert_not result.ok?
    assert_equal 3, result.code
    assert_equal "FORNO & FARINHA\n", result.out
  end

  test "returns by the deadline when a program the tool left running holds its output open" do
    result, elapsed = timed { @runner.run("sh", "-c", "sleep 30 2>/dev/null & echo aberto; exit 0", timeout: 2) }

    assert result.ok?, "the tool itself exited cleanly: #{result.inspect} after #{elapsed.round(2)} s"
    assert_operator elapsed, :<, 4
  end

  test "gives a tool whose output nobody reads no pipe, so it returns as soon as the tool does" do
    result, elapsed = timed { @runner.run("sh", "-c", "sleep 30 2>/dev/null & exit 0", timeout: 5, output: false) }

    assert result.ok?
    assert_equal "", result.out
    assert_operator elapsed, :<, 2
  end

  # The reviewer's case from the caller's side: whoever reads `brain open`'s output and errors through pipes (the
  # installer's terminal, an agent's shell) waits for every process holding them, the browser an opener started included.
  test "leaves the program an opener started none of the launcher's output or errors to hold" do
    script = <<~RUBY
      require #{File.expand_path("../../../../lib/brain/launcher/runner", __dir__).dump}
      exit Brain::Launcher::Runner.new.run("sh", "-c", "sleep 30 & exit 0", timeout: 5, output: false).ok? ? 0 : 1
    RUBY

    (_out, err, status), elapsed = timed { Open3.capture3(RbConfig.ruby, "-e", script) }

    assert status.success?, err
    assert_operator elapsed, :<, 4
  end

  test "fails a tool that hangs past the deadline, and one that is missing" do
    hung, elapsed = timed { @runner.run("sleep", "30", timeout: 1) }

    assert_not hung.ok?
    assert_nil hung.code
    assert_operator elapsed, :<, 3
    assert_not @runner.run("brain-no-such-tool").ok?
  end

  test "judges a tool that exits without reading its stdin by its status" do
    assert @runner.run("true", stdin: "x" * 200_000, timeout: 5).ok?
  end

  private
    def timed
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      [ yield, Process.clock_gettime(Process::CLOCK_MONOTONIC) - started ]
    end
end
