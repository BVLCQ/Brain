# The recall eval's scoring (P5-10d, spec/05 §6), in the place of Brain 2's memory_eval.py: a gold set of questions, each
# with the codes that answer it, judged against the codes an answer cites, in order. Deterministic: no LLM judges anything. The
# block given to `run` asks the question and answers with a Memory::Recall.
class MemoryEval
  GOLD = Rails.root.join("test/fixtures/files/memory_gold.yml")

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

  class << self
    def gold = YAML.load_file(GOLD).map { Question.new(**it.symbolize_keys) }

    def run(questions, unscored: 0, why: nil)
      Score.new(answers: questions.map { |question| answer(question, yield(question.question)) }, unscored:, why:)
    end

    private
      def answer(question, recall)
        Answer.new(question:, codes: recall.parts.map(&:code).uniq, failed_legs: recall.legs.select { |_, state| state == "unavailable" }.keys)
      end
  end
end
