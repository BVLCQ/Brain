module Brain
  module Extensions
    module Declarative
      # The points as a package registers through them: what serves its commands is Brain's own class, since a package has no
      # code. Every other rule of a served command is the same.
      class PackagePoints < Points
        private
          def own_class?(name) = name == Command.name
      end
    end
  end
end
