# Pessoas (K-03; Brain 2's model._people): everyone the owner works with, the person last met first, and for each one
# what they owe the owner (every open task they own, the watched ones included, as Brain 2 counts them; never the
# owner's own), what he owes them (his open tasks that involve them), the decisions they made, up to 25 documents that
# cite them, their projects and the last interaction: the latest meeting, or else the latest document. Keys are
# Brain 2's; documents are named by their original's code.
class People
  ARTIFACTS_SHOWN = 25

  # The groups Pessoas lists everyone in (the owner's pick C of `pessoas`), each with the relations it takes, as their
  # folded words begin; any other relation is in `others`.
  GROUPS = { partners: /\Asoci/, team: /\A(equipe|par)\b/, suppliers: /\Afornecedor/ }.freeze

  Row = Data.define(:id, :name, :aliases, :role, :relation, :email, :is_owner, :last_interaction, :owes_me, :i_owe, :decisions, :artifacts,
    :projects, :mentions)
  Group = Data.define(:key, :rows)
  Doubt = Data.define(:name, :people)

  # Everyone, or one person alone (`only`), whose row then costs what is theirs and not what everyone has.
  def initialize(only: nil)
    @only = only
  end

  def rows
    @rows ||= people.map { row_of(it) }.each_with_index
      .sort_by { |row, index| [ -(row.last_interaction&.dig(:date)&.jd || 0), -row.mentions, index ] }.map(&:first)
  end

  def find(slug)
    rows.find { it.id == slug } || raise(ActiveRecord::RecordNotFound, "no person #{slug}")
  end

  # Everyone but the owner, by the group of their relation, in GROUPS' order and `others` last; in each group whoever
  # owes the owner the most comes first, and among equals the person last met.
  def groups
    grouped = rows.reject(&:is_owner).group_by { group_of(it.relation) }

    [ *GROUPS.keys, :others ].filter_map do |key|
      if (members = grouped[key])
        Group.new(key:, rows: members.each_with_index.sort_by { |row, index| [ -row.owes_me.size, index ] }.map(&:first))
      end
    end
  end

  # The identities in doubt (Brain 2's people.alias_collisions): a name, slug, alias or e-mail that folds the same for
  # more than one person, so resolving it asks which one instead of guessing. Each with the people it names, by name.
  def in_doubt
    named = rows.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |row, names|
      [ row.name, row.id, *row.aliases, row.email ].compact_blank.each { names[Folding.fold(it)] << [ it, row ] }
    end

    named.filter_map do |_, uses|
      people = uses.map(&:last).uniq(&:id)
      Doubt.new(name: uses.first.first, people:) if people.size > 1
    end.sort_by { Folding.fold(it.name) }
  end

  private
    def group_of(relation)
      folded = Folding.fold(relation.to_s)
      GROUPS.find { |_, pattern| pattern.match?(folded) }&.first || :others
    end

    def people
      @people ||= Person.where(merged_into_id: nil, **@only ? { id: @only } : {}).includes(:aliases).order(:id).to_a
    end

    def row_of(person)
      Row.new(id: person.slug, name: person.name, aliases: person.aliases.map(&:name), role: person.role, relation: person.relation,
        email: person.email, is_owner: person.owner?, last_interaction: last_interactions[person.id],
        owes_me: person.owner? ? [] : owing.fetch(person.id, []), i_owe: involving.fetch(person.id, []),
        decisions: decided.fetch(person.id, []), artifacts: cited.fetch(person.id, []), projects: projects.fetch(person.id, []).sort,
        mentions: mentions.fetch(person.id, 0))
    end

    # The codes of the open tasks each person owns.
    def owing
      @owing ||= by_person Task.active.where(owner_id: people).order(:code).pluck(:owner_id, :code)
    end

    # The codes of the owner's open tasks that involve each person.
    def involving
      @involving ||= by_person involvements.merge(Task.active).where(tasks: { owner_id: Person.where(owner: true) }).order("tasks.code").pluck(:person_id, "tasks.code")
    end

    def decided
      @decided ||= by_person deciders.order("decisions.decided_on DESC, decisions.code DESC").pluck(:person_id, "decisions.code")
    end

    # The documents that cite each person, the newest first: the last ones' codes, how many there are, and the one that says when
    # they last met, a meeting before any other. SQLite ranks them, so what comes back is what the row holds.
    def cited
      @cited ||= by_person ranked("artifacts.occurred_on DESC, artifacts.id").where(place: ..ARTIFACTS_SHOWN).order(:place).pluck(:person_id, :code)
    end

    def last_interactions
      @last_interactions ||= ranked("artifacts.kind = 'reuniao' DESC, artifacts.occurred_on DESC, artifacts.id").where(place: 1)
        .pluck(:person_id, :occurred_on, :title, :code).to_h { |person, date, title, artifact| [ person, { date:, title:, artifact: } ] }
    end

    def mentions
      @mentions ||= citations.group(:person_id).count
    end

    def ranked(order)
      ArtifactPerson.from(citations.joins(artifact: :original).select("artifact_people.person_id", "artifacts.occurred_on", "artifacts.title", "originals.code",
        "ROW_NUMBER() OVER (PARTITION BY artifact_people.person_id ORDER BY #{order}) AS place"), :artifact_people)
    end

    # Every project a person has a task in (owning it or involved), decided in, or is cited by a document of.
    def projects
      @projects ||= [
        Task.where(owner_id: people).joins(:project).distinct.pluck(:owner_id, "projects.code"),
        involvements.joins(task: :project).distinct.pluck(:person_id, "projects.code"),
        deciders.joins(decision: :project).distinct.pluck(:person_id, "projects.code"),
        citations.joins(:artifact).joins("JOIN json_each(artifacts.project_codes) AS cited").distinct.pluck(:person_id, Arel.sql("cited.value"))
      ].reduce(:|).then { by_person(it) }
    end

    def involvements = Involvement.where(person_id: people).joins(:task)
    def deciders = Decider.where(person_id: people).joins(:decision)
    def citations = ArtifactPerson.where(person_id: people)

    def by_person(pairs)
      pairs.group_by(&:first).transform_values { it.map(&:last) }
    end
end
