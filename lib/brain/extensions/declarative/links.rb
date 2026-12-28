module Brain
  module Extensions
    module Declarative
      # The records a link of a package may name, by code: the Core's below, its own, and those of an extension it requires
      # (Loader). It says which are there, and nothing else of them: no code of another extension runs, and one that is off
      # still has its records. It reads a table by its name (Extension::RecordTable), and holds no record it could write.
      module Links
        CORE = { "TASK" => "tasks", "DEC" => "decisions", "WIN" => "wins", "SRC" => "originals", "GOAL" => "goals", "PROJ" => "projects" }.freeze

        # Those of the codes that a record has, asked once per kind.
        def self.standing(codes)
          codes.uniq.group_by { ::Codes.split(it)&.first }.flat_map { |sequence, group| held(sequence, group) }.to_set
        end

        # The names of the people of these slugs, by slug; of one that became another, the name they have now.
        def self.people(slugs) = ::Person.where(slug: slugs.uniq).includes(:merged_into).to_h { [ it.slug, it.survivor.name ] }

        # A code nobody numbers now is of a package that is not here, whose records stay.
        def self.held(sequence, codes)
          if (table = CORE[sequence])
            ::Extension::RecordTable.named(table).among(codes)
          elsif (type = Extensions.registry.record_type_with_prefix(sequence))
            ::Extension::RecordTable.new(type).among(codes)
          else
            ::Extension::RecordTable.named("extension_records").among(codes)
          end
        end
        private_class_method :held
      end
    end
  end
end
