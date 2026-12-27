# Identity resolution (Brain 2's people.resolve and the CLI's _resolve_people): "Mari-demo", "@marina-demo" or
# "marina-demo@example.com" all name one person. The resolver never guesses: several matches raise `ambiguous`
# with the candidates, none raises `not_found`.
module Person::Resolvable
  extend ActiveSupport::Concern

  # "eu", in any letter case, is the owner in any person field (spec/02 §1).
  OWNER_WORD = "eu"
  TOKEN_SEPARATOR = /[^a-z0-9@._-]+/
  # How many of the people who answer to a name its refusal lists: enough to choose from, and a bound on what is sent.
  CANDIDATES_LISTED = 20

  class_methods do
    def resolve(text)
      if text.is_a?(Person)
        text.survivor
      elsif Folding.fold(text) == OWNER_WORD
        owner
      elsif (person = find_by(slug: text.to_s))
        person.survivor
      else
        resolve_one(text, candidates_for(text))
      end
    end

    # Candidates in order of confidence: an exact name, slug, alias or e-mail; otherwise the people one of whose names
    # has, for every word of the query, a word starting with it. A merged person counts as the one who absorbed them.
    def candidates_for(text)
      query = Folding.fold(text).delete_prefix("@")
      return [] if query.empty?

      people = includes(:aliases).order(:id).to_a
      matches = people.select { |person| person.names.any? { Folding.fold(it) == query } }
      matches = people.select { |person| starts_every_word?(person, words_of(text)) } if matches.empty?
      matches.map(&:survivor).uniq
    end

    private
      def resolve_one(text, candidates)
        case candidates.size
        when 1
          candidates.first
        when 0
          raise Brain::Error::NotFound, I18n.t("people.resolve.not_found", value: text)
        else
          raise ambiguous(text, candidates)
        end
      end

      def ambiguous(text, candidates)
        slugs = candidates.first(CANDIDATES_LISTED).map(&:slug)
        words = { value: text, candidates: slugs.join(", ") }
        return Brain::Error::Ambiguous.new(I18n.t("people.resolve.ambiguous", **words), candidates: slugs) if slugs.size == candidates.size

        Brain::Error::Ambiguous.new(I18n.t("people.resolve.ambiguous_many", **words, total: candidates.size, shown: slugs.size),
          candidates: slugs, candidates_total: candidates.size)
      end

      # A query of only dots or separators has no words, and matches nobody (Brain 2 matched everybody).
      def starts_every_word?(person, words)
        words.any? && person.names.any? do |name|
          name_words = words_of(name)
          words.all? { |word| name_words.any? { it.start_with?(word) } }
        end
      end

      def words_of(text)
        Folding.fold(text).delete_prefix("@").split(TOKEN_SEPARATOR).map { it.sub(/\.+\z/, "") }.compact_blank
      end
  end
end
