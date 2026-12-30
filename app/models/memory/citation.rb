# What a recollection of the memory bank says in front of its record (spec/05 §4), for every reader of one: the router (/ask, the recall
# hook, MCP, the CLI, the test on Memória) and the dossier (its JSON, and "Da memória" on a goal's, a project's and a person's page).
#
# In embed the bank answers with the document's own text, and that text has its record's provenance. An LLM that read the bank answers with
# facts it wrote (P5-13), true or not, and no record said them. So where an LLM may have written (Memory::Reading#llm_wrote?), a
# recollection is only a way to its document: what is cited is Brain's own text of it, the passage that shares the most words with the
# fact, whole, so that nothing it denies is left out. The name of somebody is no such word: a document speaks of many things about one
# person. With no such passage, the fact itself is a hint: `[memória]`, never the record's provenance, nor its date, nor "vale", with the
# note to confirm it; and to a question that asks for the exact words it is no answer at all. A document still kept whole answers with
# its own text there too, as in embed.
class Memory::Citation < Data.define(:text, :prov)
  HINT = "memória"

  # The words of the fact a passage has in it, at the least, to be what the fact came from.
  SHARED = 2
  WORD_MIN = 3

  class << self
    # By pair of a recollection and its source, the citation of each, nil for one that is none.
    def of(pairs, literal: false)
      reading = Memory::Reading.new
      codes = pairs.map { |_, source| source.code }.uniq
      texts, whole, names = own_texts(codes), reading.kept_whole(codes), names_of_people if reading.llm_wrote?

      pairs.filter_map do |recollection, source|
        fact, own = recollection.excerpt, texts&.fetch(source.code, "")
        citation = if own.nil? || (whole.include?(source.code) && Folding.fold(own).include?(Folding.fold(fact)))
          new(text: fact, prov: source.prov)
        else
          from(fact, own, source, literal:, names:)
        end
        [ recollection, source, citation ] if citation
      end
    end

    private
      def own_texts(codes) = Memory::Corpus.new(codes:).documents.to_h { [ it.id, it.content ] }

      def names_of_people = words(Person.includes(:aliases).flat_map { it.names.excluding(it.email) }.join(" "))

      def from(fact, own, source, literal:, names:)
        if (passage = passage_of(own, words(fact) - names)) then new(text: passage, prov: source.prov)
        elsif !literal then new(text: fact, prov: HINT)
        end
      end

      def passage_of(own, wanted)
        best, shared = passages(own).map { [ it, (words(it) & wanted).size ] }.max_by.with_index { |(_, count), index| [ count, -index ] }
        best if shared.to_i >= [ SHARED, wanted.size ].min && wanted.any?
      end

      # Each paragraph, and a long one by its sentences, none longer than an excerpt.
      def passages(own)
        own.split(/\n+/).map(&:strip).reject(&:empty?).flat_map { it.size > max ? sentences(it) : it }
      end

      def sentences(paragraph)
        paragraph.split(/(?<=[.!?…;])\s+/).flat_map { it.size > max ? it.scan(/.{1,#{max}}/m) : it }.each_with_object([]) do |sentence, kept|
          kept.last && kept.last.size + sentence.size < max ? kept.last << " " << sentence : kept << +sentence
        end
      end

      def max = Memory::Router::EXCERPT_MAX

      def words(text) = Folding.words(text).split.select { it.size >= WORD_MIN }.uniq
  end

  def hint? = prov == HINT

  def label = "[#{prov}]"
end
