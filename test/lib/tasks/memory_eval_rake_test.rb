require "test_helper"
require "rake"

# `bin/rails memory:eval` (P5-10i) asks only a development server that is up, and refuses to start while the model is not loaded.
class MemoryEvalRakeTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("memory:eval")
    Memory::Runtime.machine = @machine = FakeRuntimeMachine.new.installed!
    @started = started = []
    main.define_singleton_method(:exec) { |*argv| started << argv }
  end

  teardown { main.singleton_class.remove_method(:exec) }

  test "runs the live eval in the test environment, at the port bin/memory-dev was given" do
    ready

    assert_equal "", refusal { evaluate }
    env, *argv = @started.sole
    assert_equal({ "RAILS_ENV" => "test", "MEMORY_EVAL_PORT" => "18893", "MEMORY_EVAL_RECORD" => nil }, env)
    assert_equal [ "test", "test/live/memory_eval.rb" ], argv.drop(1)
    assert Rails.root.join(argv.last).file?
  end

  test "records only when asked to" do
    ready

    evaluate "record"
    assert_equal "1", @started.sole.first["MEMORY_EVAL_RECORD"]
  end

  test "refuses outside development" do
    ready

    assert_match "for development only", refusal { evaluate(env: "test") }
    assert_empty @started
  end

  test "refuses when bin/memory-dev started nothing" do
    loaded

    assert_match "bin/memory-dev has not started", refusal { evaluate }
    assert_empty @started
  end

  test "refuses a port that is not a development Hindsight's, the installed Brain's first" do
    [ 8890, 8787, 8790, 8105, 18_889, 18_990 ].each do |port|
      ready(port:)

      assert_match "Port #{port} is not a development Hindsight's", refusal { evaluate }
    end
    assert_empty @started
  end

  test "refuses while the model is not loaded, and asks LM Studio for nothing that would load it" do
    ready
    @machine.answer(/lms ps/, "No models are currently loaded.\n")

    assert_match "does not have text-embedding-bge-m3 loaded", refusal { evaluate }
    assert_empty @started
    assert_equal [ "ps" ], @machine.calls.map { it.argv.second }
    assert_not_requested :any, /127\.0\.0\.1:1234/
  end

  private
    def main = TOPLEVEL_BINDING.receiver
    def loaded = @machine.answer(/lms ps/, "IDENTIFIER  STATUS\n#{Memory::Runtime::LmStudio::MODEL}  IDLE\n")

    def ready(port: 18_893)
      loaded
      Memory::Runtime::State.new(@machine.data_dir).update(port:)
    end

    def evaluate(*args, env: "development")
      before, Rails.env = Rails.env, env
      Rake::Task["memory:eval"].tap(&:reenable).invoke(*args)
    ensure
      Rails.env = before
    end

    def refusal
      _, said = capture_io { yield }
      said
    rescue SystemExit => exit
      assert_equal 1, exit.status
      exit.message
    end
end
