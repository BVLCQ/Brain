# The recall eval's scoring (P5-10d, spec/05 §6), in the place of Brain 2's memory_eval.py: a gold set of questions, each
# with the codes that answer it, judged against the codes an answer cites, in order. Deterministic: no LLM judges anything. The
# block given to `run` asks the question and answers with a Memory::Recall. `nearness` reads how close the memory bank says
# each document is to a question, which is what the abstention cut is measured on (P5-10i, ADR-0013).
class MemoryEval
  GOLD = Rails.root.join("test/fixtures/files/memory_gold.yml")
  CASSETTES = Rails.root.join("test/vcr_cassettes")

  # What the server holds while the eval asks it: P0-05's nine documents in the memory bank, and its playbook in the
  # knowledge bank, under the code Brain gives the tenth original captured. Each is read from the recording that sent it.
  Document = Data.define(:code, :content, :tags, :reference)
  REFERENCE = "SRC-0010"

  Question = Data.define(:question, :expects, :answered_by, :gap) do
    def initialize(question:, expects:, answered_by:, gap: nil) = super
    def answerable? = expects.any?
  end

  # What one question got: the codes cited, in order, and the legs that failed instead of answering.
  Answer = Data.define(:question, :codes, :failed_legs) do
    # Where the first right code came, from 1, or nil.
    def rank = codes.index { it.in?(question.expects) }&.next
    def wrong = codes - question.expects
    def right? = failed_legs.empty? && (question.answerable? ? rank == 1 : codes.empty?)
    def to_s = "#{question.question.inspect} expected #{question.expects.presence&.join(" or ") || "Não consta"}, cited #{codes.inspect}#{" (failed: #{failed_legs.join(", ")})" if failed_legs.any?}"
  end

  # The answers to one kind of question, and how many of that kind the gold set holds unscored, and why.
  Score = Data.define(:answers, :unscored, :why) do
    def total = answers.size + unscored
    def misses = answers.reject(&:right?)
    def hits(at) = answerable.count { it.rank&.<=(at) }
    def reciprocal_rank = answerable.sum { it.rank ? 1.fdiv(it.rank) : 0.0 }.fdiv(answerable.size)
    def abstained = unanswerable.count(&:right?)
    def wrong = answers.sum { it.wrong.size }
    def answerable = answers.select { it.question.answerable? }
    def unanswerable = answers - answerable

    def to_s
      parts = [ "#{answers.size} of #{total} scored, #{unscored} not scored#{" (#{why})" if why}" ]
      parts << "hit@1 #{hits(1)}/#{answerable.size}, hit@3 #{hits(3)}/#{answerable.size}, MRR #{format("%.3f", reciprocal_rank)}" if answerable.any?
      parts << "Não consta #{abstained}/#{unanswerable.size}" if unanswerable.any?
      parts << "#{wrong} wrong citations"
      parts.join(" · ")
    end
  end

  # How close the memory bank says each document is to one question: its code and its semantic similarity, whatever the cut.
  Nearness = Data.define(:question, :similarities) do
    # One the server left out of its answer is at no distance it says: 0.
    def right = similarities.values_at(*question.expects).compact.max || 0.0
    def wrong = similarities.except(*question.expects).values.max || 0.0
    # How far the right document is ahead of the nearest wrong one.
    def lead = right - wrong
    def to_s = format("%-42s %s", question.question, question.answerable? ? format("right %.3f, nearest wrong %.3f, lead %+.3f", right, wrong, lead) : format("nothing answers it, nearest %.3f", wrong))
  end

  # What an abstention cut would do to those answers: the right documents it keeps, and the questions nothing answers for
  # which it leaves nothing.
  Cut = Data.define(:at, :nearness) do
    def kept = answerable.count { it.right >= at }
    def abstained = unanswerable.count { it.wrong < at }
    def answerable = nearness.select { it.question.answerable? }
    def unanswerable = nearness - answerable
    def to_s = format("cut %.2f: right document kept %d/%d, Não consta %d/%d", at, kept, answerable.size, abstained, unanswerable.size)
  end

  class << self
    def gold = YAML.load_file(GOLD).map { Question.new(**it.symbolize_keys) }

    def documents
      sent("bank_lifecycle", "/banks/brain/memories").map { Document.new(code: it["document_id"], content: it["content"], tags: it["tags"], reference: false) } +
        sent("knowledge_bank", "/ingest").map { Document.new(code: REFERENCE, content: it["text"], tags: it["tags"], reference: true) }
    end

    def nearness(questions)
      questions.map do |question|
        found = Hindsight::Provider.recall(question.question, bank: "memory", limit: Memory::Router::FETCH)
        # The server says no similarity of a document only a word of the question found: it is under the server's own floor.
        Nearness.new(question:, similarities: found.to_h { [ it.code, it.score ] }.compact)
      end
    end

    def run(questions, unscored: 0, why: nil)
      Score.new(answers: questions.map { |question| answer(question, yield(question.question)) }, unscored:, why:)
    end

    private
      def sent(cassette, path)
        interactions = YAML.load_file(CASSETTES.join("hindsight/#{cassette}.yml"))["http_interactions"]
        JSON.parse(interactions.find { it.dig("request", "uri").end_with?(path) }.dig("request", "body", "string"))["items"]
      end

      def answer(question, recall)
        Answer.new(question:, codes: recall.parts.map(&:code).uniq, failed_legs: recall.legs.select { |_, state| state == "unavailable" }.keys)
      end
  end
end
