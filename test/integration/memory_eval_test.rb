require "test_helper"
require_relative "../support/memory_eval_helper"

# The recall eval (P5-10d, spec/05 §6): the gold set asked of the real router, the real Hindsight provider and its
# client, scored by MemoryEval. Hindsight's answers are the ones `bin/rails memory:eval[record]` recorded live (P5-10i). What a
# green eval says is that Brain's own part (routing, cut, ranking) still finds the right document in those answers; a change
# in Hindsight or in the embedding model shows only in a live run (`bin/rails memory:eval`, test/live/memory_eval.rb).
class MemoryEvalTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper, MemoryEvalHelper

  # The most wrong documents the 13 answerable questions may cite beside the right one: today's count, 18 of the memory bank
  # and the playbook once for each question. It is a ceiling: lower it when recall gets better.
  WRONG_CITATIONS = 31

  # The same for the 12 that nothing answers: 17 of the memory bank, and the playbook for each of the 8 it does not abstain on.
  UNANSWERED_CITATIONS = 25

  # The questions nothing answers that recall says "Não consta" to. All those of the 12 for which the memory bank has nothing at
  # the cut or above. It is a floor: add to it when recall gets better.
  ABSTAINED = [ "campeonato de futebol", "quem é o veterinário do gato do vizinho?", "senha do wifi", "what is the capital of Australia?" ]

  setup { extensions(:hindsight).update!(enabled: true) }

  test "cites the right document first for every recorded question, and few wrong ones" do
    remember_the_documents
    score = replaying { MemoryEval.run(answerable) { ask(it) } }

    report "recorded answers", score
    assert_equal 13, score.answers.size
    assert_equal [], score.misses.map(&:to_s)
    assert_operator score.wrong, :<=, WRONG_CITATIONS, score.answers.map(&:to_s).join("\n")
  end

  # Age never puts a wrong document first (#367): not as all of them grow old together, nor when the right one alone is old.
  test "cites the right document first whatever the age of the documents" do
    remember_the_documents
    today = Current.time

    replaying do
      [ 16.days, 30.days, 45.days, 1.year, 5.years ].each do |later|
        travel_to today + later
        assert_equal [], MemoryEval.run(answerable) { ask(it) }.misses.map(&:to_s), "#{later.inspect} later"
      end

      travel_to Original.minimum(:captured_at)
      answerable.each do |question|
        Original.where(code: question.expects).update_all(captured_at: 5.years.ago)
        assert_equal [], MemoryEval.run([ question ]) { ask(it) }.misses.map(&:to_s), "the right one is five years old, the others are of today"
        Original.where(code: question.expects).update_all(captured_at: Time.current)
      end
    end
  end

  # The playbook answers none of the 12, and the knowledge search gives it to all of them (P5-10j, ADR-0013 item 5). The other 8 are
  # the known gap, not the contract: a wrong document of the memory bank is as close to them as a right one is to its question.
  test "says Não consta to every question the memory bank has nothing for, whatever the knowledge bank holds" do
    remember_the_documents
    score = replaying { MemoryEval.run(unanswerable) { ask(it) } }

    report "recorded answers to what nothing answers", score
    assert_equal 12, score.answers.size
    assert_empty ABSTAINED - score.answers.select(&:right?).map { it.question.question }, score.misses.map(&:to_s).join("\n")
    assert_operator score.wrong, :<=, UNANSWERED_CITATIONS, score.misses.map(&:to_s).join("\n")
  end

  # What the gate stands on: the search answers any question with what it holds.
  test "finds the playbook for every question in the recorded knowledge search, whether it answers or not" do
    remember_the_documents
    found = replaying { gold("recording").map { Hindsight::Provider.recall(it.question, bank: "knowledge", limit: 1).map(&:code) } }

    assert_equal [ [ MemoryEval::REFERENCE ] ] * 25, found
  end

  test "gives no score to a knowledge result, reranked or not" do
    results = replaying do
      [ true, false ].flat_map { Hindsight::Client.new.search_knowledge("brain-knowledge", unanswerable.last.question, enable_reranking: it)["results"] }
    end

    # The text comes back as it was sent, which is how the live run tells its own document from another's.
    assert_equal [ [ MemoryEval::REFERENCE, MemoryEval.documents.last.content ] ] * 2, results.map { it.values_at("document_id", "text") }
    assert_empty results.flat_map(&:keys).grep(/score/)
  end

  # What the abstention cut and the weight of age stand on (ADR-0013 items 1 and 7).
  test "keeps every right document with today's cut, though no cut tells them all from the nearest of what nothing answers" do
    nearness = replaying { MemoryEval.nearness(gold("recording")) }
    right, nearest = nearness.partition { it.question.answerable? }.then { |ours, none| [ ours.map(&:right), none.map(&:wrong) ] }

    assert_equal "cut 0.40: right document kept 13/13, Não consta 4/12", MemoryEval::Cut.new(at: Memory::Router::MIN_SCORE, nearness:).to_s
    assert_equal [ 0.411, 0.45 ], [ right.min.round(3), nearest.max.round(3) ]
    assert_operator nearness.select { it.question.answerable? }.map(&:lead).min, :>, Memory::Ranking::AGE_WEIGHT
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

  test "scores as recorded exactly the questions the cassette holds an answer to" do
    recorded = YAML.load_file(MemoryEval::CASSETTES.join("#{CASSETTE}.yml"))["http_interactions"].select { it.dig("request", "uri").end_with?("/memories/recall") }
      .map { JSON.parse(it.dig("request", "body", "string"))["query"] }

    assert_equal recorded.sort, gold("recording").map(&:question).sort
    assert_equal %w[ recording records ], MemoryEval.gold.map(&:answered_by).uniq.sort
  end

  test "scores a question with no recording as a failure, never as an answer" do
    remember_the_documents
    score = replaying { MemoryEval.run([ question("quem afina o piano?"), question("quem escreveu o manual do piano?") ]) { ask(it) } }

    assert_equal [ %w[ memory ], %w[ memory knowledge ] ], score.answers.map(&:failed_legs)
    assert_equal 2, score.misses.size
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

  test "reads how far the right document is ahead, and what each cut would do" do
    near = [
      MemoryEval::Nearness.new(question: question("a", "SRC-0001", "SRC-0002"), similarities: { "SRC-0001" => 0.3, "SRC-0002" => 0.5, "SRC-0003" => 0.4 }),
      MemoryEval::Nearness.new(question: question("b", "SRC-0004"), similarities: { "SRC-0003" => 0.6 }),
      MemoryEval::Nearness.new(question: question("c"), similarities: { "SRC-0003" => 0.5 }),
      MemoryEval::Nearness.new(question: question("d"), similarities: {})
    ]

    assert_equal [ 0.1, -0.6 ], near.first(2).map { it.lead.round(3) }
    assert_equal "cut 0.50: right document kept 1/2, Não consta 1/2", MemoryEval::Cut.new(at: 0.5, nearness: near).to_s
    assert_equal "cut 0.51: right document kept 0/2, Não consta 2/2", MemoryEval::Cut.new(at: 0.51, nearness: near).to_s
  end

  private
    def answerable = gold("recording").select(&:answerable?)
    def unanswerable = gold("recording") - answerable
    def scored(answered_by) = gold(answered_by).reject(&:gap)
    def gaps = MemoryEval.gold.select(&:gap)
    def report(what, score) = puts("\nRecall eval, #{what}: #{score}")
    def replaying(&) = VCR.use_cassette(CASSETTE, allow_playback_repeats: true, &)
    def question(text, *expects) = MemoryEval::Question.new(question: text, expects:, answered_by: "records")

    def recall(*codes, legs: {})
      Memory::Recall.new(parts: codes.map { Memory::Recall::Part.new(leg: "memory", code: it, label: "[doc]", excerpt: it) }, legs:, question: nil)
    end
end
