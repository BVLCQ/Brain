require "test_helper"
require_relative "../support/memory_eval"

# The recall eval (P5-10d, spec/05 §6): the gold set asked of the real router, the real Hindsight provider and its
# client, scored by MemoryEval. Hindsight's answers are the ones P0-05 recorded live, and only 3 of its 13 questions were
# kept, so the other 10 are counted as not scored. What a green eval says is that Brain's own part (routing, cut, ranking)
# still finds the right document in those answers; a change in Hindsight or in the embedding model shows only in a live
# run (P5-10i).
class MemoryEvalTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper

  CASSETTE = "hindsight/bank_lifecycle"
  KNOWLEDGE_BANKS = %r{\Ahttp://127\.0\.0\.1:8890/v1/default/knowledge-banks/}

  # The most wrong documents the recorded questions may cite beside the right one: today's count. It is a ceiling, so an
  # abstention cut of about 0.33 or lower is red; from there to today's 0.40 the same documents are cited. Lower it when
  # recall gets better.
  WRONG_CITATIONS = 4

  # The recording asked with `trace: true`, which adds a trace to the answer, and the app asks without it: everything
  # else of the body must be the recorded one.
  SAME_QUESTION = ->(asked, recorded) { [ asked, recorded ].map { body_of(it) }.uniq.one? }

  def self.body_of(request) = request.body.present? ? JSON.parse(request.body).except("trace") : nil

  setup { extensions(:hindsight).update!(enabled: true) }

  test "cites the right document first for every recorded question, and few wrong ones" do
    capture_recorded_documents
    score = MemoryEval.run(scored("recording"), unscored: gold("no_recording").size, why: "no recording") { ask_the_recording(it) }

    report "recorded answers", score
    assert_equal [], score.misses.map(&:to_s)
    assert_operator score.wrong, :<=, WRONG_CITATIONS, score.answers.map(&:to_s).join("\n")
  end

  # Age never puts a wrong document first (#367): not as all of them grow old together, nor when the right one alone is old.
  test "cites the right document first whatever the age of the documents" do
    capture_recorded_documents
    today = Current.time

    [ 16.days, 30.days, 45.days, 1.year, 5.years ].each do |later|
      travel_to today + later
      score = MemoryEval.run(scored("recording")) { ask_the_recording(it) }
      assert_equal [], score.misses.map(&:to_s), "#{later.inspect} later"
      assert_operator score.wrong, :<=, WRONG_CITATIONS, "#{later.inspect} later"
    end

    travel_to Original.minimum(:captured_at)
    scored("recording").each do |question|
      Original.where(code: question.expects).update_all(captured_at: 5.years.ago)
      assert_equal [], MemoryEval.run([ question ]) { ask_the_recording(it) }.misses.map(&:to_s), "the right one is five years old, the others are of today"
      Original.where(code: question.expects).update_all(captured_at: Time.current)
    end
  end

  test "cites the right record first for every question about the records, and says Não consta for what does not exist" do
    stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)
    score = MemoryEval.run(scored("records"), unscored: gaps.size, why: "known gaps, answered wrong today") { Memory::Router.new.recall(it) }

    report "records, no memory bank", score
    assert score.answerable.any? && score.unanswerable.any?, "the gold set asks nothing of one kind"
    assert_equal [], score.misses.map(&:to_s)
  end

  test "keeps a known gap out of the score only while it is one" do
    stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)
    assert_equal %w[ records ], gaps.map(&:answered_by).uniq

    assert_empty MemoryEval.run(gaps) { Memory::Router.new.recall(it) }.answers.select(&:right?).map(&:to_s),
      "answered right now: take its `gap` out of the gold set, so the eval scores it"
  end

  test "calls a question recorded only when the cassette holds its answer" do
    recorded = interactions.select { it.dig("request", "uri").end_with?("/memories/recall") }.map { JSON.parse(it.dig("request", "body", "string"))["query"] }

    assert_equal recorded.sort, gold("recording").map(&:question).sort
    assert_empty gold("no_recording").map(&:question) & recorded
    assert_equal %w[ no_recording recording records ], MemoryEval.gold.map(&:answered_by).uniq.sort
  end

  test "scores a question with no recording as a failure, never as an answer" do
    capture_recorded_documents
    score = MemoryEval.run(gold("no_recording").first(1)) { ask_the_recording(it) }

    assert_equal [ %w[ memory ] ], score.answers.map(&:failed_legs)
    assert_equal 1, score.misses.size
  end

  test "scores ranks, wrong citations and abstentions" do
    score = MemoryEval.run([ question("a", "SRC-0001"), question("b", "SRC-0002"), question("c", "SRC-0003"), question("d"), question("e") ], unscored: 2, why: "no recording") do
      recall(*{ "a" => %w[ SRC-0001 SRC-0009 ], "b" => %w[ SRC-0009 SRC-0002 ], "c" => [], "d" => [], "e" => %w[ SRC-0009 ] }.fetch(it))
    end

    assert_equal %w[ b c e ], score.misses.map { it.question.question }
    assert_equal "5 of 7 scored, 2 not scored (no recording) · hit@1 1/3, hit@3 2/3, MRR 0.500 · Não consta 1/2 · 3 wrong citations", score.to_s
    assert_equal '"e" expected Não consta, cited ["SRC-0009"]', score.misses.last.to_s
  end

  test "scores an empty set, and an abstention whose leg failed as a miss" do
    assert_equal "0 of 0 scored, 0 not scored · 0 wrong citations", MemoryEval.run([]) { flunk }.to_s

    down = MemoryEval.run([ question("d") ]) { recall(legs: { "memory" => "unavailable" }) }
    assert_equal [ '"d" expected Não consta, cited [] (failed: memory)' ], down.misses.map(&:to_s)
  end

  private
    def gold(answered_by) = MemoryEval.gold.select { it.answered_by == answered_by }
    def scored(answered_by) = gold(answered_by).reject(&:gap)
    def gaps = MemoryEval.gold.select(&:gap)
    def report(what, score) = puts("\nRecall eval, #{what}: #{score}")

    # No knowledge search was recorded for these questions, so that leg asks an empty server and answers nothing.
    def ask_the_recording(question)
      stub_request(:any, KNOWLEDGE_BANKS).to_rack(FakeHindsight.new)
      VCR.use_cassette(CASSETTE, match_requests_on: [ :method, :uri, SAME_QUESTION ]) { Memory::Router.new.recall(question) }
    end

    # The nine documents the recorded server held, read from the recording's own retain, each an original captured on the
    # day it was recorded: a part is cited only when its record stands.
    def capture_recorded_documents
      retained = interactions.find { it.dig("request", "uri").end_with?("/banks/brain/memories") }

      JSON.parse(retained.dig("request", "body", "string"))["items"].each do |item|
        original = acting_as(:owner) do
          Original.capture(io: StringIO.new(item["content"]), filename: "#{item["document_id"]}.md", kind: "documents", captured_at: Time.httpdate(retained["recorded_at"]))
        end
        assert_equal item["document_id"], original.code
      end
    end

    def interactions
      @interactions ||= YAML.load_file(Rails.root.join("test/vcr_cassettes/#{CASSETTE}.yml"))["http_interactions"]
    end

    def question(text, *expects) = MemoryEval::Question.new(question: text, expects:, answered_by: "records")

    def recall(*codes, legs: {})
      Memory::Recall.new(parts: codes.map { Memory::Recall::Part.new(leg: "memory", code: it, label: "[doc]", excerpt: it) }, legs:, question: nil)
    end
end
