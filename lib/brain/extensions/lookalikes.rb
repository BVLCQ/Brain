module Brain
  module Extensions
    # The records of an extension too like one about to be made (P4-19): the Core's own measure of two titles
    # (Task::Similarity, G-08), and the refusal a task gets, `duplicate_suspected` with its candidates. Whoever calls judges
    # them, and names in `judged` the ones it said are others.
    module Lookalikes
      # How many candidates a refusal names.
      MOST = 5

      # Refuses a record titled `title` when one of `among`, each `{ code:, title:, status: }`, is too like it. `titles` are
      # the titles of every record of the type, which say how telling each word is. `words` is the extension's own locale
      # scope: `suspected` for an agent, told of the param that carries its judgement, and `suspected_on_page` for the owner,
      # whose form asks him (`input: :judged`). Each takes `candidates`.
      #
      # Answers the codes of `judged` that are alike, which is what was judged: one named that is like nothing was not.
      def self.refuse(title, among:, titles:, words:, judged: [])
        told, others = alike(title, among, titles).partition { it[:code].in?(judged) }
        candidates = others.first(MOST)

        if candidates.any?
          himself = himself?
          named = candidates.map { himself ? "#{it[:code]} · #{it[:title]}" : "#{it[:code]} (#{it[:status]}) · #{it[:title]} · #{format("%.2f", it[:score])}" }.join(" | ")
          raise Error::DuplicateSuspected.new(I18n.t(himself ? :suspected_on_page : :suspected, scope: words, candidates: named), candidates:)
        end

        told.pluck(:code)
      end

      # Whether he is at the form: inside a served command the voice is the extension's, and who called is kept beside it.
      def self.himself?
        (Extensions.command_caller&.fetch(:voice) || ::Current.voice).in?(%w[ owner phone ])
      end

      def self.alike(title, among, titles)
        index = ::Task::Similarity.new(titles)
        probe = ::Task::Similarity::Profile.new(title:)

        among.filter_map { |record|
          score, why = index.score(probe, ::Task::Similarity::Profile.new(title: record[:title]))
          score, why = 1.0, [ I18n.t("tasks.duplicates.why.title", stems: record[:title]) ] if score < 1 && same?(title, record[:title])
          { **record.slice(:code, :title, :status), score:, why: } if score >= ::Task::Similarity::STRONG
        }.sort_by { [ -it[:score], it[:code] ] }
      end

      # The measure counts only telling words in a-z and 0-9, as Brain 2's did, so it finds nothing in "1:1", "Ver com o time" or "Меню".
      def self.same?(title, other) = ::Folding.same_words?(title, other)
      private_class_method :alike, :same?, :himself?
    end
  end
end
