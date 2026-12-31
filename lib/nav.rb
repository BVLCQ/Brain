# The one nav registry (spec/04 §3, AGENTS.md › Single-source nav): the areas the sidebar and the mobile drawer list,
# in order, each with its label's locale key, its path (spec/04 §4) and its number key (E-05, O-09). The layout renders
# it; no page forks nav markup.
#
# The Core owns 1–4, 6 and 7, and keeps 5 for Portfólio, the page the processes and opportunities extensions register
# under the key `portfolio` (keyboard.md). The pages of other extensions join from the entries they register at the
# `nav_item` point (spec/11 §3, P2-12), while they are on, each with the next free key of 8, 9 and 0 in the order the
# extensions were turned on, and none when all three are taken (O-09). A key the owner set wins and never moves; the
# owner sets his on Configurações › Atalhos (P3-13), kept in `Preference#number_keys`; the callers pass them in, so the
# registry itself never asks the database for them.
module Nav
  # `section` is where the entry sits: the numbered areas (`main`), the other pages under Mais (`more`), and
  # Configurações (`settings`). `badge` names a count the shell shows beside the label. `number` is the key that opens
  # it now, and `default` the one Brain gives it (O-09); `extension` names the extension that registered it.
  Entry = Data.define(:key, :label, :path, :number, :default, :section, :badge, :extension) do
    def initialize(key:, label:, path:, number: nil, default: number, section: :main, badge: nil, extension: nil)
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

  # The number keys an extension's page takes by default, in this order (O-09, keyboard.md › Number keys).
  EXTENSION_NUMBERS = %w[ 8 9 0 ].freeze

  # The defaults E-05 names for pages an extension brings: Portfólio's 5 (spec/04 §4).
  RESERVED_NUMBERS = { "portfolio" => "5" }.freeze

  # The number keys a page may take (E-05, O-09), in the keyboard's order: 0 comes after 9. The sidebar lists the
  # numbered areas in it, by their default key.
  KEY_ORDER = %w[ 1 2 3 4 5 6 7 8 9 0 ].freeze

  # The Core's addresses outside the nav registry, which no extension's page may take (spec/11 §3), the installable
  # app's manifest, service worker and offline page among them (Q-12), and the recall hook's door (P5-06), a program's.
  # test/lib/nav_test.rb checks that every route the app draws sits under one of these or under an area.
  CORE_ROOTS = %w[ atividade eventos execucoes exportacoes ir-para memoria perguntas resumos hooks configuracoes configuracao dev session up release mcp commands command_probes formularios styleguide rails
    fontes manifest service-worker parado celular
    assets cable recede_historical_location resume_historical_location refresh_historical_location ].freeze

  # Configurações' sections still to come, which no extension's panel may take: none now that Atalhos (P3-13) is built.
  PLANNED_SETTINGS = [].freeze

  # The version at the foot of the sidebar opens Novidades (B-15), in Configurações: a page of the section Atualização e Novidades, whose
  # own list it is, so the menu names it once.
  NEWS_PATH = "/configuracoes/novidades"

  # "O que o agente fez sozinho" (D-03), the day's autonomous changes (Activities::DoneAloneController); Início links to it.
  DONE_ALONE_PATH = "/atividade/hoje"

  # The area each code prefix's records live in (spec/04 §4), for Nav.record_path.
  RECORD_AREAS = { "TASK" => "tarefas", "PROP" => "revisao", "ASK" => "revisao", "GOAL" => "planejamento", "PROJ" => "planejamento",
    "SRC" => "documentos", "DEC" => "decisoes", "WIN" => "conquistas" }.freeze

  # A record's page outside the nav's areas: an export's, which Revisão and Atividade lead to.
  RECORD_ROOTS = { "PUB" => "/exportacoes" }.freeze

  # Configurações' own sections (spec/04 §4), in the order its menu lists them: the sidebar's, in the place of the areas
  # while he is in there (P-28). `group` is where Visão geral files a section that is in order. P2-12's settings panels add
  # the extensions' sections after these, before Extensões, which closes the menu (the owner's prototype).
  Setting = Data.define(:key, :label, :path, :group)

  SETTINGS = [
    Setting.new(key: "overview", label: "nav.settings.overview", path: "/configuracoes", group: nil),
    Setting.new(key: "health", label: "nav.settings.health", path: "/configuracoes/saude", group: :you),
    Setting.new(key: "profile", label: "nav.settings.profile", path: "/configuracoes/perfil", group: :you),
    Setting.new(key: "routine", label: "nav.settings.routine", path: "/configuracoes/rotina", group: :you),
    Setting.new(key: "agents", label: "nav.settings.agents", path: "/configuracoes/agentes", group: :uses),
    Setting.new(key: "agent_limits", label: "nav.settings.agent_limits", path: "/configuracoes/limites", group: :uses),
    Setting.new(key: "memory", label: "nav.settings.memory", path: "/configuracoes/memoria", group: :uses),
    Setting.new(key: "sources", label: "nav.settings.sources", path: "/configuracoes/fontes", group: :uses),
    Setting.new(key: "repositories", label: "nav.settings.repositories", path: "/configuracoes/repositorios", group: :uses),
    Setting.new(key: "connections", label: "nav.settings.connections", path: "/configuracoes/conexoes", group: :uses),
    Setting.new(key: "doors", label: "nav.settings.doors", path: "/configuracoes/portas", group: :egress),
    Setting.new(key: "phones", label: "nav.settings.phones", path: "/configuracoes/celular", group: :egress),
    Setting.new(key: "privacy", label: "nav.settings.privacy", path: "/configuracoes/privacidade", group: :egress),
    Setting.new(key: "backup", label: "nav.settings.backup", path: "/configuracoes/backup", group: :instance),
    Setting.new(key: "update", label: "nav.settings.update", path: "/configuracoes/atualizacao", group: :instance),
    Setting.new(key: "appearance", label: "nav.settings.appearance", path: "/configuracoes/aparencia", group: :instance),
    Setting.new(key: "shortcuts", label: "nav.settings.shortcuts", path: "/configuracoes/atalhos", group: :instance),
    Setting.new(key: "instance", label: "nav.settings.instance", path: "/configuracoes/instancia", group: :instance),
    Setting.new(key: "extensions", label: "nav.settings.extensions", path: "/configuracoes/extensoes", group: :extensions)
  ].freeze

  extend self

  # The Core's entries, then those of the extensions that are on, with their number keys (O-09). `owner_keys` maps a
  # page's key to the number the owner set, or to nil for a key he cleared (Preference#number_keys). Listed section by
  # section, as the sidebar shows them; the numbered areas keep the keyboard's order by their default key, so Portfólio
  # sits between Planejamento and Documentos.
  def entries(owner_keys: {})
    pages = number(CORE + extension_entries(owner_keys), owner_keys)

    SECTIONS.flat_map do |name|
      listed = pages.select { it.section == name }
      name == :main ? listed.sort_by.with_index { |entry, index| [ KEY_ORDER.index(entry.default) || KEY_ORDER.size, index ] } : listed
    end
  end

  def section(name, entries: self.entries)
    entries.select { it.section == name }
  end

  # O-09's defaults for the extensions' pages, replayed from the switches in the order they happened: an extension
  # turned on gives each of its pages the next free key of 8, 9 and 0 (Portfólio its 5), and one turned off frees
  # them, which the pages still waiting for a key take at once, in the order their extensions were turned on. So a page
  # keeps its key while others come and go, and a key it took is never taken by an extension turned on later. Pages
  # still without a key once the switches are replayed (rows with no switch recorded) take what is free, in the order
  # given. Keys the owner set are never handed out, and a page whose key the owner set takes no default. Returns each
  # page's key and its default.
  #
  # `pages` lists each extension's page keys in the order it registered them; `switches` are pairs of an extension's
  # name and whether it went on (Extension.switches); `on` names the extensions that are on, in the order they were
  # turned on.
  def default_numbers(pages, switches:, on:, owner_keys: {})
    taken = owner_keys.values.compact
    held = {}

    give = lambda do |extension|
      pages.fetch(extension, []).each do |page|
        next if held[page] || owner_keys.key?(page)

        held[page] = RESERVED_NUMBERS[page] || (EXTENSION_NUMBERS - held.values - taken).first
      end
    end

    turned = []
    switches.each do |extension, turned_on|
      turned.delete(extension)
      if turned_on
        turned << extension
        give.(extension)
      else
        pages.fetch(extension, []).each { held.delete(it) }
        turned.each { give.(it) }
      end
    end
    held.slice!(*on.flat_map { pages.fetch(it, []) })
    on.each { give.(it) }

    held.compact
  end

  # The entry a path is under: its own page or one of its records (/tarefas/TASK-0901 is under Tarefas). Início owns
  # only the root.
  def current(path, entries: self.entries)
    entries.select { under?(path, it.path) }.max_by { it.path.size }
  end

  # Configurações' sections: the Core's, then the panels of the extensions that are on (spec/11 §3), each in the group
  # `extensions`, then Extensões.
  def settings
    extensions = SETTINGS.find { it.key == "extensions" }
    core = SETTINGS - [ extensions ]
    panels = Brain::Extensions.slots(:settings_panel).map do |panel|
      Setting.new(key: panel.key, label: panel.attributes[:label], path: panel.attributes[:path], group: :extensions)
    end

    core + panels + [ extensions ]
  end

  # The Configurações section a path is in, the same way. Visão geral owns only Configurações' root.
  def current_setting(path, settings: self.settings)
    return settings.find { it.key == "update" } if path == NEWS_PATH

    root = core_path("configuracoes")
    settings.select { it.path == root ? path == root : under?(path, it.path) }.max_by { it.path.size }
  end

  # Whether a page is of Configurações, whose menu takes the place of the areas (P-28).
  def settings_page?(path)
    under?(path, core_path("configuracoes"))
  end

  # Where a record's page is: /<area>/<code> (spec/04 §4), the code in its current form. A deliverable lives in
  # Planejamento with its project; a code of a prefix with no page of the Core (an extension's, a door's) has none.
  def record_path(code)
    if (sequence, = Codes.split(code))
      prefix = sequence.split("-").first
      root = RECORD_ROOTS[prefix] || RECORD_AREAS[prefix]&.then { core_path(it) }
      "#{root}/#{Codes.parse(code)}" if root
    end
  end

  # The path of a Core area, by its key.
  def core_path(key)
    CORE.find { it.key == key }.path
  end

  # Whether the Core serves the address or what is under it: an area of the registry and its records, or another page
  # of the Core's own. An extension's page and nav item never take one (spec/11 §3).
  def core_path?(path)
    root = path.split("/").second
    root.nil? || CORE_ROOTS.include?(root) || CORE.any? { it.path != "/" && under?(path, it.path) }
  end

  private
    def under?(path, root)
      root == "/" ? path == "/" : path == root || path.start_with?("#{root}/")
    end

    # The nav items of the extensions that are on, in the order they were turned on, each with its default key. Nothing
    # is asked of the database while no loaded extension registers one.
    def extension_entries(owner_keys)
      items = Brain::Extensions.slots(:nav_item)
      return [] if items.empty?

      registered = Brain::Extensions.registry.entries(:nav_item).group_by(&:extension).transform_values { it.map(&:key) }
      defaults = default_numbers(registered, switches: Extension.switches, on: items.map(&:extension).uniq, owner_keys:)

      items.map do |item|
        Entry.new(key: item.key, label: item.attributes[:label], path: item.attributes[:path], section: item.attributes[:section],
          number: defaults[item.key], extension: item.extension)
      end
    end

    # The owner's keys over the defaults (O-09): a page he set takes his key, or none if he cleared it, and a page whose
    # default he gave to another loses it.
    def number(entries, owner_keys)
      return entries if owner_keys.empty?

      taken = owner_keys.values.compact
      entries.map do |entry|
        if owner_keys.key?(entry.key)
          entry.with(number: owner_keys[entry.key])
        elsif taken.include?(entry.number)
          entry.with(number: nil)
        else
          entry
        end
      end
    end
end
