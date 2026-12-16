module Processes
  # Portfólio › Processos, the page the Core serves at `/portfolio/processos` while this extension is on (spec/04 §4,
  # P2-13; the owner's pick C of `processos`, "Barras de onde o tempo vai"): one bar per active process, the one that
  # takes the most hours a month first, and beside them the chosen process in full (`selected`, by its code; the first
  # bar with none). A process's own page sits at `/portfolio/processos/PROC-0091`. Read-only until P3-11.
  class ProcessesPage
    PATH = "/portfolio/processos"
    # Portfólio's other tabs are the `opportunities` extension's page; they show while it is on.
    PORTFOLIO = "opportunities"

    def self.call(id)
      if id.nil?
        new
      elsif (code = Brain::Extensions.code(id)) && (process = Process.find_by(code:))
        Process::Page.new(process)
      end
    end

    # The tabs of Portfólio in the order the owner's pick draws them: the `opportunities` extension's while it is on,
    # with this page among them; alone otherwise. Each its key and path.
    def tabs
      if Brain::Extensions.on?(PORTFOLIO)
        [ [ "visao", "/portfolio" ], [ "oportunidades", "/portfolio?aba=oportunidades" ], [ "processos", PATH ],
          [ "matriz", "/portfolio?aba=matriz" ], [ "mapa", "/portfolio?aba=mapa" ], [ "areas", "/portfolio?aba=areas" ] ]
      else
        [ [ "processos", PATH ] ]
      end
    end

    # The active processes, the most hours a month first; a process whose hours are unknown last.
    def processes
      @processes ||= Process.active.order(:code).to_a.sort_by { [ -(it.hours_per_month || -1), it.code ] }
    end

    def hours_per_month
      processes.sum(0.0) { it.hours_per_month || 0.0 }
    end

    # The bars' scale: the longest bar's hours.
    def most_hours
      [ processes.filter_map(&:hours_per_month).max.to_f, 1.0 ].max
    end

    def selected(code)
      code = Brain::Extensions.code(code) if code.present?
      Process::Page.new(processes.find { it.code == code } || processes.first, names: names) if processes.any?
    end

    def area_names
      @area_names ||= Brain::Extensions::Areas.all.to_h { [ it.slug, it.name ] }
    end

    # Everyone the processes name, by name, read once for the page.
    def names
      @names ||= Brain::Extensions::People.names(processes.flat_map { [ it.owner_slug, *it.executor_slugs ] })
    end
  end
end
