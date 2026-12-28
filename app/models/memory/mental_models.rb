# Mental models (spec/05 §6, Brain 2's Fase 8): a living page per important subject, "onde estamos com X", that the
# memory server's LLM writes from the facts the memory bank holds about it. The dossier is their deterministic sibling,
# built at read time in every mode; mental models run in full mode only, as in Brain 2, and only once the owner turns
# them on (MemorySetup#mental_models), because every page the server writes spends his LLM key.
#
# The catalog is the Core's, from the records: every active goal (`mm-goal-1`) and project (`mm-proj-91`), and the
# people with the most links (`mm-pessoa-marina-demo`). Each model's question carries its record's state as the model
# computed it (status, progress), so the LLM never works it out, and its tags (`proj:PROJ-91`) bound what it reads to
# that record's memories. Sync creates what the catalog lacks on the server and deletes the `mm-` models it no longer
# names (a project that closed); a model Brain did not create is never touched. Refresh asks the server to write the
# pages again.
#
# Sync and refresh are owner acts (the owner in person or relayed; an agent alone is sent to the gate, an unattended run
# refused), like Brain 2's commands the owner ran, judged before anything is sent. They change only the server's derived
# pages, never a record; the setup that holds the owner's switch keeps their events (`memory_setup_mental_models_synced`,
# `_refreshed`, with the ids), and every call is listed in the egress register. A model's page is the LLM's text: a
# clue labelled `[memória]` with the date it was written, never a fact (Brain 2's R9.4).
class Memory::MentalModels
  PREFIX = "mm-"
  ID = /\Amm-[a-z0-9]+(?:-[a-z0-9]+)*\z/

  # Brain 2's: the six people with the most links.
  PEOPLE = 6

  # One model of the catalog: its id, what it is about (kind and code, or a person's slug), and what the provider keeps.
  Entry = Data.define(:id, :kind, :code, :name, :source_query, :tags) do
    def spec
      Brain::Extensions::MemoryProvider::MentalModelSpec.new(id:, name:, source_query:, tags:)
    end
  end

  # A model as listed: its catalog entry, or nil for one the catalog no longer names (the next sync deletes it), and what
  # the server holds of it, or nil when it does not hold it yet.
  Listed = Data.define(:id, :entry, :held) do
    def as_json(*)
      { "id" => id, "kind" => entry&.kind, "code" => entry&.code, "name" => held&.name || entry&.name, "label" => Memory::Reflection::LABEL,
        "in_catalog" => entry.present?, "held" => held.present?, "written" => held&.content.present?,
        "refreshed_at" => held&.refreshed_at&.utc&.iso8601, "refresh_failed" => held&.refresh_failed == true }
    end
  end

  # One model with its page.
  Shown = Data.define(:listed, :content) do
    def as_json(*)
      listed.as_json.merge("content" => content, "note" => I18n.t(content ? "memory.mental_models.note" : "memory.mental_models.unwritten"))
    end
  end

  def initialize(setup: MemorySetup.current, registry: Brain::Extensions.registry)
    @memory_setup = setup
    @registry = registry
  end

  # The model id of a catalog subject, so the dossier's readers (the JSON face and the screens, P5-07c) ask the server
  # for the same model the catalog names.
  def self.id_for(kind, subject)
    case kind
    when "person" then "#{PREFIX}pessoa-#{subject.slug}"
    when "goal", "project" then "#{PREFIX}#{subject.code.downcase}"
    end
  end

  # The tag a subject's memories carry (`proj:PROJ-91`, `pessoa:marina-demo`), the catalog's filter and the screens'
  # label for "Da memória": the one naming, as the model id is, so a screen never labels a subject the way the bank
  # does not know.
  def self.tag_for(kind, subject)
    case kind
    when "person" then "pessoa:#{subject.slug}"
    when "goal" then "goal:#{subject.code}"
    when "project" then "proj:#{subject.code}"
    end
  end

  # The catalog, from the records alone: no call to the server.
  def catalog
    goals = Goal.active.order(:id).map { plan_entry("goal", it) }
    projects = Project.active.order(:id).map { plan_entry("project", it) }

    goals + projects + people.map { person_entry(it) }
  end

  # The catalog's models and the `mm-` models the server holds, the catalog's first, in its order.
  def all
    held = held_models
    entries = catalog.index_by(&:id)

    (entries.keys | held.keys).map { Listed.new(id: it, entry: entries[it], held: held[it]) }
  end

  def find(id)
    id = id.to_s
    held = model_or_nil(ID.match?(id) ? on_server { provider.mental_model(id) } : nil)
    entry = catalog.find { it.id == id }

    if held.nil? && entry.nil?
      raise Brain::Error::NotFound, I18n.t("memory.mental_models.not_found", id: id.truncate(80))
    else
      Shown.new(listed: Listed.new(id:, entry:, held:), content: held&.content)
    end
  end

  # Creates the catalog's models the server lacks and deletes the `mm-` models outside it. Answers the ids created,
  # kept and removed, and the catalog's size. A server that fails partway still has the event of what it did.
  def sync
    refuse_change("mental_models_synced")

    entries = catalog
    held = held_models.keys
    created, kept, removed = [], [], []
    begin
      entries.each do |entry|
        if held.exclude?(entry.id) && on_server { provider.keep_mental_model(entry.spec) }
          created << entry.id
        else
          kept << entry.id
        end
      end
      (held - entries.map(&:id)).sort.each do |id|
        on_server { provider.forget_mental_model(id) }
        removed << id
      end
    rescue Brain::Error
      memory_setup.track_event :mental_models_synced, particulars: { created:, removed:, kept: kept.size, failed: true } if created.any? || removed.any?
      raise
    end

    memory_setup.track_event :mental_models_synced, particulars: { created:, removed:, kept: kept.size }
    { "created" => created, "kept" => kept, "removed" => removed, "catalog" => entries.size }
  end

  # Asks the server to write the pages of these models again, or of every `mm-` model it holds when none is named. A
  # model it does not hold is refused before any is asked. Answers the ids asked.
  def refresh(ids = [])
    refuse_change("mental_models_refreshed")

    held = held_models.keys
    ids = ids.presence&.uniq || held
    if (missing = ids.find { held.exclude?(it) })
      raise Brain::Error::NotFound, I18n.t("memory.mental_models.not_held", id: missing.to_s.truncate(80))
    end

    refreshed = []
    begin
      ids.each do |id|
        on_server { provider.refresh_mental_model(id) }
        refreshed << id
      end
    rescue Brain::Error
      memory_setup.track_event :mental_models_refreshed, particulars: { ids: refreshed, failed: true } if refreshed.any?
      raise
    end

    memory_setup.track_event :mental_models_refreshed, particulars: { ids: refreshed }
    refreshed
  end

  private
    attr_reader :memory_setup

    # The question is a prompt the memory server's LLM reads, so the stored title or name goes in only whole
    # (AgentText::Cleaning.whole): with words missing it could ask about another subject, so the subject's code or slug
    # stands for it. The model's own `name` is a label, kept as it is written.
    def plan_entry(kind, node)
      progress = node.progress.pct&.then { I18n.t("memory.record.progress", pct: it) } || I18n.t("memory.record.no_progress")

      Entry.new(id: self.class.id_for(kind, node), kind:, code: node.code, name: I18n.t("memory.mental_models.name", title: node.title),
        source_query: I18n.t("memory.mental_models.queries.plan", title: AgentText::Cleaning.whole(node.title) || node.code, status: node.status, progress:),
        tags: [ self.class.tag_for(kind, node) ])
    end

    def person_entry(person)
      Entry.new(id: self.class.id_for("person", person), kind: "person", code: person.slug, name: I18n.t("memory.mental_models.name", title: person.name),
        source_query: I18n.t("memory.mental_models.queries.person", name: AgentText::Cleaning.whole(person.name) || person.slug),
        tags: [ self.class.tag_for("person", person) ])
    end

    # The people with the most links (Brain 2's: owner, decided by, named): the tasks they own, the decisions they took,
    # the documents that name them. The owner is not a subject of his own memory, and a merged person is the other one.
    def people
      links = [ Task.group(:owner_id), Decider.group(:person_id), ArtifactPerson.group(:person_id) ]
        .map(&:count).reduce { |sum, counts| sum.merge(counts) { |_, a, b| a + b } }

      Person.where(id: links.keys, owner: false, merged_into_id: nil).to_a.sort_by { [ -links[it.id], it.slug ] }.first(PEOPLE)
    end

    # The `mm-` models the server holds, by id.
    def held_models
      Array(on_server { provider.mental_models }).select { model_or_nil(it) && ID.match?(it.id) }.index_by(&:id)
    end

    def model_or_nil(held)
      held if held.is_a?(Brain::Extensions::MemoryProvider::MentalModel)
    end

    def provider
      @provider ||= Memory.reflecting_provider(registry: @registry)
    end

    # The owner turns them on, and the owner asks: before anything is sent.
    def refuse_change(action)
      Autonomy::Policy.authorize("owner_act", action:)
      provider

      unless memory_setup.mental_models
        raise Brain::Error::Validation.new(I18n.t("memory.mental_models.off"), field: "mental_models")
      end
      raise Brain::Error::Validation.new(I18n.t("memory.withheld"), field: "mode") if Memory.withheld?
      raise Brain::Error::Validation.new(I18n.t("memory.untold"), field: "mode") if Memory.untold?
      raise Brain::Error::Validation.new(I18n.t("memory.another"), field: "mode") if Memory.of_another?
    end

    # A call to the server: one that does not answer, answers an error or is refused on the way is reported, and the
    # command says the server is unavailable, in PT-BR. Its egress row stays, as every call's.
    def on_server
      yield
    rescue Brain::Error
      raise
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { mental_models: true })
      raise Brain::Error::Validation.new(I18n.t("memory.mental_models.unavailable"), field: "memory")
    end
end
