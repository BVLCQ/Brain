# A goal's page (spec/04 §4, K-01; the owner's pick B of `goal`, "Abas: Visão · Projetos · Decisões · Exportar"): the
# view opens short (the numbers, why, health and the plan's history), and the projects with their deliverables and own
# files (L-05), the decisions and wins, and the export each sit in a tab of their own (`?aba=`); the tabs extensions that
# are on register on a goal follow (spec/11 §3, P2-12; a Core tab's name is never taken). Read-only: editing is
# P3-09's and exporting P6-04's. Goal::Page materialises every part here, so the page asks no query of its own.
class GoalsController < ApplicationController
  TABS = %w[ visao projetos registros exportar ].freeze

  def show
    page = Goal::Page.new(params[:id])

    @goal = page.goal
    @extension_tabs = Brain::Extensions.slots(:record_tab).select { it.attributes[:on] == "GOAL" }.reject { TABS.include?(it.key) }
    @tab = [ *TABS, *@extension_tabs.map(&:key) ].include?(params[:aba]) ? params[:aba] : TABS.first
    @progress, @declared, @health = page.progress, page.declared, page.health
    @projects = page.projects

    case @tab
    when "visao" then @plan_history = page.plan_history
    when "projetos" then @files, @owners = page.files_by_deliverable, PlanningTree.owner_names(@projects)
    when "registros" then @decisions, @wins = page.decisions, page.wins
    else
      if (@extension_tab = @extension_tabs.find { it.key == @tab })
        @extension_model = @extension_tab.attributes[:with]&.constantize&.call(@goal.code)
      end
    end
  end
end
