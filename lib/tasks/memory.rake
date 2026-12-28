namespace :memory do
  # The run is test/live/memory_eval.rb, in the test environment: Brain's side is the test database, rolled back.
  desc "Ask the recall eval's questions of the Hindsight bin/memory-dev started, and print the scores; memory:eval[record] also writes the cassette the suite replays"
  task :eval, [ :record ] => :environment do |_task, args|
    abort "memory:eval is for development only" unless Rails.env.development?

    runtime = Memory::Runtime.new
    port = runtime.state.port || abort("bin/memory-dev has not started a Hindsight yet: start it first.")
    unless Memory::Runtime::DEVELOPMENT.ports.cover?(port)
      abort "Port #{port} is not a development Hindsight's: the eval empties the server it asks, so it asks no other."
    end
    unless runtime.lm_studio.loaded?
      abort "LM Studio does not have #{Memory::Runtime::LmStudio::MODEL} loaded (lms ps), and asking would load it. Load it in LM Studio yourself, then run this again."
    end

    record = args[:record] == "record" ? "1" : nil
    exec({ "RAILS_ENV" => "test", "MEMORY_EVAL_PORT" => port.to_s, "MEMORY_EVAL_RECORD" => record }, Rails.root.join("bin/rails").to_s, "test", "test/live/memory_eval.rb")
  end
end
