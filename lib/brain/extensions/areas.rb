module Brain
  module Extensions
    # The owner's areas as an extension keeps them (spec/11 §5.4): by their slugs, resolved from any name, alias or
    # slug the Core's resolver takes (Area.resolve). Several matches raise `ambiguous`, none `not_found`. The portfolio's
    # screens list them all.
    module Areas
      # An area as an extension lists it: its slug and its name.
      Area = Data.define(:slug, :name)

      def self.resolve(value)
        ::Area.resolve(value).slug
      end

      # Every area, in the order the owner added them.
      def self.all
        ::Area.order(:id).map { Area.new(slug: it.slug, name: it.name) }
      end
    end
  end
end
