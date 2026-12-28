require "test_helper"
require_relative "../support/memory_eval_helper"
require_relative "../support/memory_eval_server"

# The recall eval, live (P5-10i): `bin/rails memory:eval` runs this file against the Hindsight bin/memory-dev started, with
# the test database for Brain's side. Its name keeps it out of the suite, which never needs a server. It prints the scores and
# what each abstention cut would do; with MEMORY_EVAL_RECORD it also writes the cassette the suite replays, once every
# question was answered.
class MemoryEvalLive < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper, MemoryEvalHelper

  DRAFTS = Rails.root.join("tmp/memory_eval")

  # The cassette names the port the app asks by default, keeps no header that says nothing about the answer, is text a person
  # and the data gate can read, and has the day it was recorded, not the suite's.
  VCR.configure do |config|
    config.before_record(:memory_eval) do |interaction|
      interaction.request.uri = interaction.request.uri.sub(%r{\Ahttp://127\.0\.0\.1:\d+}, Hindsight::Client::DEFAULT_BASE_URL)
      interaction.request.headers = interaction.request.headers.slice("Accept", "Content-Type")
      interaction.response.headers = interaction.response.headers.slice("Content-Type")
      interaction.response.body.force_encoding(Encoding::UTF_8)
      interaction.recorded_at = Time.at(Process.clock_gettime(Process::CLOCK_REALTIME)).utc
    end
  end

  setup { ask_at development_port(ENV["MEMORY_EVAL_PORT"]) }

  test "asks the development Hindsight the gold set" do
    remember_the_documents
    score, nearness = MemoryEval::Server.new(client).with_documents { [ recording { answers }, MemoryEval.nearness(gold("recording")) ] }

    puts "\nRecall eval, live: #{score}", score.misses.map { "  miss: #{it}" }, nearness.map { "  #{it}" }
    puts (30..70).map { "  #{MemoryEval::Cut.new(at: it / 100.0, nearness:)}" }
    assert_empty score.answers.select { it.failed_legs.any? }.map(&:to_s), "a leg failed: nothing was recorded"
    keep_recording if record?
  end

  private
    def answers
      puts "Hindsight #{client.version.fetch("api_version")}"
      # Whether a reranked knowledge search gives a score, which the cut would need (ADR-0013 item 5).
      client.search_knowledge("brain-knowledge", gold("recording").last.question, enable_reranking: true)
      MemoryEval.run(gold("recording")) { ask(it) }
    end

    # The client alone would ask the installed Brain's port: the address is always the runtime's.
    def client = Hindsight::Client.new(base_url: Brain::Extensions.memory_server_url)

    def record? = ENV["MEMORY_EVAL_RECORD"].present?

    # The draft is written as the cassette closes, whatever happened: only a run that was answered whole takes the cassette's place.
    def recording(&)
      if record?
        # What an earlier run left would be kept beside this one's answers.
        FileUtils.rm_rf DRAFTS
        VCR.configuration.cassette_library_dir = DRAFTS
        VCR.use_cassette(CASSETTE, record: :all, tag: :memory_eval, &)
      else
        yield
      end
    ensure
      VCR.configuration.cassette_library_dir = MemoryEval::CASSETTES
    end

    def keep_recording
      FileUtils.mv DRAFTS.join("#{CASSETTE}.yml"), MemoryEval::CASSETTES.join("#{CASSETTE}.yml")
      puts "Recorded in test/vcr_cassettes/#{CASSETTE}.yml"
    end
end
