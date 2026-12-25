# What a goal's export says (J-03, C-09; the Core's first kind of export, spec/06 §4), for a reader without Brain: how far
# it has come, its projects and deliverables, the decisions in force and the wins, every number computed (K-01).
#
# It holds facts only. The agent's open proposals are on none of these records, so no draft is in it; and a win of a task
# he only watches is left out, as the tasks themselves are.
class Goal::Report
  delegate :goal, :projects, to: :@page

  def initialize(goal)
    @page = Goal::Page.new(goal)
  end

  def document
    Export::Document.new(title: goal.title, exported_on: Current.today, intro: goal.why,
      sections: [ progress, plan, decided, won ], sources: sources)
  end

  private
    def progress
      section :progress, list({ status: status(goal.status), progress: @page.progress.label,
        horizon: goal.horizon_on ? day(goal.horizon_on) : I18n.t("exports.goal.no_horizon") })
    end

    def plan
      section :plan,
        table(%i[ project status progress ], projects.map { [ it.title, status(it.status), it.progress.label ] }, empty: :no_projects),
        table(%i[ deliverable project state due weight ], deliverables, empty: :no_deliverables, filter: :state)
    end

    def deliverables
      projects.flat_map do |project|
        project.deliverables.map { [ it.title, project.title, status(it.status), it.due ? day(it.due) : I18n.t("exports.goal.no_due"), it.weight ] }
      end
    end

    def decided
      section :decisions, table(%i[ day decision why ], decisions.map { [ day(it.decided_on), it.title, it.rationale ] }, empty: :no_decisions)
    end

    def won
      section :wins, table(%i[ day win result impact ], wins.map { [ day(it.delivered_on), it.title, it.result, it.impact ] }, empty: :no_wins)
    end

    def decisions
      @decisions ||= @page.decisions.reject(&:superseded?)
    end

    def wins
      @wins ||= begin
        watched = Task.where(list: "watching", id: @page.wins.select { it.ref_type == "Task" }.map(&:ref_id)).pluck(:id)
        @page.wins.reject { it.ref_type == "Task" && it.ref_id.in?(watched) }
      end
    end

    # Every record the text above says something of, once, in its order.
    def sources
      nodes = projects.flat_map { [ it, *it.deliverables ] }.map { [ it.id, it.title ] }
      [ [ goal.code, goal.title ], *nodes, *[ *decisions, *wins ].map { [ it.code, it.title ] } ]
        .map { |code, title| Export::Document::Source.new(code:, title:) }
    end

    def section(name, *blocks)
      Export::Document::Section.new(heading: I18n.t(name, scope: "exports.goal.sections"), blocks:)
    end

    def list(facts)
      Export::Document::List.new(items: facts.map { |name, value| "#{column(name)}: #{value}" })
    end

    # The table, or the sentence that says there is nothing to put in it.
    def table(columns, rows, empty:, filter: nil)
      if rows.any?
        Export::Document::Table.new(columns: columns.map { column(it) }, rows:, filter: columns.index(filter))
      else
        Export::Document::Paragraph.new(text: I18n.t(empty, scope: "exports.goal"))
      end
    end

    def column(name)
      I18n.t(name, scope: "exports.goal.columns")
    end

    def status(value)
      I18n.t(value, scope: "agent_text.statuses")
    end

    def day(date)
      date.strftime("%d/%m/%Y")
    end
end
