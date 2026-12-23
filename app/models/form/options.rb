# What a combobox offers (people, projects, deliverables, areas, and the open tasks a blocker names; ui-style.md §6),
# asked of the server as the owner types so the aliases and the folding are the model's own, never matched in JavaScript.
# A person is found by any name they answer to (Person.candidates_for), the rest by the words of their code and title.
class Form::Options
  Option = Data.define(:value, :label, :hint)

  # `processes` is the `processes` extension's records, through the public export (spec/11 §5.2), offered only while
  # the extension is on: what an opportunity links its improving process by (P3-11b). `originals` are the owner's
  # originals still in the inbox or processed (P3-11c): what Arquivos › Ligar picks a document from.
  SOURCES = %w[ people projects deliverables areas tasks goals processes originals ].freeze
  LIMIT = 8
  # How many of the newest originals the Ligar picker reads on a keystroke; the rest are found by their code.
  PICKER_ROWS = 200

  # An address the owner pastes in place of an original: a page's, or a Drive id on its own, long enough (theirs have 25
  # characters or more) that no file's name he was searching for reads as one.
  ADDRESS = %r{\Ahttps?://[[:graph:]]+\z}i
  DRIVE_ID = /\A[A-Za-z0-9_-]{25,}\z/

  # One original as the picker offers it: its code, its file's name, and where it stands.
  OriginalRow = Data.define(:code, :title, :kind, :status)

  class << self
    def search(source, query, project: nil)
      source = checked(source)
      address = query.to_s.strip
      query = query.to_s.truncate(100, omission: "")

      case source
      when "people" then people(query)
      when "projects" then matching(Project.includes(:goal).order(:id), query) { option(it.code, it.title, it.goal.title) }
      when "deliverables" then deliverables(query, project)
      when "areas" then matching(Area.order(:slug), query) { option(it.slug, it.name, it.slug) }
      when "tasks" then matching(Task.active.includes(:owner).order(:code), query) { option_of("tasks", it) }
      when "goals" then matching(Goal.order(:id), query) { option(it.code, it.title, it.horizon_on&.iso8601) }
      when "processes" then matching(exported_processes, query) { option(it["code"], it["title"], it["area_slug"]) }
      when "originals" then originals(query).presence || [ address_option(address) ].compact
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

    # The `processes` extension's exported records, active ones first; empty while it is off (spec/11 §5.2).
    def exported_processes
      records = Brain::Extensions.records("processes.process")
      records.select { it["status"] == "ativo" } + records.reject { it["status"] == "ativo" }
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
        when "goals" then Goal.find_by(code: Codes.parse(value))
        when "processes" then exported_processes.find { it["code"] == (Codes.parse(value) || value) }
        when "originals" then ::Original.includes(file_attachment: :blob).find_by(code: Codes.parse(value) || value)&.then { original_row(it) }
        end
      end

      def option_of(source, record)
        case source
        when "people" then option(record.slug, record.name, record.role.presence || record.slug)
        when "projects" then option(record.code, record.title, record.goal.title)
        when "deliverables" then option(record.code, record.title, record.project.title)
        when "areas" then option(record.slug, record.name, record.slug)
        when "tasks" then option(record.code, record.title, record.owner.name)
        when "goals" then option(record.code, record.title, record.horizon_on&.iso8601)
        when "processes" then option(record["code"], record["title"], record["area_slug"])
        when "originals" then option(record.code, record.title, "#{I18n.t(record.kind, scope: "documents.kinds")} · #{I18n.t(record.status, scope: "documents.statuses")}")
        end
      end

      # The originals the picker offers (P3-11c): the inbox's and the processed ones, the newest capture first, each
      # with its file's name — a descartado is no document to link. The list is bounded to the newest PICKER_ROWS, so a
      # keystroke never reads the whole table; an older original is still found by its code, typed or pasted whole.
      def originals(query)
        offered = ::Original.where(status: %w[ inbox processed ]).includes(file_attachment: :blob)
        code = Codes.parse(query)
        rows = code ? offered.where(code:) : offered.order(captured_at: :desc, id: :desc).limit(PICKER_ROWS)

        matching(rows.map { original_row(it) }, code || query) { option_of("originals", it) }
      end

      # The address the owner pasted, offered as it is when no original answers to it: what Ligar takes besides an
      # original, and the only thing it can watch (a Drive document). One longer than a link holds is not offered cut.
      def address_option(text)
        if text.bytesize <= DocLink::REF_MAX && (ADDRESS.match?(text) || DRIVE_ID.match?(text))
          option(text, text, I18n.t("form_options.show.address"))
        end
      end

      def original_row(original)
        OriginalRow.new(code: original.code, title: original.file.filename.to_s, kind: original.kind, status: original.status)
      end

      def option(value, label, hint) = Option.new(value, label, hint)
  end
end
