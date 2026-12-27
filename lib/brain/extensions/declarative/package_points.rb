module Brain
  module Extensions
    module Declarative
      # The points as a package registers through them: what serves its commands and its routines is Brain's own class, what
      # builds its exports is a Template and what answers its page is its Screens, since a package has no code. The page is drawn
      # by the Core's own view. Every other rule of each point is the same.
      class PackagePoints < Points
        private
          def own_class?(name) = name == Command.name || name.is_a?(Template) || name.is_a?(Screens)

          def own_template?(template) = template == Screens::TEMPLATE

          def builder(made) = made
      end
    end
  end
end
