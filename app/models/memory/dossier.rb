# The dossier, "onde estamos com X" (spec/05 §6, Brain 2's dossier.py): built when it is read, from citable sources,
# never precomputed. Three layers, each with its source:
#
# 1. the record: a person's card and open tasks, a decision's, or a goal's or project's state and progress;
# 2. the decisions and wins linked to it, each with its code;
# 3. the best excerpts the memory bank holds of the documents linked to it (the originals, decisions and wins the
#    records tie to it), labelled from their records, only while memory is on.
#
# It is Core and works in every mode: with memory off, or its server down, the first two layers stand alone, and the
# dossier says so. A reference that names no record and no person is "não consta", never a guess.
class Memory::Dossier
  # The most decisions, wins, open tasks and excerpts each layer lists (Brain 2's).
  RECORDS = 6
  OPEN_TASKS = 5
  EXCERPTS = 5

  # A deadline of its own for the excerpts, as a recall leg has (Memory::Router::DEADLINES).
  DEADLINE = Memory::Router::DEADLINES.fetch("memory")

  Item = Data.define(:code, :title, :on, :detail, :status) do
    def as_json(*) = { "code" => code, "title" => title, "on" => on&.iso8601, "detail" => detail, "status" => status }
  end

  attr_reader :kind, :record, :decisions, :wins, :open_tasks, :excerpts, :memory

  def initialize(reference, registry: Brain::Extensions.registry)
    @registry = registry
    @kind, @record = resolve(reference.to_s)
    @decisions, @wins = linked
    @open_tasks = kind == "person" ? open_tasks_of(record) : []
    @excerpts, @memory = memory_excerpts
  end

  def code
    kind == "person" ? record.slug : record.code
  end

  def as_json(*)
    { "kind" => kind, "code" => code, "card" => card, "open_tasks" => open_tasks.map(&:as_json), "decisions" => decisions.map(&:as_json),
      "wins" => wins.map(&:as_json), "excerpts" => excerpts.map(&:as_json), "memory" => memory }
  end

  # The record's own layer, every field from the database.
  def card
    case kind
    when "person"
      { "slug" => record.slug, "name" => record.name, "role" => record.role, "relation" => record.relation }
    when "decision"
      { "code" => record.code, "title" => record.title, "on" => record.decided_on.iso8601, "status" => record.status,
        "project" => record.project&.code, "decided_by" => record.decided_by.map(&:slug), "context" => record.context,
        "rationale" => record.rationale, "superseded_by" => record.superseded_by&.code, "supersedes" => record.supersedes.map(&:code),
        "prov" => record.prov, "source" => record.source }
    else
      { "code" => record.code, "title" => record.title, "status" => record.status, "progress" => record.progress.pct,
        "goal" => (record.goal.code if kind == "project") }
    end
  end

  private
    def resolve(reference)
      code = Codes.parse(reference)
      prefix = code && Codes.split(code).first

      case prefix
      when "GOAL" then [ "goal", Goal.find_by(code:) || not_found(reference) ]
      when "PROJ" then [ "project", Project.find_by(code:) || not_found(reference) ]
      when "DEC" then [ "decision", Decision.find_by(code:) || not_found(reference) ]
      else
        [ "person", person(reference) ]
      end
    end

    def person(reference)
      Person.resolve(reference)
    rescue Brain::Error::NotFound
      not_found(reference)
    end

    def not_found(reference)
      raise Brain::Error::NotFound, I18n.t("memory.dossier.not_found", reference: reference.truncate(80))
    end

    # The decisions and wins of the record's scope, the newest first.
    def linked
      decisions, wins = case kind
      when "person"
        [ Decision.joins(:deciders).where(deciders: { person_id: record.id }), wins_where(tasks: Task.where(owner: record)) ]
      when "decision"
        chain = [ record.superseded_by_id, *record.supersedes.ids ].compact
        scope = Decision.where(id: chain)
        scope = scope.or(Decision.where(project_id: record.project_id)) if record.project_id
        [ scope.where.not(id: record.id), record.project ? wins_where(projects: Project.where(id: record.project_id)) : Win.none ]
      else
        projects = kind == "goal" ? record.projects : Project.where(id: record.id)
        [ Decision.where(project: projects), wins_where(projects:) ]
      end

      [ decisions.distinct.includes(:superseded_by).order(decided_on: :desc, id: :desc).limit(RECORDS).map { decision_item(it) },
        wins.order(delivered_on: :desc, id: :desc).limit(RECORDS).map { win_item(it) } ]
    end

    def wins_where(tasks: nil, projects: nil)
      if tasks
        Win.where(ref: tasks)
      else
        Win.where(ref: projects).or(Win.where(ref: Task.where(project: projects))).or(Win.where(ref: Deliverable.where(project: projects)))
      end
    end

    def decision_item(decision)
      Item.new(code: decision.code, title: decision.title, on: decision.decided_on, detail: decision.rationale, status: decision.status)
    end

    def win_item(win)
      Item.new(code: win.code, title: win.title, on: win.delivered_on, detail: win.result, status: nil)
    end

    # The overdue first (Brain 2's), then by due date, those with none last.
    def open_tasks_of(person)
      tasks = Task.active.where(owner: person).to_a.sort_by { [ it.days_late.positive? ? 0 : 1, it.due_on ? 0 : 1, it.due_on.to_s, it.id ] }
      tasks.first(OPEN_TASKS).map do |task|
        Item.new(code: task.code, title: task.title, on: task.due_on, detail: nil, status: task.days_late.positive? ? "atrasada" : task.status)
      end
    end

    # The memory bank's excerpts of the documents the records tie to the record, asked by its name within the deadline,
    # cut at the router's abstention threshold before they are matched to the linked documents.
    def memory_excerpts
      provider = Memory.provider(registry: @registry)
      return [ [], "off" ] unless provider

      linked = linked_codes
      found = Brain::Extensions.deadline(DEADLINE) do
        Array(provider.attributes[:provider].constantize.recall(name, bank: "memory", limit: Memory::Router::FETCH))
      end
      found = found.select { it.is_a?(Brain::Extensions::MemoryProvider::Recollection) && it.bank == "memory" && it.excerpt.is_a?(String) }
      found = Memory::Router.abstained(found).select { linked.include?(Codes.parse(it.code)) }
      sources = Memory::Source.find(found.map(&:code))

      excerpts = found.uniq(&:code).filter_map do |recollection|
        if (source = sources[Codes.parse(recollection.code)])
          Memory::Recall::Part.new(leg: "memory", code: source.code, label: "[#{source.prov}]", excerpt: recollection.excerpt.truncate(Memory::Router::EXCERPT_MAX), on: source.on)
        end
      end
      [ excerpts.first(EXCERPTS), excerpts.any? ? "answered" : "empty" ]
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { extension: provider&.extension, dossier: kind })
      [ [], "unavailable" ]
    end

    def name
      kind == "person" ? record.name : record.title
    end

    # The codes of the documents Memory::Corpus sends that the records tie to the record: the originals whose artifact
    # names the person or the project, and the decisions and wins of its layer.
    def linked_codes
      artifacts = Artifact.joins(:original).where.not(originals: { status: "descartado" }).includes(:original)
      artifacts =
        case kind
        when "person" then artifacts.joins(:artifact_people).where(artifact_people: { person_id: record.id })
        when "decision" then record.project ? artifacts.select { it.project_codes.include?(record.project.code) } : []
        else
          codes = kind == "goal" ? record.projects.pluck(:code) : [ record.code ]
          artifacts.select { (it.project_codes & codes).any? }
        end

      (artifacts.map { it.original.code } + decisions.map(&:code) + wins.map(&:code) + (kind == "decision" ? [ record.code ] : [])).to_set
    end
end
