# What a goal's page needs (spec/04 §4, the owner's pick B of `goal`), for the controllers that draw it: its own, and
# those whose dialog opens over it (Editar, Declarar progresso). Goal::Page materialises every part, so the page asks
# no query of its own.
module GoalPage
  include ExtensionAnswers

  private
    def load_goal_page(code, tab: params[:aba])
      page = Goal::Page.new(code)

      @goal = page.goal
      @extension_tabs = Brain::Extensions.slots(:record_tab).select { it.attributes[:on] == "GOAL" }.reject { GoalsController::TABS.include?(it.key) }
      # Exportar saves files and says the name of a folder of his: the computer's alone (ADR-0035 item 10).
      @tabs = Current.from_a_phone? ? GoalsController::TABS - %w[ exportar ] : GoalsController::TABS
      @tab = [ *@tabs, *@extension_tabs.map(&:key) ].include?(tab) ? tab : @tabs.first
      @progress, @declared, @health = page.progress, page.declared, page.health
      @projects = page.projects

      case @tab
      when "visao"
        @plan_history = page.plan_history
        # The goal's own dossier ("Leitura atual" and "Da memória", P5-07c), on the tab the pick B reads it, only while
        # a memory provider is on.
        @dossier = Memory::Dossier.new(page.goal.code) if Memory.provider
      when "projetos" then @files, @owners = page.files_by_deliverable, PlanningTree.owner_names(@projects)
      when "registros" then @decisions, @wins = page.decisions, page.wins
      else
        if (@extension_tab = @extension_tabs.find { it.key == @tab })
          with, extension = @extension_tab.attributes[:with], @extension_tab.extension
          @extension_model = answer_of(extension) { Brain::Extensions.asking(extension) { with.constantize.call(@goal.code) } } if with
        end
      end
    end
end
