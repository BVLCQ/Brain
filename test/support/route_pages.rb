# Every page the owner can open, read from the routes rather than kept by hand (#216): each GET route Brain's own
# controllers answer with no parameter, a held record of the fixtures for each route that names one, the variants that
# render other markup (a list view, a tab), the pages, records, tabs and settings panels of the extensions that are on,
# and the page that says an off extension's area is off. A route that is not a page is excluded with its reason, and a route added later with neither a sample nor an
# exclusion fails RoutePagesTest until someone decides which it is. The keyboard sweep, the live updates sweep and the
# route sweep read the same list, so a new page task edits none of them.
module RoutePages
  # A held record for each route that names one: the addresses the sweeps open, each tab that renders other markup
  # included.
  SAMPLES = {
    "goals#show" => %w[ /planejamento/GOAL-91 /planejamento/GOAL-91?aba=projetos /planejamento/GOAL-91?aba=registros
      /planejamento/GOAL-91?aba=exportar ],
    "planning#show" => %w[ /planejamento/PROJ-91.1 ],
    "proposals#show" => %w[ /revisao/PROP-0901 ],
    "questions#show" => %w[ /revisao/ASK-0901 ],
    "tasks#show" => %w[ /tarefas/TASK-0902 ],
    "people#show" => %w[ /pessoas/marina-demo ],
    "decisions#show" => %w[ /decisoes/DEC-0901 ],
    "wins#show" => %w[ /conquistas/WIN-0901 ],
    "documents#show" => %w[ /documentos/SRC-0901?aba=original /documentos/SRC-0901?aba=resumo ],
    "runs#show" => %w[ /execucoes/9101 /execucoes/9102 /execucoes/9103 /execucoes/9104 /execucoes/9105 ],
    "conversations#show" => %w[ /perguntas/9101 /perguntas/9102 ],
    "conversations#edit" => %w[ /perguntas/9101/renomear ],
    "setup/steps#show" => %w[ /configuracao/inicio /configuracao/voce /configuracao/sobre /configuracao/agente /configuracao/extensoes /configuracao/conectores /configuracao/maquina /configuracao/app /configuracao/planejamento /configuracao/pronto ]
  }.freeze

  # Its address names a step of the setup, not a record: a fresh install opens it too, and before anything else.
  RECORDLESS = %w[ setup/steps#show ].freeze

  # The same route rendering other markup, opened too: each tab, and one filter of each filtered page.
  VARIANTS = {
    "tasks#index" => %w[ /tarefas?vista=lista /tarefas?filtro=atrasadas ],
    "reviews#index" => %w[ /revisao?tipo=propostas /revisao?tipo=perguntas /revisao?tipo=duplicadas /revisao?tipo=exportacoes ],
    "documents#index" => %w[ /documentos?aba=todos /documentos?aba=todos&q=obra&tipo=meetings&abre=pessoa ],
    "configurations/doors#show" => %w[ /configuracoes/portas?porta=exports ],
    "configurations/profiles#show" => %w[ /configuracoes/perfil?aba=areas ],
    "configurations/appearance#show" => %w[ /configuracoes/aparencia?aba=teclas /configuracoes/aparencia?aba=app ],
    "configurations/agents#show" => %w[ /configuracoes/agentes?agente=codex /configuracoes/agentes?agente=outro ],
    "setup/steps#show" => %w[ /configuracao/agente?agente=codex /configuracao/agente?agente=outro ],
    "configurations/agent_authorizations#new" =>
      [ "/configuracoes/agentes/autorizar/confirmar?digest=#{"ab" * 32}&state=#{"s" * 43}&callback_port=49152&name=Codex" ]
  }.freeze

  # The GET routes that are not a page of the shell, each with its reason.
  EXCLUDED = {
    "sessions#create" => "opens the owner's session from the launcher's one-time code, then redirects; no page",
    "setups#show" => "goes to the step of the setup to resume at (P8-04a); no page",
    "setup/demos#show" => "where the demo stands, as JSON for its card's poll (P8-04l); asked as a page it goes to the card, on Boas-vindas",
    "dev/sessions#create" => "signs the demo owner in (development and test only), then redirects; no page",
    "styleguides#show" => "the development-only styleguide, outside the owner's pages; styleguide_test checks it in both themes",
    "commands#index" => "the command catalog (ADR-0002): JSON for agents, which answers an HTML request 406",
    "command_probes#index" => "the command layer's JSON face for agents (ADR-0002), not a page",
    "memory/recalls#show" => "routed recall as a command (spec/05 §4): JSON for agents, which answers an HTML request 406; the owner asks in the /ask panel",
    "memory/dossiers#show" => "the dossier as a command (spec/05 §6): JSON for agents, which answers an HTML request 406",
    "memory/reflections#show" => "reflect as a command (spec/05 §6, P5-07): JSON for agents in full mode, which answers an HTML request 406",
    "memory/mental_models#index" => "the mental models as a command (spec/05 §6, P5-07): JSON for agents in full mode, which answers an HTML request 406",
    "memory/mental_models#show" => "a mental model's page as a command (spec/05 §6, P5-07): JSON for agents in full mode, which answers an HTML request 406",
    "configurations/memory_costs#show" => "the Custo do mês card of Memória (P5-09), loaded on its own into the page as a Turbo Frame and read as `memory.cost`; memory_cost_test checks it in both viewports",
    "configurations/memory_statuses#show" => "the Custo do mês and Servidor tiles of Memória (P5-10a), loaded on their own into the page's numbers bar as a Turbo Frame; memory_screen_test checks them, and the cost card reads `memory.cost` beside them",
    "configurations/memory_recall_tests#show" => "the answer of Memória's recall test (P5-10a), read into the page as a Turbo Frame and only in the owner's session; memory_screen_test checks it in both viewports",
    "configurations/memory_banks#show" => "the Bancos card's rows of Memória (P5-10b), loaded on their own into the page as a Turbo Frame; memory_screen_test checks them in both viewports",
    "configurations/memory_servers#show" => "the Servidor card's body of Memória (P5-10b), loaded on its own into the page as a Turbo Frame; memory_screen_test checks it in both viewports",
    "configurations/memory_rebuilds#show" => "the rebuild's preview the dialog draws over Memória (P5-10b), read on its own into the dialog's Turbo Frame; memory_screen_test checks it in both viewports",
    "configurations/privacy#index" => "the egress register as a command (spec/01 §7, `settings.egress`): JSON for agents, which answers an HTML request 406; the owner reads it on Privacidade and on Conexões › Google",
    "configurations/phone_devices#index" => "his phones as a command (`settings.phones`, P8-16): JSON for agents, which answers an HTML request 406; the owner reads Celular",
    "exports#show" => "an export's page (P6-03d): its record is files in a folder, which no fixture holds, so export_drive_test makes one and checks the page there, its keys and both themes with axe included",
    "documents/downloads#show" => "sends an original's file as an attachment, not a page",
    "documents/doc_links#new" => "the form that links a document (Ligar, P3-11c), open over the record's page — an extension's, drawn from the page registry — which takes the keys while it is open; docs_writes_test checks it with axe in both themes",
    "documents/doc_links#edit" => "the form that lifts a document (Desligar, P3-11c), open over the record's page, which takes the keys while it is open; docs_writes_test checks it",
    "documents/inboxes#show" => "the pipeline's inbox as a command (spec/07 §2, `inbox.list`): JSON for agents, which answers an HTML request 406; the owner reads it on Documentos",
    "documents/texts#show" => "an original's text in slices as a command (spec/07 §2, `inbox.extract_text`): JSON for agents, which answers an HTML request 406; the owner reads it on the reader's Original tab",
    "sources/readings#show" => "what the agent reads and from when, as a command (spec/07 §7, `sources.list`): JSON for agents, which answers an HTML request 406; the owner reads Fontes on Configurações",
    "reviews/queues#show" => "the queue as the agent reads it, with the answered questions step 0 applies (spec/07 §4, `review.queue`): JSON for agents, which answers an HTML request 406; the owner reads Revisão",
    "people/resolutions#show" => "who a name is, as a command (spec/03 §5, `people.resolve`): JSON for agents, which answers an HTML request 406; the owner reads Pessoas",
    "phones#show" => "the phone's pairing page, which answers at the phone's port alone, with no session, no shell and no hotkeys (ADR-0035); phone_pairing_test covers it",
    "phones#refused" => "what a phone reads where only the computer acts (P8-15): a 403 at the phone's port alone; phone_page_test covers it",
    "phones#ended" => "what a phone reads whose access is over (P8-18), at the phone's port alone, with no session, no shell and no hotkeys; phone_test covers it",
    "phone_icons#show" => "how Brain gets to the phone's home screen (P8-18), read on the phone alone; phone_pages opens it",
    "offline#show" => "the service worker's page while the service is down: no session, no shell, no hotkeys (its one link takes the focus); installable_app_test covers it",
    "configurations/extensions/installations#new" => "the dialog that installs an extension of the catalog (P7-06), open over Loja, which takes the keys while it is open; extension_store_test checks it with axe in both themes",
    "configurations/extension_offers#show" => "the dialog that installs what came from a folder or a Git address (P7-06b), open over Extensões, which takes the keys while it is open; extension_offers_test checks it with axe in both themes",
    "configurations/extension_drafts/publications#new" => "what publishing is and the request to copy (P7-06d), open over Criar com seu agente at a draft, which takes the keys while it is open; extension_drafts_test checks it with axe in both themes",
    "configurations/extension_drafts/removals#new" => "the dialog that takes a draft away (P7-06d), open over Criar com seu agente, which takes the keys while it is open; extension_drafts_test checks it with axe in both themes",
    "configurations/extensions/activations#new" => "the dialog that turns an extension on, open over Extensões, which takes the keys while it is open; extensions_test checks it with axe in both themes",
    "configurations/extensions/deactivations#new" => "the dialog that turns an extension off, open over Extensões, which takes the keys while it is open; extensions_test checks it with axe in both themes",
    "configurations/extensions/removals#new" => "the dialog that removes an extension (P7-06e), open over Extensões, which takes the keys while it is open; extension_removals_test checks it with axe in both themes",
    "configurations/extensions/networks#show" => "the dialog of an extension's own network (P7-03b), open over Extensões, or over Modo desenvolvedor for a native's, which takes the keys while it is open; extensions_test checks it with axe in both themes",
    "extension_commands#call" => "the extensions' commands (P3-02): JSON for agents at the addresses they declared; a write with a control on the owner's page answers the form's post there too (P3-11a), which lands on the extension's page with its toast, so it is no page",
    "extension_commands#form" => "the form of an extension's command that has a control on the owner's page (P3-11a), open over the extension's own page, which takes the keys while it is open; processes_writes_test checks it with axe in both themes",
    "tasks#new" => "the form that opens a task, open over Tarefas, which takes the keys while it is open; forms_test checks it with axe in both themes",
    "tasks#edit" => "the form that edits a task or its due date, open over the task's page, which takes the keys while it is open; forms_test checks it with axe in both themes",
    "tasks/closures#new" => "the form that closes a task (Concluir), open over the task's page, which takes the keys while it is open; tasks_test checks it with axe in both themes",
    "people#new" => "the form that adds a person, open over Pessoas, which takes the keys while it is open; forms_test checks it with axe in both themes",
    "wins#new" => "the form that records a win, open over Conquistas, which takes the keys while it is open; forms_test checks it with axe in both themes",
    "people#edit" => "the form that edits a person, open over their page, which takes the keys while it is open; records_writes_test checks it with axe in both themes",
    "people/aliases#edit" => "the form of a person's aliases, open over their page, which takes the keys while it is open; records_writes_test checks it with axe in both themes",
    "people/merges#new" => "the form that merges a person into another, open over their page, which takes the keys while it is open; records_writes_test checks it with axe in both themes",
    "decisions#new" => "the form that adds a decision, open over Decisões, which takes the keys while it is open; records_writes_test checks it with axe in both themes",
    "documents/notes#edit" => "the form that edits a quick note, open over the note's page, which takes the keys while it is open; documents_writes_b_test checks it with axe in both themes",
    "documents/notes#new" => "the form that writes a quick note, open over Documentos, which takes the keys while it is open; documents_writes_b_test checks it with axe in both themes",
    "decisions/supersessions#new" => "the form that supersedes a decision, open over it, which takes the keys while it is open; records_writes_test checks it with axe in both themes",
    "wins#edit" => "the form that edits a win, open over its week, which takes the keys while it is open; records_writes_test checks it with axe in both themes",
    "deliverables#new" => "the form that adds a deliverable, open over Planejamento's branch, which takes the keys while it is open; forms_test checks it with axe in both themes",
    "deliverables#edit" => "the form that edits a deliverable, open over Planejamento's branch, which takes the keys while it is open; planning_writes_test checks it with axe in both themes",
    "deliverables/states#edit" => "the form that sets a deliverable's state, open over Planejamento's branch, which takes the keys while it is open; planning_writes_test checks it",
    "goals#new" => "the form that adds a goal, open over Planejamento, which takes the keys while it is open; planning_writes_test checks it with axe in both themes",
    "goals#edit" => "the form that edits a goal, open over the goal's page, which takes the keys while it is open; planning_writes_test checks it with axe in both themes",
    "projects#new" => "the form that adds a project, open over the goal's branch in Planejamento, which takes the keys while it is open; planning_writes_test checks it",
    "projects#edit" => "the form that edits a project, open over its branch in Planejamento, which takes the keys while it is open; planning_writes_test checks it",
    "progress_declarations#new" => "the form that declares a goal's or a project's progress, open over its page, which takes the keys while it is open; planning_writes_test checks it",
    "configurations/profiles#edit" => "the form that edits the profile, open over Perfil, which takes the keys while it is open; settings_writes_test checks it with axe in both themes",
    "configurations/areas#new" => "the form that adds an area, open over Perfil › Áreas, which takes the keys while it is open; settings_writes_test checks it with axe in both themes",
    "configurations/source_entries#new" => "the form that adds a source, open over Fontes, which takes the keys while it is open; settings_writes_b_test checks it with axe in both themes",
    "configurations/source_entries#edit" => "the form that edits a source, open over Fontes, which takes the keys while it is open; settings_writes_b_test checks it with axe in both themes",
    "configurations/areas#edit" => "the form that edits an area, open over Perfil › Áreas, which takes the keys while it is open; settings_writes_test checks it with axe in both themes",
    "form_options#show" => "the options of a combobox as the owner types: a list of `li` for the form that asks, not a page",
    "form_previews#show" => "what a typed date or duration means: JSON for the form that asks, and for agents, not a page",
    "extension_pages#show" => "the extensions' pages, read from the registry (below): an extension's while it is on, and the page that says its area is off while it is not",
    "configurations/panels#show" => "the extensions' settings panels, read from the registry of the extensions that are on (below)"
  }.freeze

  # A page of the Core that an extension opens: it is one only while that extension is on, and a 404 otherwise.
  OPENED_BY = { "configurations/imports#show" => "brain2_import", "configurations/imports#report" => "brain2_import", "configurations/import_switches#show" => "brain2_import" }.freeze

  # An extension's page with records: the record each sweep opens, by the page's root.
  EXTENSION_RECORDS = {
    "/foco" => %w[ FOCUS-0901 ],
    "/portfolio/pastas" => %w[ OPP-0091 ],
    "/fornadas" => %w[ BATCH-0001 ],
    "/portfolio" => %w[ OPP-0092 ],
    "/portfolio/processos" => %w[ PROC-0091 ]
  }.freeze

  # An extension's page that holds no record the sweeps could open, declared so: a page in neither list is one whose
  # records nobody decided about, and RoutePagesTest fails on it. A report is made by Brain and no fixture holds one: ReportsSystemTest
  # makes one and checks it open, in both themes and on a phone.
  EXTENSION_RECORDLESS = %w[ /relatorios ].freeze

  # An extension's page whose tabs render other markup.
  EXTENSION_VARIANTS = {
    "/portfolio" => %w[ ?aba=oportunidades ?aba=matriz ?aba=mapa ?aba=areas ]
  }.freeze

  # A record tab opens on this record of its kind.
  TAB_RECORDS = { "GOAL" => "/planejamento/GOAL-91" }.freeze

  extend self

  # Every page, the extensions' that are on included: ask it after the test turned them on. Without `records`, only
  # the pages that need no record, which a fresh install opens too.
  def all(records: true)
    core(records:) + extensions(records:)
  end

  def core(records: true)
    routes.flat_map do |route|
      endpoint = endpoint(route)

      if EXCLUDED.key?(endpoint) || (OPENED_BY.key?(endpoint) && !Brain::Extensions.on?(OPENED_BY[endpoint]))
        []
      elsif route.required_parts.any?
        next [] unless records || RECORDLESS.include?(endpoint)

        SAMPLES.fetch(endpoint) { raise KeyError, "#{endpoint} names a record: add a sample to RoutePages::SAMPLES, or exclude it with its reason" }
      else
        [ route.format({}), *VARIANTS[endpoint] ]
      end
    end.uniq
  end

  # Whether the page is drawn in the shell. The setup wizard has a frame of its own, with no sidebar, no jump menu and no
  # activity drawer (layouts/setup).
  def shell?(path)
    !path.start_with?("/configuracao/")
  end

  # The pages, records, tabs and settings panels of the extensions that are on; of those that are off, the page and the
  # record's exact code, which say the area is off, with Ligar (O-05).
  def extensions(records: true)
    on = Brain::Extensions.slots(:page)
    pages = on.flat_map do |entry|
      root = entry.attributes[:path]
      [ root, *EXTENSION_VARIANTS[root]&.map { "#{root}#{it}" }, *(EXTENSION_RECORDS[root]&.map { "#{root}/#{it}" } if records) ]
    end
    off = (Brain::Extensions.registry.entries(:page) - on).flat_map do |entry|
      root = entry.attributes[:path]
      [ root, *(EXTENSION_RECORDS[root]&.map { "#{root}/#{it}" } if records) ]
    end
    panels = Brain::Extensions.slots(:settings_panel).map { it.attributes[:path] }
    tabs = records ? Brain::Extensions.slots(:record_tab).map { "#{TAB_RECORDS.fetch(it.attributes[:on])}?aba=#{it.key}" } : []

    pages + off + panels + tabs
  end

  # The GET routes Brain's own controllers answer, one that answers several verbs (`GET|POST`) included; Rails's
  # (Turbo, /up, the PWA files), /release and /mcp sit outside ApplicationController (owner_guard_test names them). A
  # route of Brain's own that names no verb at all answers every one of them, and owner_guard_test's OUTSIDE has no
  # place for it, so it fails here until someone gives it a verb.
  def routes(all = Rails.application.routes.routes)
    all.select do |route|
      next false unless route.defaults[:controller] && "#{route.defaults[:controller].camelize}Controller".safe_constantize.then { it && it < ApplicationController }
      raise ArgumentError, "#{endpoint(route)} answers every verb: name them with `via:`" if route.verb.empty?

      route.verb.split("|").include?("GET")
    end
  end

  def endpoint(route)
    route.defaults.values_at(:controller, :action).join("#")
  end
end
