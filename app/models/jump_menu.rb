# What the jump menu finds (⌘K, E-04; the owner's pick B of `jump`): one list, ranked like Brain 2's search. A code in
# any accepted form, legacy ones included (`A-0901`, `G91`; C-04), opens its record first; then the records and the
# screens whose title has what was typed; then the records that have it only in their text. Each result says why it is
# there. With nothing typed, the screens, in the sidebar's order. The actions extensions register come last (P2-12).
#
#   JumpMenu.new("a-901").results.first   # => #<data Result kind: :task, code: "TASK-0901", path: "/tarefas/TASK-0901", reason: :exact_code …>
class JumpMenu
  Result = Data.define(:kind, :code, :title, :path, :reason)

  LIMIT = 20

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
      [ *pages.map { page_result(it) }, *actions ]
    else
      [ *exact_code, *by_title, *pages_by_title, *by_text ].uniq(&:path).first([ LIMIT - actions.size, 0 ].max) + actions
    end
  end

  private
    def pages
      @pages ||= Nav.entries
    end

    def page_result(entry, reason: nil)
      Result.new(kind: :page, code: nil, title: I18n.t(entry.label), path: entry.path, reason:)
    end

    # The ⌘K actions the extensions that are on register (spec/11 §3), last in the list (pick B of `jump`): with
    # nothing typed all of them, otherwise those whose label has what was typed.
    def actions
      typed = Folding.fold(@query)

      @actions ||= Brain::Extensions.slots(:jump_action).filter_map do |action|
        title = I18n.t(action.attributes[:label])
        if typed.empty? || Folding.fold(title).include?(typed)
          Result.new(kind: :action, code: nil, title:, path: action.attributes[:path], reason: (:title unless typed.empty?))
        end
      end
    end

    def exact_code
      if (code = Codes.parse(@query)) && (record = coded(code))
        [ record_result(record, :exact_code) ]
      else
        []
      end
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

    def found
      @found ||= @search.records.select { KINDS.key?(it.class.name) }
    end

    def in_title?(record)
      title = Folding.fold(title_of(record))
      @search.terms.all? { title.include?(it.downcase) }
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
