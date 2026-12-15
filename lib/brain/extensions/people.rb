module Brain
  module Extensions
    # People as an extension keeps them (spec/11 §5.4): by their slugs, resolved from any name the Core's resolver takes
    # ("eu" is the owner, a merged person their survivor). Several matches raise `ambiguous`, none `not_found`.
    module People
      def self.resolve(value)
        ::Person.resolve(value).slug
      end
    end
  end
end
