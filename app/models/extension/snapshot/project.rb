# A project as its page has it (Project::Page): how far it has come, its deliverables, its open tasks, the decisions in force and the wins.
class Extension::Snapshot::Project < Extension::Snapshot
  def self.offered = ::Project.includes(:goal).sort_by { Codes.split(it.code) }.map { [ "#{it.code} · #{it.title}", it.code ] }

  def initialize(code)
    super()
    @project = ::Project.find_by!(code:)
    @subject = @project.code
  end

  def sections
    named(@project)
    [ [ :standing, list(status: status(@project.status), progress: @project.progress.label, health: @project.health.label, goal: named(@project.goal)) ],
      [ :deliverables, table(%i[ deliverable state due weight ], @project.plan_deliverables) { [ named(it), status(it.state), due(it.due_on), it.weight ] } ],
      [ :tasks, tasks(@project.tasks.active.where.not(list: "watching").includes(:owner).order(:code)), unwatched ],
      [ :decisions, decisions(@project.decisions.includes(:superseded_by).order(decided_on: :desc, code: :desc).reject(&:superseded?)) ],
      [ :wins, wins(told(@project.wins_in_project.order(delivered_on: :desc, code: :desc).to_a)), unwatched ] ]
  end

  private
    def named_after = { title: @project.title }
end
