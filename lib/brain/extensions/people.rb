module Brain
  module Extensions
    # People as an extension keeps them (spec/11 §5.4): by their slugs, resolved from any name the Core's resolver takes
    # ("eu" is the owner, a merged person their survivor). Several matches raise `ambiguous`, none `not_found`. Its
    # screens show them by name (`names`), and a slug no person holds any longer by itself.
    module People
      def self.resolve(value)
        ::Person.resolve(value).slug
      end

      # Each slug's name, in one query: `{ "marina-demo" => "Marina" }`. A slug no person has is left out.
      def self.names(slugs)
        slugs = Array(slugs).compact_blank.uniq
        slugs.empty? ? {} : ::Person.where(slug: slugs).pluck(:slug, :name).to_h
      end
    end
  end
end
