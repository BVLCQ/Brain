module Brain
  module Extensions
    module Declarative
      # The points as a package registers through them: what serves its commands and its routines is Brain's own class, and what
      # builds its exports is a Template, since a package has no code. Every other rule of each point is the same.
      class PackagePoints < Points
        private
          def own_class?(name) = name == Command.name || name.is_a?(Template)

          def builder(template) = template
      end
    end
  end
end
