Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # The release this build was made from, for the preview's deploy check (ADR-0009 §7).
  get "release" => "releases#show"

  # The launcher's one-time code opens the owner's session (spec/01 §8); the app icon opens it, so it answers a GET.
  get "session/new" => "sessions#create", as: :new_session

  # Development and test only: signs the demo owner in for live evidence, and the styleguide (ui-style.md). Production
  # has no such route (test/static/dev_routes_test.rb).
  if Rails.env.local?
    get "dev/session" => "dev/sessions#create", as: :dev_session
    post "dev/execucoes" => "dev/runs#create", as: :dev_runs
    resource :styleguide, only: :show
  end

  root "home#show"

  # Planejamento (spec/04 §4, K-01): the tree, one branch open at a time; a goal's page; and a project's or a
  # deliverable's code (`/planejamento/PROJ-1.3`, Nav.record_path), which opens the tree on that branch. The writes
  # (P3-09): a goal and a project are added, edited, closed (`fechamento`) and removed behind the structural gate, their
  # progress declared and retracted; a deliverable is added, edited and its state set. Each form opens over the page it
  # changes.
  resource :planning, only: :show, path: "planejamento", controller: "planning"
  resources :goals, only: %i[ show new create edit update destroy ], path: "planejamento", path_names: { new: "novo-objetivo", edit: "editar" },
    constraints: { id: Codes.pattern("GOAL") }
  resources :projects, only: :show, path: "planejamento", controller: "planning", constraints: { id: Codes.pattern("PROJ") }
  # A deliverable's code ends in a number after a dot, which the router would otherwise read as a project's code and a
  # format (`PROJ-3` and `.2`): the deliverable's routes go first, and a project's take a known format only.
  resources :deliverables, only: %i[ edit update ], path: "planejamento", path_names: { edit: "editar" },
    constraints: { id: Codes.pattern("PROJ", deliverable: true) }
  resources :projects, only: %i[ edit update destroy ], path: "planejamento", path_names: { edit: "editar" }, as: :plan_projects,
    constraints: { id: Codes.pattern("PROJ", deliverable: false), format: /json|html/ }

  scope "planejamento/:goal_id", module: :goals, as: :goal, constraints: { goal_id: Codes.pattern("GOAL") } do
    resource :closure, only: :create, path: "fechamento"
    resource :export_folder, only: :update, path: "pasta-de-exportacao"
  end
  scope "planejamento/:project_id", module: :projects, as: :project, constraints: { project_id: Codes.pattern("PROJ", deliverable: false) } do
    resource :closure, only: :create, path: "fechamento"
  end
  scope "planejamento/:deliverable_id", module: :deliverables, as: :deliverable, constraints: { deliverable_id: Codes.pattern("PROJ", deliverable: true) } do
    resource :state, only: %i[ edit update ], path: "estado", path_names: { edit: "mudar" }
  end
  # A goal's or a project's declared progress: the form that declares it, and retracting the one that stands.
  scope "planejamento/:node_id", constraints: { node_id: Regexp.union(Codes.pattern("GOAL"), Codes.pattern("PROJ", deliverable: false)) } do
    resource :progress_declaration, only: %i[ new create destroy ], path: "progresso", path_names: { new: "declarar" }
  end

  # A goal's new project, and a project's new deliverable (P3-03): the forms that open over the branch they add to.
  resources :projects, only: %i[ new create ], path: "planejamento/:goal_id/projetos", path_names: { new: "novo" },
    as: :goal_projects, constraints: { goal_id: Codes.pattern("GOAL") }
  resources :deliverables, only: %i[ new create ], path: "planejamento/:project_id/entregaveis", path_names: { new: "novo" },
    as: :project_deliverables, constraints: { project_id: /PROJ-[0-9]+/ }

  # Live jobs (E-12, U3, P3-06): a run's page, which follows it live, and what the owner may do to it: try a failed step
  # again, take up an interrupted run, or cancel it.
  resources :runs, only: :show, path: "execucoes", constraints: { id: /\d+/ } do
    scope module: :runs, constraints: { run_id: /\d+/ } do
      resource :retry, only: :create, path: "nova-tentativa"
      resource :resumption, only: :create, path: "retomada"
      resource :cancellation, only: :create, path: "cancelamento"
    end
  end

  # The activity drawer's entries (E-10), which the drawer loads when it opens, and "O que o agente fez sozinho" (D-03),
  # the day's autonomous changes, which Início links to (Nav::DONE_ALONE_PATH).
  resource :activity, only: :show, path: "atividade" do
    resource :done_alone, only: :show, path: "hoje", module: :activities, controller: :done_alone
  end

  # Desfazer (E-11, D-07): an event's undo, from the toast, the drawer's entry and ⌘Z, and the command `events.undo`.
  resources :events, only: [], path: "eventos" do
    resource :undo, only: :create, path: "desfazer", module: :events, constraints: { event_id: /\d+/ }
  end

  # Configurações (spec/04 §4, B-12): one page per section, in Nav::SETTINGS' order; Visão geral's JSON face is
  # `settings.show`, the settings an agent reads (P3-13). The controllers live under Configurations, not Settings: an extension may have a Settings of its own, and
  # the public-API gate reads constant names (test/static/extensions_public_api_test.rb).
  get "configuracoes" => "configurations/overviews#show", as: :settings
  scope "configuracoes", module: :configurations, as: :settings do
    # Saúde (B-07, spec/08 §6, P8-07): the checks, and their writes: run them again, one check's fix, every safe fix, and
    # the support bundle (spec/08 §9), which Instância offers too.
    resource :health, only: :show, path: "saude", controller: "health" do
      resource :check, only: :create, path: "checagem", controller: "health_checks"
      resources :findings, only: [], path: "checagens", param: :check do
        resource :fix, only: :create, path: "conserto", controller: "health_fixes"
      end
      resource :safe_fixes, only: :create, path: "consertos-seguros", controller: "safe_health_fixes"
      resource :support_bundle, only: :create, path: "pacote-de-suporte", controller: "support_bundles"
    end
    # Perfil (C-10, O-01, P3-13): the owner's edit, the change an agent proposes and the owner applies or discards, and
    # Áreas, the one place areas are added and edited.
    resource :profile, only: %i[ show edit update ], path: "perfil", path_names: { edit: "editar" } do
      resource :proposal, only: %i[ create destroy ], path: "proposta", controller: "profile_proposals" do
        resource :application, only: :create, path: "aplicacao", controller: "profile_proposal_applications"
      end
      resources :areas, only: %i[ new create edit update ], path: "areas", path_names: { new: "nova", edit: "editar" }, param: :slug,
        constraints: { slug: /[a-z0-9]+(?:-[a-z0-9]+)*/ }
    end
    # Rotina (B-14, P3-13): the shifts, added for a day or a run of days and taken away one by one. Auto-sync (P4-11a, spec/07
    # §5): its switches, the times it runs (added, and taken away by the time in the body, since a path's segment is a code)
    # and "Sincronizar agora".
    resource :routine, only: :show, path: "rotina" do
      resources :shifts, only: %i[ create destroy ], path: "turnos", constraints: { id: /\d+/ }
      resource :auto_sync, only: :update, path: "auto-sync", controller: :auto_sync do
        resources :times, only: :create, path: "horarios", controller: :auto_sync_times
        resource :times, only: :destroy, path: "horarios", controller: :auto_sync_times
      end
      resource :auto_sync_round, only: :create, path: "auto-sync/rodada", controller: :auto_sync_rounds
    end
    # Agentes (F-09) and its tokens (P4-01): the owner issues and revokes them in person, never a token (no command), and
    # the Autorizar page `brain auth login` opens issues a terminal's by its digest and sends the browser back to it.
    resource :agents, only: :show, path: "agentes" do
      resources :access_tokens, only: %i[ create destroy ], path: "tokens", constraints: { id: /\d+/ }
      resource :authorization, only: %i[ new create ], path: "autorizar", path_names: { new: "confirmar" },
        controller: "agent_authorizations"
    end
    # Limites dos agentes (D-14, P-24): the switches of what an agent may bring in his name, one or a whole subject at a time, his alone;
    # Voltar, of one or of all he changed, and Permitir, on what one that was off refused (P4-16b).
    resource :agent_limits, only: %i[ show update ], path: "limites" do
      resource :reset, only: :create, path: "comeco", controller: "agent_limit_resets"
      resource :permission, only: :create, path: "permissao", controller: "agent_limit_permissions"
    end
    # Celular (N-14, ADR-0035): the way's switch, the pairing and his phones, each write his at the computer and never a command.
    resource :phones, only: :show, path: "celular" do
      resource :way, only: %i[ create destroy ], path: "caminho", controller: "phone_ways"
      resource :program, only: :create, path: "programa", controller: "phone_programs"
      resource :pairing, only: %i[ create destroy ], path: "codigo", controller: "phone_pairings"
      resource :authorization, only: :create, path: "autorizacao", controller: "phone_authorizations"
      resources :devices, only: %i[ index update destroy ], path: "aparelhos", controller: "phone_devices", constraints: { id: /\d+/ }
      resource :access, only: :destroy, path: "acesso", controller: "phone_accesses"
    end
    # Each agent Brain connects (Harness::Agent, P4-08): Conectar and Desconectar, Testar agora, its scopes and its
    # config folder, each the owner's in person (Harness::Connectable).
    scope "agentes/:agent", constraints: { agent: Regexp.union(Harness::Agent::ALL.keys) }, as: :agent do
      resource :connection, only: %i[ create destroy ], path: "conexao", controller: "agent_connections"
      resource :probe, only: :create, path: "teste", controller: "agent_probes"
      resource :scopes, only: :update, path: "escopos", controller: "agent_scopes"
      resource :config_folder, only: :update, path: "pasta", controller: "agent_config_folders"
      resource :rule, only: :destroy, path: "permissoes", controller: "agent_rules"
    end
    # Memória (P5-10a, pick C of cfg-memoria), and each slot's key, write-only (M-05, P3-13): pasted, never shown
    # back. The tiles that would wait for the memory server (Custo do mês, Servidor) and the recall test's answer load
    # on their own, each into its frame; the month's cost (P5-09) is the card on that page, read on its own.
    resource :memory, only: :show, path: "memoria", controller: "memory" do
      resources :keys, only: :update, path: "chaves", param: :slot, controller: "memory_keys", constraints: { slot: /[a-z]+/ }
      resource :cost, only: :show, path: "custo", controller: "memory_costs"
      resource :status, only: :show, path: "estado", controller: "memory_statuses"
      resource :recall_test, only: :show, path: "teste-de-recordacao", controller: "memory_recall_tests"
      resource :slot_test, only: :create, path: "teste", controller: "memory_slot_tests"
      # The screen's applies, the owner's alone (spec/05 §7): the mode, and a slot's provider. The pasted key of a
      # change is written here, in his request — a secret never rides a run's arguments — and what reaches the server
      # goes as the live job.
      resource :mode, only: :update, path: "modo", controller: "memory_modes"
      resource :provider, only: :update, path: "provedor", controller: "memory_providers"
      resource :mental_models, only: :update, path: "modelos-mentais", controller: "memory_mental_models"
      # The banks' and server's own acts, and the cards that read on their own (P5-10b): the sync asked now, the
      # rebuild the dialog confirmed (its preview is the frame beside the buttons), the repair the diagnose names, and
      # the update the gate confirmed (P5-10h), whose ticket binds the two images and the counts. The Bancos and
      # Servidor bodies are frames: the facts and the version are the server's, and the page never waits for it.
      resources :syncs, only: :create, path: "sincronizacoes", controller: "memory_syncs"
      resource :rebuild, only: %i[show create], path: "reconstrucao", controller: "memory_rebuilds"
      resources :repairs, only: :create, path: "reparos", controller: "memory_repairs"
      resource :update, only: :create, path: "atualizacao", controller: "memory_updates"
      resource :banks, only: :show, path: "bancos", controller: "memory_banks"
      resource :server, only: :show, path: "servidor", controller: "memory_servers"
      # A server that is not Brain's (P5-14): the test, the press that sends the memory there, and the way back, his in person.
      resource :other_server, only: %i[ create destroy ], path: "outro-servidor", controller: "memory_other_servers"
      resource :other_server_test, only: :create, path: "outro-servidor/teste", controller: "memory_other_server_tests"
    end
    # Fontes (G-03) and Repositórios (G-04), P3-13: what is read, added, edited and taken away by the present owner.
    resource :sources, only: :show, path: "fontes"
    resources :source_entries, only: %i[ new create edit update destroy ], path: "fontes", path_names: { new: "nova", edit: "editar" },
      constraints: { id: /\d+/ }
    resource :repositories, only: :show, path: "repositorios"
    resources :repository_entries, only: %i[ create destroy ], path: "repositorios", constraints: { id: /\d+/ }
    resource :connections, only: :show, path: "conexoes"
    # Sondar (spec/06 §4, P6-01a): the owner's live job that asks the agent for its connector's Google tools.
    resource :connection_probe, only: :create, path: "conexoes/sondagem", controller: "connection_probes"
    # Portas (spec/06 §2, P3-13): each door's switch. Turning one on is the owner's consent, behind the confirm gate.
    resource :doors, only: :show, path: "portas"
    # Before a door's own addresses: the default folder of the exports, his alone (P6-08).
    resource :export_folder, only: :update, path: "portas/exportacoes/pasta"
    scope "portas/:door", constraints: { door: /[a-z][a-z0-9_]{1,39}/ }, as: :door do
      resource :switch, only: %i[ create destroy ], path: "chave", controller: "door_switches"
    end
    resource :privacy, only: :show, path: "privacidade", controller: "privacy" do
      # The register's read face (P6-01c, spec/01 §7): `settings.egress` for the CLI and the MCP, JSON only — the
      # owner's face is this page and Conexões › Google, never a form.
      resources :egress_entries, only: :index, path: "egresso", controller: "privacy"
    end
    resource :backup, only: %i[ show update ], path: "backup", controller: "backup" do
      resources :copies, only: :create, path: "copias", controller: "backup_copies"
      resource :reveal, only: :create, path: "mostrar", controller: "backup_reveals"
      # "Restaurar…" and "Voltar para a anterior" (P6-05c), and "Apagar de vez…", of a Brain a restore kept (P6-05d).
      resource :restore, only: %i[ create destroy ], path: "restauracao"
    end
    # Atualização e Novidades (B-08, B-15, P8-05): look for a new version, and apply it, the owner's act.
    resource :update, only: :show, path: "atualizacao", controller: "update" do
      resource :check, only: :create, path: "checagem", controller: "update_checks"
      resource :installation, only: :create, path: "instalar", controller: "update_installations"
    end
    resource :news, only: :show, path: "novidades", controller: "news"
    resource :appearance, only: :show, path: "aparencia", controller: "appearance" do
      # The theme (P3-13): Aparência › Tema's cards and the sidebar's switch.
      resource :theme, only: :update, path: "tema"
    end
    # Atalhos (O-09, P3-13): every page's number key, which the owner sets, clears or gives back to Brain's default.
    resources :number_keys, only: %i[ index update destroy ], path: "atalhos", param: :page, constraints: { page: /[a-z0-9_-]{1,60}/ }
    # Whether a key of one character acts by itself (P10-02c), on the same page.
    resource :letter_keys, only: :update, path: "atalhos/letras/chave"
    resource :instance, only: :show, path: "instancia", controller: "instance" do
      # Desinstalar (spec/08 §9): the gate on Instância's page, and the uninstall it starts.
      resource :uninstall, only: %i[ show create ], path: "desinstalar", controller: "uninstalls"
      # Importar do Brain 2 (O-04, P9-01b): the folder, the gate and the job, and the check report.
      resource :import, only: %i[ show create ], path: "importar", controller: "imports" do
        get :report, path: "relatorio"
        # The keys of his Brain 2, by name, and his yes to store them (P9-02).
        resource :keys, only: :create, path: "chaves", controller: "import_keys"
        # The temporary copy of his Brain 2, kept while the import does not match (P9-01d).
        resource :copy, only: :destroy, path: "copia", controller: "import_copies"
        # The switch from Brain 2, and the way back (P9-03a).
        resource :switch, only: %i[ show create destroy ], path: "troca", controller: "import_switches"
      end
    end

    # Extensões (spec/11 §9, P3-14): the installed list; turning an extension on or off, each first showing what it does
    # in a dialog over the list when it does more than switch the one extension; and developer mode (N-06).
    resource :developer_mode, only: %i[ show create destroy ], path: "extensoes/modo-desenvolvedor"
    # Criar com seu agente (spec/11 §10, P7-04): the request he hands his agent, and what comes after it.
    resource :extension_request, only: :show, path: "extensoes/criar"
    # What he does with a draft of the agent's (P7-06d), but installing it, which is an offer's (extension_offers).
    resources :extension_drafts, only: [], path: "extensoes/criar/rascunhos", param: :name, constraints: { name: /[a-z][a-z0-9_]{1,39}/ } do
      scope module: :extension_drafts do
        resource :preview, only: %i[ create destroy ], path: "previa"
        resource :publication, only: :new, path: "publicar", path_names: { new: "confirmar" }
        resource :removal, only: %i[ new create ], path: "apagar", path_names: { new: "confirmar" }
      end
    end
    # Native local extensions (N-06, spec/11 §8), on Modo desenvolvedor: turning one on (after its check) and off.
    resources :native_extensions, only: %i[ create destroy ], path: "extensoes/modo-desenvolvedor/nativas", param: :name,
      constraints: { name: /[a-z][a-z0-9_]{1,39}/ }
    # The store (N-04, P7-06): what the catalog has, and his press that reads it now.
    resource :extension_store, only: :show, path: "extensoes/loja" do
      resource :reading, only: :create, path: "leitura", controller: "extension_store_readings"
    end
    # From a folder of his or a Git address (P7-06b): what was read waits by its token, and his press installs that.
    resources :extension_offers, only: %i[ create show ], path: "extensoes/de-fora", param: :token do
      resource :installation, only: :create, path: "instalar", module: :extension_offers
    end
    resources :extensions, only: :index, path: "extensoes", param: :name, constraints: { name: /[a-z][a-z0-9_]{1,39}/ } do
      scope module: :extensions do
        resource :installation, only: %i[ new create ], path: "instalar", path_names: { new: "confirmar" }
        resource :activation, only: %i[ new create ], path: "ligar", path_names: { new: "confirmar" }
        resource :deactivation, only: %i[ new create ], path: "desligar", path_names: { new: "confirmar" }
        # Removing one that did not ship with Brain, with the export of its records before (P7-06e).
        resource :removal, only: %i[ new create ], path: "remover", path_names: { new: "confirmar" }
        # Its own hosts, his typed yes to them, and its key (R4, R8).
        resource :network, only: %i[ show create destroy ], path: "rede"
        resource :credential, only: %i[ update destroy ], path: "chave"
      end
    end

    # The sections extensions register, after the Core's (spec/11 §3, P2-12). The constraint reads the registry in
    # memory, so routing never queries; the controller answers 404, after the owner guard, while the extension is off.
    get ":panel", to: "panels#show", as: :panel, constraints: ->(request) {
      Brain::Extensions.registry.entries(:settings_panel).any? { it.attributes[:path] == "/configuracoes/#{request.path_parameters[:panel]}" }
    }
  end

  # Revisão (spec/04 §4–5, E-09, D-09): the queue, filtered by kind (`?tipo=perguntas`), and each proposal and question at
  # its code, in any accepted form (Nav.record_path). Its writes (P3-08, D-08, D-09): a proposal's acceptance and its
  # rejection, the batch accept of proposals, and a question's answer (taken back with a reason), its thread and its
  # discard. An agent's proposal (`proposals.propose`, #70) is opened under them. The questions loop (P4-10, spec/07 §4): the queue as an agent reads it (`review.queue`, with the answered
  # questions step 0 applies), the agent's asking (`questions.ask`), its record of how it applied (`questions.applied`)
  # and the owner's \"Responder e retomar\" (`questions.resume`).
  resources :reviews, only: :index, path: "revisao"
  resource :review_queue, only: :show, path: "revisao/fila", controller: "reviews/queues"
  resource :batch_acceptance, only: :create, path: "revisao/aceite-em-lote", controller: "reviews/batch_acceptances"
  resources :proposals, only: :create, path: "revisao/propostas"
  # An export (spec/06 §4, P6-03), asked for on the page of what is exported.
  resources :exports, only: :create, path: "exportacoes"
  resources :exports, only: :show, path: "exportacoes", constraints: { id: Codes.pattern("PUB") } do
    resource :sending, only: %i[ create destroy ], path: "envio", controller: "exports/sendings"
  end
  resources :proposals, only: :show, path: "revisao", constraints: { id: Codes.pattern("PROP") } do
    scope module: :proposals, constraints: { proposal_id: Codes.pattern("PROP") } do
      resource :acceptance, only: :create, path: "aceite"
      resource :rejection, only: :create, path: "rejeicao"
    end
  end
  resources :questions, only: %i[ show create ], path: "revisao", constraints: { id: Codes.pattern("ASK") } do
    scope module: :questions, constraints: { question_id: Codes.pattern("ASK") } do
      resource :answer, only: %i[ create destroy ], path: "resposta"
      resources :messages, only: :create, path: "mensagens"
      resource :drop, only: :create, path: "descarte"
      resource :application, only: :create, path: "aplicacao"
      resource :resumption, only: :create, path: "retomada"
    end
  end

  # A duplicate pair's two answers in Revisão (G-08, P3-08): this task merges into the one that stays, or the two are
  # judged different, with a reason, and leave the scan.
  resources :tasks, only: [], path: "tarefas", constraints: { id: Codes.pattern("TASK") } do
    scope module: :tasks, constraints: { task_id: Codes.pattern("TASK") } do
      resource :merge, only: :create, path: "unificacao"
      resource :not_duplicate, only: :create, path: "nao-duplicada"
    end
  end

  # The setup wizard, "Configuração" (spec/08 §4, B-13, P8-04): its address goes to the step to resume at, and each step is a
  # page of its own, the extensions' included. A step that keeps something posts to its own address, so a refused save reloads.
  resource :setup, only: :show, path: "configuracao"
  scope "configuracao", module: :setup, as: :setup do
    resource :introduction, only: :create, path: "voce"
    resource :answers, only: :create, path: "sobre"
    resource :agent, only: :create, path: "agente"
    resource :extension_choices, only: :create, path: "extensoes"
    resource :source_choices, only: :create, path: "conectores"
    resource :memory, only: :create, path: "memoria"
    resource :memory_install, only: :create, path: "memoria/instalacao"
    resource :tree, only: :create, path: "planejamento"
    resource :plan_draft, only: %i[ create update destroy ], path: "planejamento/rascunho" do
      resource :acceptance, only: :create, path: "aceite", controller: "plan_draft_acceptances"
    end
    resource :login_start, only: :update, path: "maquina/iniciar-com-o-sistema"
    resource :machine_check, only: :create, path: "maquina/conferencia"
    # Ver a demo (P-17, P8-04l): opened, watched and closed at one address, which no step's key can take, and entered at its own.
    resource :demo, only: %i[ show create destroy ], path: Setup::DEMO, format: /json|html/ do
      resource :entry, only: :create, path: "entrada", controller: "demo_entries"
    end
    post ":step/pular", to: "skips#create", as: :skip, format: false, constraints: { step: /[a-z][a-z0-9_]*/ }
    get ":step", to: "steps#show", as: :step, format: false, constraints: { step: /[a-z][a-z0-9_]*/ }
  end

  # Tarefas and a task's page (spec/04 §4, E-20), with the forms that open and edit one (P3-03; the rest of the writes are P3-07's). A task opens at its
  # code, in any accepted form (Nav.record_path).
  resources :tasks, only: %i[ index show new create edit update ], path: "tarefas", path_names: { new: "nova", edit: "editar" },
    constraints: { id: Codes.pattern("TASK") }
  # Prazo, the due date alone: Editar narrowed to one field, at an address of its own so a refused save comes back as the
  # same dialog. Drawn after the task's own routes, so the catalog's `actions.update` stays PATCH /tarefas/:id.
  scope "tarefas/:id", constraints: { id: Codes.pattern("TASK") }, defaults: { so: "due" } do
    get "prazo", to: "tasks#edit", as: :due_task
    patch "prazo", to: "tasks#update", as: nil
  end

  # A task's writes beyond its form (P3-07; spec/03 §1: a verb that is not CRUD is a resource of its own): Concluir and its
  # dialog, Reabrir, Descartar, Depois and back, confirming a suggested due date, and the board's move to a column.
  scope "tarefas/:task_id", module: :tasks, as: :task, constraints: { task_id: Codes.pattern("TASK") } do
    resource :closure, only: %i[ new create ], path: "conclusao", path_names: { new: "nova" }
    resource :reopening, only: :create, path: "reabertura"
    resource :drop, only: :create, path: "descarte"
    resource :parking, only: %i[ create destroy ], path: "depois"
    resource :due_confirmation, only: :create, path: "prazo/confirmacao"
    resource :move, only: :create, path: "coluna"
  end

  # Pessoas, Decisões, Conquistas and Linha do tempo (spec/04 §4, K-03), with their writes (P3-10). A person opens at their
  # slug; a decision or a win at its code, in any accepted form, on its area's page (Nav.record_path). A person is edited
  # (Editar), given other names (Apelidos) and merged into another (Unificar com…); a decision is added and superseded
  # (Substituir); a win is revised (Editar).
  slug = /[a-z0-9]+(?:-[a-z0-9]+)*/
  resources :people, only: %i[ index show new create edit update ], path: "pessoas", path_names: { new: "nova", edit: "editar" }, constraints: { id: slug } do
    scope module: :people, constraints: { person_id: slug } do
      resource :aliases, only: %i[ edit update ], path: "apelidos", path_names: { edit: "editar" }
      resource :merge, only: %i[ new create ], path: "unificacao", path_names: { new: "nova" }
    end
  end
  # Who a name is, as an agent asks (`people.resolve`): two segments, so it takes no person's address.
  resource :person_resolution, only: :show, path: "pessoas/nomes/resolucao", controller: "people/resolutions"
  resources :decisions, only: %i[ index show new create ], path: "decisoes", path_names: { new: "nova" }, constraints: { id: Codes.pattern("DEC") } do
    scope module: :decisions, constraints: { decision_id: Codes.pattern("DEC") } do
      resource :supersession, only: %i[ new create ], path: "substituicao", path_names: { new: "nova" }
    end
  end
  resources :wins, only: %i[ index show new create edit update ], path: "conquistas", path_names: { new: "nova", edit: "editar" }, constraints: { id: Codes.pattern("WIN") }
  # The agents' texts (the brief, the week, the recap; Brain 2's `note write`): written by the agent, shown on Início.
  resources :narratives, only: :create, path: "resumos"
  resource :timeline, only: :show, path: "linha-do-tempo"

  # Documentos and the reader (spec/04 §4, E-17): an original opens at
  # its code (Nav.record_path), on its Original or Resumo tab (`aba`). "Mostrar na pasta" (O-08) and Baixar act on its
  # file only.
  #
  # The pipeline's commands (`brain_inbox`, spec/07 §2, P4-06): the inbox the agent processes, the snapshots it saves, an
  # original's text in slices, its artifact, and marking it processed or discarding it.
  scope "documentos", module: :documents, as: :documents do
    resource :inbox, only: :show, path: "caixa"
    resource :dump, only: :create, path: "processamento"
    resources :snapshots, only: :create, path: "instantaneos"
    resources :captures, only: :create, path: "capturas"
    resources :moves, only: :create, path: "movimentos"
    resources :uploads, only: :create, path: "envios"
    resources :notes, only: %i[ new create ], path: "notas", path_names: { new: "nova" }
    post "vistos" => "seens#create_all", as: :seen_all
  end

  # The agent's side of Fontes (`brain_sources`, spec/07 §7, P4-07): what to read and from when, how each read went, and
  # the repositories' fetch. The owner's side is Configurações › Fontes and › Repositórios.
  scope "fontes", module: :sources, as: :sources do
    resource :reading, only: :show, path: "leitura"
    resources :reports, only: :create, path: "relatos"
    resources :repository_fetches, only: :create, path: "repositorios/buscas"
  end
  resources :documents, only: %i[ index show ], path: "documentos", constraints: { id: Codes.pattern("SRC") } do
    scope module: :documents, constraints: { document_id: Codes.pattern("SRC") } do
      resource :reveal, only: :create, path: "mostrar-na-pasta"
      resource :download, only: :show, path: "baixar"
      resource :rereading, only: :create, path: "ler-de-novo"
      resource :text, only: :show, path: "texto"
      resource :artifact, only: :create, path: "artefato"
      resource :processing, only: :create, path: "processamento"
      resource :discard, only: :create, path: "descarte"
      resource :note, only: %i[ edit update ], path: "nota", path_names: { edit: "editar" }
      resource :seen, only: :create, path: "visto"
    end
  end

  # The links between a document and a process or an opportunity (K-02, P3-11c), the Core's `docs.link`/`docs.unlink`
  # on both faces. The owner's form opens over the record's page — an extension's, which the controller draws from
  # the page registry — and lands back on it; the JSON face answers the agents at the same addresses. The GET forms
  # name the record in the path (`extension_commands#form`'s shape), so the sweeps hold a page to each.
  post "documentos/ligar" => "documents/doc_links#create", as: :documents_doc_link
  get "documentos/ligar/:target" => "documents/doc_links#new", as: :documents_doc_link_form
  delete "documentos/desligar" => "documents/doc_links#destroy", as: :documents_doc_unlink
  get "documentos/desligar/:target" => "documents/doc_links#edit", as: :documents_doc_unlink_form

  # The jump menu's results (⌘K, E-04), which the dialog asks for as the owner types.
  resource :jump, only: :show, path: "ir-para"

  # What forms ask of the server as the owner types (E-15, L-06): what a date or a duration means, and the options of a
  # combobox. Both only read.
  scope "formularios" do
    get "previa", to: "form_previews#show", as: :form_preview
    get "opcoes/:source", to: "form_options#show", as: :form_options, constraints: { source: /people|projects|deliverables|areas|tasks|goals|processes|originals/ }
  end

  # Routed recall and the dossier (spec/05 §4, §6): what an agent asks Brain, read from the records and the memory banks.
  # Reflect and the mental models (P5-07, spec/05 §6), in full mode: an answer the memory server's LLM writes, and the
  # living pages it keeps per goal, project and person, synced with the records and written again on the owner's ask.
  scope "memoria", module: :memory, as: :memory do
    resource :recall, only: :show, path: "recordar"
    resource :dossier, only: :show, path: "dossie"
    resource :reflection, only: :show, path: "refletir"
    resource :mental_model_sync, only: :create, path: "modelos/sincronizacao"
    resource :mental_model_refresh, only: :create, path: "modelos/atualizacao"
    resources :mental_models, only: %i[ index show ], path: "modelos", constraints: { id: /mm-[a-z0-9]+(?:-[a-z0-9]+)*/ }
  end

  # /ask as a conversation (O-02, P-08, spec/04 §4): the panel ⌘K › Perguntar ao Brain opens, the kept sessions, and
  # one reopened to keep asking; a question is a new conversation or the next turn of one.
  resources :conversations, path: "perguntas", path_names: { new: "nova", edit: "renomear" }, constraints: { id: /\d+/ }

  # The command catalog (spec/03 §1): what the CLI, MCP and the agent skill read to know every command.
  resources :commands, only: :index

  resources :command_probes, only: %i[ index create ]
  match "/mcp", to: "mcp#serve", via: :all

  # The recall hook of coding agents (spec/05 §5, H-05, P5-06): what the hook Conectar installs posts the agent's prompt to,
  # with the harness's token. Brain answers the framed context as text, or nothing. Brain 2's own path, kept.
  post "hooks/recall" => "hooks/recalls#create", as: :recall_hook

  # The installable app (Q-12, spec/08 §3): Rails' own PWA files, from app/views/pwa/. Rails::PwaController sits outside
  # ApplicationController, so neither asks for a session: a browser fetches the manifest without cookies, and an installed
  # window with a cookie store of its own (Safari's) has no session yet when it reads them. Neither holds anything of the
  # owner's, and neither is a page.
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # The phone's pairing page (N-14, ADR-0035 item 7), which answers at the phone's door alone (Phone::Door).
  resource :phone, only: %i[ show create ], path: "celular"
  get "celular/recusa" => "phones#refused", as: :phone_refusal
  get "celular/acesso" => "phones#ended", as: :phone_ended
  # How he puts Brain on his phone's home screen (P8-18), read on the phone alone.
  resource :phone_icon, only: :show, path: "celular/icone"

  # The page the service worker shows when the service is down, open without a session for the same reasons.
  resource :offline, only: :show, path: "parado", controller: "offline"

  # The commands extensions register with a class to call (spec/11 §3, P3-02), at the addresses they declared (`/<extension>/…`).
  # The constraint reads the registry in memory, never the database; the controller answers `not_found`, after
  # authentication, while the extension is off. Drawn before the pages' catch-all, so a command is never taken for a page.
  match "*path", to: "extension_commands#call", via: %i[ get post patch put delete ], as: :extension_command, constraints: ExtensionCommand

  # The form of an extension's command that has a control on the owner's page (P3-11a), at the command's own address on a
  # GET: the dialog over the extension's page. Same constraint source, drawn after the commands (a read's GET is its own).
  get "*path", to: "extension_commands#form", as: :extension_command_form, format: false,
    constraints: ->(request) { ExtensionCommand.form_at?(request) }

  # The pages extensions register (spec/11 §3, P2-12), and their records at `<path>/<code>`. The constraint reads the
  # registry in memory, never the database; the controller answers 404, after the owner guard, while the extension is
  # off. Drawn last, so no Core route is ever shadowed.
  get "*path", to: "extension_pages#show", as: :extension_page, format: false, constraints: ExtensionPage
end
