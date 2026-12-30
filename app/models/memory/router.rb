# Routed recall (spec/05 §4, K-04, I-07), ported from Brain 2's router and recall hook (route.py, recall_context.py):
# the record leg, from the database, always; then the memory and knowledge legs, one `recall` each of the one memory
# provider that is on (spec/11 §3), memory then knowledge. Scores from different banks are never compared: each leg is
# cut, ranked (Memory::Ranking) and capped on its own, then the legs are concatenated in that order, deduplicated by
# text and capped.
#
# - **Routing.** A question about a record that the record leg answered, naming no person and not asking for the exact
#   words, is answered by the records alone: the banks would add nothing. A question shorter than SHORT_QUESTION that
#   names no person is not sent to the banks either. The knowledge bank is asked only when the memory leg answered, or
#   when the question asks for a document (Memory::Question#document?): its search brings the nearest document to any
#   question and gives no score, so alone it would answer what nothing answers (ADR-0013 item 5).
# - **Abstention.** A memory result scoring under MIN_SCORE grounds nothing and is dropped; a leg whose results carry
#   no score keeps the server's order. A result whose code names no standing record (a stale document, a discarded
#   original) is never cited. With nothing left in any leg, the answer is "Não consta", unless a leg could not be asked
#   (Memory::Recall.no_answer).
# - **Labels.** Every part carries its provenance label and its code; a bank part's label, date and supersession come
#   from the record its code names, the truth, rather than from the bank. What an LLM wrote in the memory bank is never told as the
#   record's: the document's own text is, or it is a hint (Memory::Citation).
# - **Deadlines.** Each provider leg runs inside its own deadline (Brain::Extensions.deadline): every wait of a call to
#   the server (connect, write, each read) is a socket timeout of at most the time left, and no call starts after it,
#   though a server dripping its answer can stretch one call past it. A leg that runs out of time, raises or breaks the
#   contract is reported and skipped, and the others still answer.
#
# The router writes no domain record (no row, no event); the provider's calls are listed in the egress register.
class Memory::Router
  # Brain 2's cap on a recall (spec/05 §5), and on each leg: the records' lines, the excerpts of a question asking for the
  # exact words, the excerpts of any other.
  LIMIT = 5
  RECORD_LIMIT = Memory::RecordLeg::LIMIT
  LITERAL_LIMIT = 2
  CONTEXT_LIMIT = 3

  # The semantic similarity under which a memory result grounds nothing. Brain 2 cut at 0.62, for its server. Measured on
  # Hindsight 1.3 with bge-m3 (P5-10i, test/vcr_cassettes/hindsight/recall_eval.yml), the right document of 13 questions
  # scores from 0.411 to 0.648, and the nearest one of 12 questions nothing answers up to 0.450: no cut tells them all
  # apart. This one keeps the 13 and leaves nothing for 4 of the 12; the table is in ADR-0013's amendment.
  MIN_SCORE = 0.40

  # Seconds each provider leg may take. P0-05 measured a recall at 20–38 ms and a knowledge search at 23 ms on a warm
  # server (docs/reports/hindsight.md §3); a question to Brain also waits for a cold embedding model, within the ~2 s
  # Brain 2's hook took in all. The recall hook (P5-06) passes shorter ones.
  DEADLINES = { "memory" => 2.0, "knowledge" => 2.0 }.freeze

  # Brain 2's hook sent no shorter question to the banks, unless it named a person.
  SHORT_QUESTION = 12

  # The most results asked of a bank, before the cut: enough for the cap after the abstention and the deduplication.
  FETCH = 10

  # An excerpt is cut here, so no bank answer fills a page.
  EXCERPT_MAX = 400

  class << self
    # The abstention (spec/05 §4), shared with the dossier's excerpts: results with a score keep only those at MIN_SCORE
    # or above; a leg with none keeps them all, in the server's order.
    def abstained(recollections)
      if scored?(recollections)
        recollections.select { it.score.is_a?(Numeric) && it.score >= MIN_SCORE }
      else
        recollections
      end
    end

    def scored?(recollections)
      recollections.any? { it.score.is_a?(Numeric) && it.score.positive? }
    end
  end

  def initialize(registry: Brain::Extensions.registry, deadlines: {})
    @registry = registry
    @deadlines = DEADLINES.merge(deadlines.to_h.stringify_keys)
  end

  def recall(text, limit: LIMIT)
    question, parts, state = record_leg(text, limit: [ RECORD_LIMIT, limit ].min)
    legs = { "record" => state }

    caps = provider_caps(question, parts, limit)
    provider = Memory.provider(registry: @registry)
    Brain::Extensions::MemoryProvider::BANKS.each do |bank|
      confirmed = bank == "memory" || legs["memory"] == "answered" || question.document?
      found, legs[bank] = provider_leg(provider, question, bank, cap: caps[bank], room: limit - parts.size, confirmed:)
      parts += found
    end

    Memory::Recall.new(parts: deduplicated(parts).first(limit), legs:, question:)
  end

  private
    # What he typed is his, of any shape: one that takes too long to read, or that Brain knows it cannot read (Memory::RecordLeg#unread?), leaves
    # this leg `unread`, and never fails the answer.
    def record_leg(text, limit:)
      question = Memory::Question.new(text)
      leg = Memory::RecordLeg.new(question)
      parts = leg.parts(limit:)
      [ question, parts, leg.unread? ? "unread" : (parts.any? ? "answered" : "empty") ]
    rescue Regexp::TimeoutError => error
      Rails.error.report(error, handled: true, context: { leg: "record" })
      [ Memory::Question::Unread.new(text), [], "unread" ]
    end

    # The banks are not asked about a record the record leg answered, unless the question names a person or asks for
    # the exact words, nor for a short question naming nobody.
    def provider_caps(question, parts, limit)
      if (parts.any? && question.record? && question.people.empty? && !question.literal?) ||
          (question.text.strip.size < SHORT_QUESTION && question.people.empty?)
        {}
      else
        { "memory" => question.literal? ? LITERAL_LIMIT : CONTEXT_LIMIT, "knowledge" => limit }
      end
    end

    def provider_leg(provider, question, bank, cap:, room:, confirmed:)
      if provider.nil?
        [ [], "off" ]
      elsif cap.nil? || room <= 0
        [ [], "skipped" ]
      elsif (silence = Memory.silence)
        [ [], silence ]
      elsif !confirmed
        [ [], reference_documents? ? "unconfirmed" : "empty" ]
      else
        found = ask(provider, question, bank).first([ cap, room ].min)
        [ found, found.any? ? "answered" : "empty" ]
      end
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { extension: provider.extension, bank: })
      [ [], "unavailable" ]
    end

    # With none, the knowledge bank holds nothing, and there is nothing to say of it.
    def reference_documents? = Original.where(reference: true).where.not(status: "descartado").exists?

    # One leg: the question, and for a question naming people also the question with their other names (Brain 2's
    # expansion), each a `recall` of the bank within the leg's deadline; then the cut, the records' truth and the rank.
    def ask(provider, question, bank)
      recollections = Brain::Extensions.deadline(@deadlines.fetch(bank)) do
        queries(question).flat_map { recollections(provider, it, bank) }.uniq { [ it.code, it.excerpt ] }
      end

      ranked(cited(grounded(self.class.abstained(recollections)), question, bank), bank)
    end

    def queries(question)
      names = question.people.first(2).flat_map { |person| person.names.excluding(person.email).first(3) }.uniq
      expanded = [ question.text, *names ].join(" ")
      [ question.text, (expanded if names.any? && expanded != question.text) ].compact
    end

    def recollections(provider, text, bank)
      Array(Memory::Provider.of(provider).recall(text, bank:, limit: FETCH)).select do |recollection|
        recollection.is_a?(Brain::Extensions::MemoryProvider::Recollection) && recollection.bank == bank &&
          recollection.code.is_a?(String) && recollection.excerpt.is_a?(String)
      end
    end

    # Each result with the record its code names, or dropped when none stands.
    def grounded(recollections)
      sources = Memory::Source.find(recollections.map(&:code))
      recollections.filter_map { |recollection| sources[Codes.parse(recollection.code)]&.then { [ recollection, it ] } }
    end

    # Each with what is told of it. Two facts of one passage are the passage once.
    def cited(pairs, question, bank)
      cited = if bank == "memory"
        Memory::Citation.of(pairs, literal: question.literal?)
      else
        pairs.map { |recollection, source| [ recollection, source, Memory::Citation.new(text: recollection.excerpt, prov: source.prov) ] }
      end
      cited.uniq { |_, source, citation| [ source.code, citation.text ] }
    end

    # The ranking marks every result (its date, provenance, supersession); a leg with no score keeps the server's order,
    # which is its only measure of relevance, rather than be sorted by date, and its parts carry no made-up score.
    def ranked(cited, bank)
      items = cited.map do |recollection, source, citation|
        Memory::Ranking::Item.new(ref: source.code, text: citation.text, code: source.code, on: source.on,
          score: recollection.score, prov: citation.prov, fact_class: source.fact_class)
      end
      supersedes = cited.filter_map { |_, source| [ source.code, source.superseded_by ] if source.superseded_by }.to_h
      scored = self.class.scored?(cited.map(&:first))

      # A hint is ranked by itself, after the rest: what an LLM wrote contradicts nothing, or it would supersede a record.
      hints, items_of_records = items.partition { it.prov == Memory::Citation::HINT }
      rank = Memory::Ranking.rank(items_of_records, supersedes:) + hints.flat_map { Memory::Ranking.rank([ it ], supersedes:) }.sort_by { -it.score.to_f }
      rank = rank.sort_by { |ranked| items.index { it.equal?(ranked.item) } } unless scored

      rank.map do |ranked|
        Memory::Recall::Part.new(leg: bank, code: ranked.item.code, label: "[#{ranked.item.prov}]", excerpt: excerpt(ranked.item.text),
          score: (ranked.score if scored), on: ranked.on, status: ranked.status, superseded_by: ranked.superseded_by)
      end
    end

    def excerpt(text)
      text.size > EXCERPT_MAX ? "#{text[0, EXCERPT_MAX]}…" : text
    end

    # Brain 2's key: the text, lowercased, without a closing period, to 120 characters.
    def deduplicated(parts)
      parts.uniq { |part| part.excerpt.downcase.sub(/[. ]+\z/, "")[0, 120] }
    end
end
