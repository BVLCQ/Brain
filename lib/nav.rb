# The one nav registry (spec/04 §3, AGENTS.md › Single-source nav): the areas the sidebar and the mobile drawer list,
# in order, each with its label's locale key, its path (spec/04 §4) and its default number key (E-05, O-09). The layout
# renders it; no page forks nav markup.
#
# The Core owns 1–4, 6 and 7. Portfólio's 5 and the pages of other extensions arrive through `entries(extensions:)`
# (P2-12), from the entries extensions register at the `nav_item` point (spec/11 §3), after the Core's own.
module Nav
  # `section` is where the entry sits: the numbered areas (`main`), the other pages under Mais (`more`), and
  # Configurações (`settings`). `badge` names a count the shell shows beside the label.
  Entry = Data.define(:key, :label, :path, :number, :section, :badge) do
    def initialize(key:, label:, path:, number: nil, section: :main, badge: nil)
      super
    end
  end

  SECTIONS = %i[ main more settings ].freeze

  CORE = [
    Entry.new(key: "inicio", label: "nav.entries.inicio", path: "/", number: "1"),
    Entry.new(key: "tarefas", label: "nav.entries.tarefas", path: "/tarefas", number: "2"),
    Entry.new(key: "revisao", label: "nav.entries.revisao", path: "/revisao", number: "3", badge: :review),
    Entry.new(key: "planejamento", label: "nav.entries.planejamento", path: "/planejamento", number: "4"),
    Entry.new(key: "documentos", label: "nav.entries.documentos", path: "/documentos", number: "6"),
    Entry.new(key: "pessoas", label: "nav.entries.pessoas", path: "/pessoas", number: "7"),
    Entry.new(key: "decisoes", label: "nav.entries.decisoes", path: "/decisoes", section: :more),
    Entry.new(key: "conquistas", label: "nav.entries.conquistas", path: "/conquistas", section: :more),
    Entry.new(key: "linha-do-tempo", label: "nav.entries.linha_do_tempo", path: "/linha-do-tempo", section: :more),
    Entry.new(key: "configuracoes", label: "nav.entries.configuracoes", path: "/configuracoes", section: :settings)
  ].freeze

  # The version at the foot of the sidebar opens Novidades (B-15), in Configurações.
  NEWS_PATH = "/configuracoes/novidades"

  # "O que o agente fez sozinho" (D-03), the day's autonomous changes; Início links to it (P3-15 builds the page).
  DONE_ALONE_PATH = "/atividade/hoje"

  # The area each code prefix's records live in (spec/04 §4), for Nav.record_path.
  RECORD_AREAS = { "TASK" => "tarefas", "PROP" => "revisao", "ASK" => "revisao", "GOAL" => "planejamento", "PROJ" => "planejamento",
    "SRC" => "documentos", "DEC" => "decisoes", "WIN" => "conquistas" }.freeze

  # Configurações' own sections (spec/04 §4), in the order its menu lists them beside the page: a column on a computer,
  # a row of tabs on a phone. `group` is where Visão geral files a section that is in order. P2-12's settings panels add
  # the extensions' sections after these.
  Setting = Data.define(:key, :label, :path, :group)

  SETTINGS = [
    Setting.new(key: "overview", label: "nav.settings.overview", path: "/configuracoes", group: nil),
    Setting.new(key: "health", label: "nav.settings.health", path: "/configuracoes/saude", group: :you),
    Setting.new(key: "profile", label: "nav.settings.profile", path: "/configuracoes/perfil", group: :you),
    Setting.new(key: "routine", label: "nav.settings.routine", path: "/configuracoes/rotina", group: :you),
    Setting.new(key: "agents", label: "nav.settings.agents", path: "/configuracoes/agentes", group: :uses),
    Setting.new(key: "memory", label: "nav.settings.memory", path: "/configuracoes/memoria", group: :uses),
    Setting.new(key: "sources", label: "nav.settings.sources", path: "/configuracoes/fontes", group: :uses),
    Setting.new(key: "repositories", label: "nav.settings.repositories", path: "/configuracoes/repositorios", group: :uses),
    Setting.new(key: "connections", label: "nav.settings.connections", path: "/configuracoes/conexoes", group: :uses),
    Setting.new(key: "doors", label: "nav.settings.doors", path: "/configuracoes/portas", group: :egress),
    Setting.new(key: "privacy", label: "nav.settings.privacy", path: "/configuracoes/privacidade", group: :egress),
    Setting.new(key: "backup", label: "nav.settings.backup", path: "/configuracoes/backup", group: :instance),
    Setting.new(key: "update", label: "nav.settings.update", path: "/configuracoes/atualizacao", group: :instance),
    Setting.new(key: "news", label: "nav.settings.news", path: NEWS_PATH, group: :instance),
    Setting.new(key: "appearance", label: "nav.settings.appearance", path: "/configuracoes/aparencia", group: :instance),
    Setting.new(key: "instance", label: "nav.settings.instance", path: "/configuracoes/instancia", group: :instance)
  ].freeze

  extend self

  # The Core's entries, then the extensions'. An extension never takes a Core page's key or number key: the Core pages
  # keep theirs whatever is turned on (O-09).
  def entries(extensions: [])
    extensions.each do |entry|
      if CORE.any? { it.key == entry.key || (entry.number && it.number == entry.number) }
        raise ArgumentError, "nav entry #{entry.key} takes a Core page's key or number key #{entry.number}"
      end
    end

    CORE + extensions
  end

  def section(name, extensions: [])
    entries(extensions:).select { it.section == name }
  end

  # The entry a path is under: its own page or one of its records (/tarefas/TASK-0901 is under Tarefas). Início owns
  # only the root.
  def current(path, extensions: [])
    entries(extensions:).select { under?(path, it.path) }.max_by { it.path.size }
  end

  # The Configurações section a path is in, the same way.
  def current_setting(path)
    SETTINGS.select { under?(path, it.path) }.max_by { it.path.size }
  end

  # Where a record's page is: /<area>/<code> (spec/04 §4), the code in its current form. A deliverable lives in
  # Planejamento with its project; a code of a prefix with no page of the Core (an extension's, a door's) has none.
  def record_path(code)
    if (sequence, = Codes.split(code)) && (area = RECORD_AREAS[sequence.split("-").first])
      "#{entries.find { it.key == area }.path}/#{Codes.parse(code)}"
    end
  end

  private
    def under?(path, root)
      root == "/" ? path == "/" : path == root || path.start_with?("#{root}/")
    end
end
