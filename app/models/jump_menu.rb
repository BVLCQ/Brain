# What the jump menu finds (⌘K, E-04; the owner's pick B of `jump`): one list, ranked like Brain 2's search. A code in
# any accepted form, legacy ones included (`A-0901`, `G91`; C-04), opens its record first; then the records and the
# screens whose title has what was typed; then the records that have it only in their text. Each result says why it is
# there. With nothing typed, the screens, in the sidebar's order. The actions extensions register come last (P2-12).
#
# An extension's records are found while it is on, by code and by title, at its page's address: by title after the
# screens, at most EXTENSION_RECORDS of each record type. While it is off they leave the list (O-05): only an exact
# code still answers, read from its table by name, with a result that opens the page saying the area is off, with Ligar.
#
#   JumpMenu.new("a-901").results.first   # => #<data Result kind: :task, code: "TASK-0901", path: "/tarefas/TASK-0901", reason: :exact_code …>
class JumpMenu
  Result = Data.define(:kind, :code, :title, :path, :reason)

  LIMIT = 20

  # The most title matches of one extension record type, so no extension fills the list.
  EXTENSION_RECORDS = 5

  # The rows read at a time while looking for them.
  EXTENSION_BATCH = 50

  # Each record's kind and the nav entry (lib/nav.rb) whose area it lives in: a record's page is /<area>/<code>
  # (spec/04 §4).
  KINDS = {
    "Task" => [ :task, "tarefas" ], "Proposal" => [ :proposal, "revisao" ], "Question" => [ :question, "revisao" ],
    "Goal" => [ :goal, "planejamento" ], "Project" => [ :project, "planejamento" ],
    "Deliverable" => [ :deliverable, "planejamento" ], "Original" => [ :document, "documentos" ],
    "Artifact" => [ :document, "documentos" ], "Person" => [ :person, "pessoas" ], "Decision" => [ :decision, "decisoes" ],
    "Win" => [ :win, "conquistas" ]
  }.freeze

  def initialize(query)
    @query = query.to_s
    @search = Search::Query.new(@query, limit: LIMIT)
  end

  def results
    @results ||= if Folding.fold(@query).empty?
      [ *pages.map { page_result(it) }, ask, *actions ]
    else
      [ *exact_code, *by_title, *pages_by_title, *extension_records_by_title, *by_text ].uniq(&:path).first([ LIMIT - actions.size - 1, 0 ].max) + [ ask ] + actions
    end
  end

  # Why a record he looks for may be missing from the list by a fault of Brain's (Search::Query#doubt).
  delegate :doubt, :failed?, to: :@search

  private
    def pages
      @pages ||= of_extensions(Nav::CORE) { Nav.entries }
    end

    # What the extensions add; when their table cannot be read (Shell), the Core's alone.
    def of_extensions(otherwise = [])
      yield
    rescue ActiveRecord::StatementInvalid => error
      Rails.error.report(error, handled: true)
      otherwise
    end

    def page_result(entry, reason: nil)
      Result.new(kind: :page, code: nil, title: I18n.t(entry.label), path: entry.path, reason:)
    end

    # The ⌘K actions the extensions that are on register (spec/11 §3), last in the list (pick B of `jump`): with
    # nothing typed all of them, otherwise those whose label has what was typed.
    def actions
      typed = Folding.fold(@query)

      @actions ||= of_extensions { Brain::Extensions.slots(:jump_action) }.filter_map do |action|
        title = I18n.t(action.attributes[:label])
        if typed.empty? || Folding.fold(title).include?(typed)
          Result.new(kind: :action, code: nil, title:, path: action.attributes[:path], reason: (:title unless typed.empty?))
        end
      end
    end

    # Perguntar ao Brain (O-02): the Core's own action, after the records and screens and before the extensions' actions, which opens the /ask panel over the page with
    # what was typed as the question. The text stays in the page: the address carries none of it.
    def ask
      typed = @query.squish
      title = typed.empty? ? I18n.t("jump_menu.ask") : I18n.t("jump_menu.ask_with", question: typed.truncate(80, omission: "…"))
      Result.new(kind: :ask, code: nil, title:, path: Rails.application.routes.url_helpers.new_conversation_path, reason: nil)
    end

    def exact_code
      if (code = Codes.parse(@query)) && (record = coded(code))
        [ record_result(record, :exact_code) ]
      elsif (result = code ? extension_record(code) : former_record)
        [ result ]
      else
        []
      end
    end

    # An extension's record by its exact code, on or off: off, it says only that its area is off (O-05), read from its
    # table by name, as nothing of the extension runs then (spec/11 §3).
    def extension_record(code, type = extension_record_type(Codes.split(code).first))
      if type && (path = record_path(type, code))
        if Brain::Extensions.on?(type.extension)
          title = extension_title(type, code)
          Result.new(kind: :record, code:, title:, path:, reason: :exact_code) if title
        elsif Extension::RecordTable.new(type).holds?(code)
          Result.new(kind: :area_off, code:, title: Brain::Extensions.registry.shown_title(type.extension), path:, reason: :area_off)
        end
      end
    end

    # Nil when there is no such record. One whose title asked for a change is there, by its code alone: one extension never breaks ⌘K.
    def extension_title(type, code)
      Brain::Extensions.asking(type.extension) { type.attributes[:model].constantize.find_by(code:)&.then { it.try(:title).to_s } }
    rescue Brain::Extensions::ChangeRefused => error
      Rails.error.report(error, handled: true, context: { extension: type.extension, code: })
      ""
    end

    # A package's record whose code begins as its type's codes began in another version (P7-06c): the letters are nobody's now.
    def former_record
      code, extension, kind = ExtensionRecord.where(code: @query.strip.upcase).pick(:code, :extension, :record_type)
      type = Brain::Extensions.registry.entries(:record_type).find { it.extension == extension && it.key == kind && it.declared? } if code
      extension_record(code, type) if type
    end

    def extension_record_type(sequence)
      Brain::Extensions.registry.record_type_with_prefix(sequence)
    end

    # An extension's record lives at `<its page>/<code>` (spec/11 §3), on its first page, when that page is of its type.
    def record_path(type, code)
      if (page = Brain::Extensions.registry.entries(:page).find { it.extension == type.extension }) && ExtensionPage.new(page, nil).shows?(type)
        "#{page.attributes[:path]}/#{code}"
      end
    end

    # The records of the extensions that are on whose title has every term, at their page's address: the first
    # EXTENSION_RECORDS of each record type, in code order.
    def extension_records_by_title
      return [] if @search.terms.empty?

      of_extensions { Brain::Extensions.registry.entries(:record_type).select { Brain::Extensions.on?(it.extension) } }.flat_map do |type|
        model = type.attributes[:model].constantize
        next [] unless model.column_names.include?("title") && record_path(type, "")

        titled(model).map { |code, title| Result.new(kind: :record, code:, title:, path: record_path(type, code), reason: :title) }
      end
    end

    # The codes and titles with every term, a batch at a time until there are enough. SQL keeps the candidates: a title
    # in printable ASCII only when it has every term (LIKE ignores ASCII case, as the fold does), any other title
    # always, since its accents fold away (`Pão` has "pao"); the fold then decides, as for the Core's records.
    def titled(model)
      column = model.arel_table[:title]
      with_terms = @search.terms.map { column.matches("%#{model.sanitize_sql_like(it)}%", "\\") }.reduce(:and)
      scope = model.where("title GLOB ?", "*[^ -~]*").or(model.where(with_terms)).order(:code)
      found, after = [], nil

      loop do
        rows = (after ? scope.where(model.arel_table[:code].gt(after)) : scope).limit(EXTENSION_BATCH).pluck(:code, :title)
        found.concat(rows.select { |_code, title| has_terms?(title) })
        break if rows.size < EXTENSION_BATCH || found.size >= EXTENSION_RECORDS

        after = rows.last.first
      end

      found.first(EXTENSION_RECORDS)
    end

    def coded(code)
      sequence, = Codes.split(code)
      model_of(sequence)&.find_by(code:)
    end

    def model_of(sequence)
      case sequence
      when Codes::DELIVERABLE_SEQUENCE then Deliverable
      else { "TASK" => Task, "DEC" => Decision, "WIN" => Win, "PROP" => Proposal, "ASK" => Question, "SRC" => Original,
        "GOAL" => Goal, "PROJ" => Project }[sequence]
      end
    end

    # The search's records with every term in the title rank above those with them only in the text.
    def by_title
      found.select { in_title?(it) }.map { record_result(it, :title) }
    end

    def by_text
      found.reject { in_title?(it) }.map { record_result(it, :text) }
    end

    # A merged person is found as the person who absorbed them, whose aliases now carry their names (P3-10).
    def found
      @found ||= @search.records.select { KINDS.key?(it.class.name) && !(it.is_a?(Person) && it.merged_into_id) }.tap { load_documents(it) }
    end

    # What a document's code and title are read from, for all of them at once.
    def load_documents(records)
      { Original => [ :artifact, file_attachment: :blob ], Artifact => :original }.each do |kind, associations|
        ActiveRecord::Associations::Preloader.new(records: records.grep(kind), associations:).call
      end
    end

    def in_title?(record)
      has_terms?(title_of(record))
    end

    def has_terms?(title)
      folded = Folding.fold(title)
      @search.terms.all? { folded.include?(it.downcase) }
    end

    def pages_by_title
      typed = Folding.fold(@query)
      pages.select { Folding.fold(I18n.t(it.label)).include?(typed) }.map { page_result(it, reason: :title) }
    end

    def record_result(record, reason)
      kind, area = KINDS.fetch(record.class.name)
      code = code_of(record)

      Result.new(kind:, code:, title: title_of(record), path: "#{Nav.core_path(area)}/#{code || record.to_param}", reason:)
    end

    # An artifact is one document with its original (E-17), under the original's code; a person has a slug, not a code.
    def code_of(record)
      case record
      when Artifact then record.original.code
      when Person then nil
      else record.code
      end
    end

    def title_of(record)
      case record
      when Proposal then record.summary
      when Question then record.text
      when Original then record.artifact&.title || record.file.filename.to_s
      when Person then record.name
      else record.title
      end
    end
end
