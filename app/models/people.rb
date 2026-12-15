# Pessoas (K-03; Brain 2's model._people): everyone the owner works with, the person last met first, and for each one
# what they owe the owner (every open task they own, the watched ones included, as Brain 2 counts them; never the
# owner's own), what he owes them (his open tasks that involve them), the decisions they made, up to 25 documents that
# cite them, their projects and the last interaction: the latest meeting, or else the latest document. Keys are
# Brain 2's; documents are named by their original's code.
class People
  ARTIFACTS_SHOWN = 25

  Row = Data.define(:id, :name, :aliases, :role, :relation, :email, :is_owner, :last_interaction, :owes_me, :i_owe, :decisions, :artifacts,
    :projects, :mentions)

  def rows
    @rows ||= people.map { row_of(it) }.each_with_index
      .sort_by { |row, index| [ -(row.last_interaction&.dig(:date)&.jd || 0), -row.mentions, index ] }.map(&:first)
  end

  def find(slug)
    rows.find { it.id == slug } || raise(ActiveRecord::RecordNotFound, "no person #{slug}")
  end

  private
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
