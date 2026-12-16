# A goal's page (spec/04 §4, K-01; the owner's pick B of `goal`, "Abas: Visão · Projetos · Decisões · Exportar"): the
# view opens short (the numbers, why, health and the plan's history), and the projects with their deliverables and own
# files (L-05), the decisions and wins, and the export each sit in a tab of their own (`?aba=`). Read-only: editing is
# P3-09's and exporting P6-04's. Goal::Page materialises every part here, so the page asks no query of its own.
class GoalsController < ApplicationController
  TABS = %w[ visao projetos registros exportar ].freeze

  def show
    page = Goal::Page.new(params[:id])

    @goal = page.goal
    @tab = TABS.include?(params[:aba]) ? params[:aba] : TABS.first
    @progress, @declared, @health = page.progress, page.declared, page.health
    @projects = page.projects

    case @tab
    when "visao" then @plan_history = page.plan_history
    when "projetos" then @files, @owners = page.files_by_deliverable, PlanningTree.owner_names(@projects)
    when "registros" then @decisions, @wins = page.decisions, page.wins
    end
  end
end
