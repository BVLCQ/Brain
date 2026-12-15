module Brain
  module Extensions
    # The owner's areas as an extension keeps them (spec/11 §5.4): by their slugs, resolved from any name, alias or
    # slug the Core's resolver takes (Area.resolve). Several matches raise `ambiguous`, none `not_found`.
    module Areas
      def self.resolve(value)
        ::Area.resolve(value).slug
      end
    end
  end
end
