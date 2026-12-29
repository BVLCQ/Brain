# A person as their page has them (Person::Page): what they owe the owner, what he owes them, the decisions made together and the projects.
# No e-mail and nothing of who they are is in it: it is a file somebody may be sent.
class Extension::Snapshot::Person < Extension::Snapshot
  # He types the name (Form::Options).
  def self.offered = nil

  def initialize(slug)
    super()
    @person = ::Person.find_by!(slug:).survivor
    @subject = @person.slug
  end

  def sections
    row = ::Person::Page.new(@person).row
    [ [ :owes, tasks(open_tasks(row.owes_me)), unwatched ],
      [ :owed, tasks(open_tasks(row.i_owe)), unwatched ],
      [ :decisions, decisions(Decision.where(code: row.decisions).order(decided_on: :desc, code: :desc)) ],
      [ :projects, table(%i[ project status progress ], ::Project.where(code: row.projects).order(:code)) { [ named(it), status(it.status), it.progress.label ] } ] ]
  end

  private
    def named_after = { name: @person.name }

    def open_tasks(codes) = Task.where(code: codes).where.not(list: "watching").includes(:owner).order(:code)
end
