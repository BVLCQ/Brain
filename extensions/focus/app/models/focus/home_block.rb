module Focus
  # "Foco da semana" on Início (spec/04 §5): the plan's next blocks, or nothing while there is no plan with one ahead.
  class HomeBlock
    SHOWN = 5

    def self.call
      page = WeekPage.new(Plan.proposed)
      new(page) if page.blocks.any? { it.ends_at > page.now }
    end

    delegate :task, :local, :changes, to: :@page

    def initialize(page)
      @page = page
    end

    def ahead = @ahead ||= @page.blocks.select { it.ends_at > @page.now }
    def shown = ahead.first(SHOWN)
    def minutes = ahead.sum(&:minutes)
  end
end
