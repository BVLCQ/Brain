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
      Person.where(merged_into_id: nil).includes(:aliases).order(:id)
    end

    def row_of(person)
      cited = artifacts_citing[person.id] || []
      last = cited.find { it.kind == "reuniao" } || cited.first

      Row.new(id: person.slug, name: person.name, aliases: person.aliases.map(&:name), role: person.role, relation: person.relation,
        email: person.email, is_owner: person.owner?,
        last_interaction: last && { date: last.occurred_on, title: last.title, artifact: last.original.code },
        owes_me: person.owner? ? [] : open_tasks.select { it.owner_id == person.id }.map(&:code),
        i_owe: open_tasks.select { it.owner.owner? && it.involvements.any? { |involvement| involvement.person_id == person.id } }.map(&:code),
        decisions: decisions.select { it.deciders.any? { |decider| decider.person_id == person.id } }.map(&:code),
        artifacts: cited.first(ARTIFACTS_SHOWN).map { it.original.code }, projects: projects_of(person, cited), mentions: cited.size)
    end

    # Every project the person has a task in (owning it or involved), decided in, or is cited by a document of.
    def projects_of(person, cited)
      in_tasks = tasks.select { it.project && (it.owner_id == person.id || it.involvements.any? { |involvement| involvement.person_id == person.id }) }
      in_decisions = decisions.select { it.project && it.deciders.any? { |decider| decider.person_id == person.id } }

      (in_tasks.map { it.project.code } + in_decisions.map { it.project.code } + cited.flat_map(&:project_codes)).uniq.sort
    end

    def artifacts_citing
      @artifacts_citing ||= Artifact.includes(:original, :artifact_people).order(occurred_on: :desc, id: :asc).each_with_object({}) do |artifact, cited|
        artifact.artifact_people.map(&:person_id).uniq.each { (cited[it] ||= []) << artifact }
      end
    end

    def tasks
      @tasks ||= Task.includes(:owner, :involvements, :project).order(:code).to_a
    end

    def open_tasks
      @open_tasks ||= tasks.select(&:open?)
    end

    def decisions
      @decisions ||= Decision.includes(:deciders, :project).order(decided_on: :desc, code: :desc).to_a
    end
end
