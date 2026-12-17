# What a combobox offers (people, projects, deliverables, areas, and the open tasks a blocker names; ui-style.md §6),
# asked of the server as the owner types so the aliases and the folding are the model's own, never matched in JavaScript.
# A person is found by any name they answer to (Person.candidates_for), the rest by the words of their code and title.
class Form::Options
  Option = Data.define(:value, :label, :hint)

  SOURCES = %w[ people projects deliverables areas tasks ].freeze
  LIMIT = 8

  class << self
    def search(source, query, project: nil)
      source = checked(source)
      query = query.to_s.truncate(100, omission: "")

      case source
      when "people" then people(query)
      when "projects" then matching(Project.includes(:goal).order(:id), query) { option(it.code, it.title, it.goal.title) }
      when "deliverables" then deliverables(query, project)
      when "areas" then matching(Area.order(:slug), query) { option(it.slug, it.name, it.slug) }
      when "tasks" then matching(Task.active.includes(:owner).order(:code), query) { option_of("tasks", it) }
      end.first(LIMIT)
    end

    # The options for values already chosen (an edit's, or what a failed save gave back), in the order given; a value no
    # record has stays as it was written, so the form never drops what it was handed.
    def find(source, values)
      source = checked(source)
      values = Array(values).compact_blank

      values.map { |value| record_for(source, value)&.then { option_of(source, it) } || Option.new(value.to_s, value.to_s, nil) }
    end

    # Whether the owner's text already is someone, as a name, a slug or an alias: then "nova pessoa" would only repeat them.
    def known_person?(text)
      Person.candidates_for(text).any? { |person| person.names.any? { Folding.fold(it) == Folding.fold(text) } }
    end

    private
      def checked(source)
        SOURCES.include?(source.to_s) ? source.to_s : raise(ArgumentError, "a combobox reads one of #{SOURCES.join(", ")}")
      end

      def people(query)
        if query.blank?
          Person.where(merged_into_id: nil).order(:name).limit(LIMIT).map { option_of("people", it) }
        else
          Person.candidates_for(query).map { option_of("people", it) }
        end
      end

      def deliverables(query, project)
        scope = Deliverable.includes(:project).where.not(state: "cancelado").order(:project_id, :id)
        scope = scope.where(project: Project.find_by(code: Codes.parse(project))) if project.present? && Codes.parse(project)

        matching(scope, query) { option(it.code, it.title, it.project.title) }
      end

      # Every word the owner typed starts a word of the record's code or title, folded as names are.
      def matching(scope, query)
        words = Folding.fold(query).split
        found = scope.select { |record| words.all? { |word| haystack(record).any? { it.start_with?(word) } } }

        found.map { yield it }
      end

      def haystack(record)
        text = Folding.fold([ record.try(:code), record.try(:title), record.try(:name), record.try(:slug) ].compact.join(" "))

        text.split(/[^[:alnum:]]+/) + text.split
      end

      def record_for(source, value)
        case source
        when "people" then Person.find_by(slug: value)&.survivor
        when "projects" then Project.find_by(code: Codes.parse(value))
        when "deliverables" then Deliverable.find_by(code: Codes.parse(value))
        when "areas" then Area.find_by(slug: value)
        when "tasks" then Task.find_by(code: Codes.parse(value))
        end
      end

      def option_of(source, record)
        case source
        when "people" then option(record.slug, record.name, record.role.presence || record.slug)
        when "projects" then option(record.code, record.title, record.goal.title)
        when "deliverables" then option(record.code, record.title, record.project.title)
        when "areas" then option(record.slug, record.name, record.slug)
        when "tasks" then option(record.code, record.title, record.owner.name)
        end
      end

      def option(value, label, hint) = Option.new(value, label, hint)
  end
end
