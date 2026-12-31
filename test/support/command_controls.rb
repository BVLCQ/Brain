# Where the owner finds the control of each command that writes: the page with its form. The catalog's parity test asks for the
# form there, and the keys' test for its key (test/integration/keys_equal_controls_test.rb).
module CommandControls
  include CatalogSamples

  # A command whose page has one form for two, and a choice beside it that says where the form posts: Documentos' Copiar
  # and Mover (DocumentsWritesSystemTest presses each).
  CHOSEN = %w[ inbox.move ].freeze

  # A read whose HTML face is a file his page hands him, never a page at the command's own address.
  READ_ELSEWHERE = { "focus.file" => "/foco" }.freeze

  # Where the HTML face has the control that sends a command that writes: the page, and the form it posts.
  CONTROLS = {
    "probes.create" => "/command_probes",
    "actions.open" => "/tarefas/nova",
    "actions.update" => "/tarefas/TASK-0902/editar",
    "people.add" => "/pessoas/nova",
    "people.update" => "/pessoas/sonia-demo/editar",
    "people.alias" => "/pessoas/caio-demo/apelidos/editar",
    "people.merge" => "/pessoas/heitor-demo-2/unificacao/nova",
    "decisions.add" => "/decisoes/nova",
    "decisions.supersede" => "/decisoes/DEC-0903/substituicao/nova",
    "deliveries.revise" => "/conquistas/WIN-0901/editar",
    "plan.add_deliverable" => "/planejamento/PROJ-91/entregaveis/novo",
    "plan.revise_deliverable" => "/planejamento/PROJ-91.2/editar", "plan.set_deliverable" => "/planejamento/PROJ-92.1/estado/mudar",
    "plan.add_goal" => "/planejamento/novo-objetivo", "plan.revise_goal" => "/planejamento/GOAL-92/editar",
    "plan.close_goal" => "/planejamento/GOAL-91", "plan.remove_goal" => "/planejamento/GOAL-93",
    "plan.add_project" => "/planejamento/GOAL-92/projetos/novo", "plan.revise_project" => "/planejamento/PROJ-92/editar",
    "plan.close_project" => "/planejamento/PROJ-93",
    "plan.remove_project" => -> { "/planejamento/#{sample(Brain::Commands::Catalog.find("plan.remove_project"), "id")}" },
    "plan.declare_progress" => "/planejamento/GOAL-92/progresso/declarar", "plan.retract_progress" => "/planejamento/GOAL-91/progresso/declarar",
    "deliveries.record" => "/conquistas/nova",
    "events.undo" => "/atividade",
    "runs.retry" => "/execucoes/9101", "runs.resume" => "/execucoes/9103", "runs.cancel" => "/execucoes/9104",
    "settings.developer_mode_on" => "/configuracoes/extensoes/modo-desenvolvedor",
    "actions.close" => -> { "#{path_for(Brain::Commands::Catalog.find("actions.close"))}/nova" }, "actions.reopen" => "/tarefas/TASK-0906", "actions.drop" => "/tarefas/TASK-0904",
    "actions.park" => -> { path_for(Brain::Commands::Catalog.find("actions.park")).delete_suffix("/depois") },
    "actions.unpark" => "/tarefas/TASK-0905", "actions.confirm_due" => "/tarefas/TASK-0903",
    "actions.move" => "/tarefas",
    "inbox.capture" => "/documentos", "inbox.move" => "/documentos",
    # The writes of P3-12b: the note's form over Documentos, the marks on the reader and the caixa, the discard on the reader.
    "inbox.note" => "/documentos/notas/nova",
    "inbox.note_update" => -> { "/documentos/#{sample(Brain::Commands::Catalog.find("inbox.note_update"), "document_id")}/nota/editar" },
    "inbox.seen" => -> { "/documentos/#{sample(Brain::Commands::Catalog.find("inbox.seen"), "document_id")}" },
    "inbox.seen_all" => "/documentos", "inbox.discard" => -> { "/documentos/#{sample(Brain::Commands::Catalog.find("inbox.discard"), "document_id")}" },
    "settings.rule_withdraw" => -> { Harness.of("claude-code").rules_file.add("Bash(git:*)"); "/configuracoes/agentes?agente=claude-code" },
    "settings.developer_mode_off" => -> { acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }; "/configuracoes/extensoes/modo-desenvolvedor" },
    # The extensions' switches, on a card that turns on or off at once (P3-16b).
    "settings.extension_on" => "/configuracoes/extensoes", "settings.extension_off" => "/configuracoes/extensoes",
    "settings.native_off" => -> { native_sample; "/configuracoes/extensoes/modo-desenvolvedor" },
    # Atualização's and Saúde's buttons (P3-16e).
    "settings.update_check" => "/configuracoes/atualizacao",
    "health.recheck" => "/configuracoes/saude",
    **%w[ health.fix health.fix_safe ].index_with { -> { @health_machine.mode = 0o755; "/configuracoes/saude" } },
    # Revisão's (P3-08): the open item's decision, a question's own page, and a duplicate pair, which a task like
    # TASK-0908 makes (the newer code leaves, the older stays).
    "actions.merge" => -> { duplicate_pair_page }, "actions.not_dup" => -> { duplicate_pair_page },
    "proposals.accept" => "/revisao/PROP-0901",
    "proposals.reject" => -> { "/revisao/#{sample(Brain::Commands::Catalog.find("proposals.reject"), "proposal_id")}" },
    "doors.export" => -> { acting_as(:owner) { extensions(:opportunities).turn_on }; "/portfolio?aba=mapa" },
    **%w[ doors.export_send doors.export_drop ].index_with { |name| -> { "/exportacoes/#{sample(Brain::Commands::Catalog.find(name), "export_id")}" } },
    "questions.answer" => "/revisao/ASK-0901", "questions.drop" => "/revisao/ASK-0902", "questions.reply" => "/revisao/ASK-0901",
    "questions.resume" => "/revisao/ASK-0904",
    "questions.retract_answer" => -> { acting_as(:owner) { questions(:empreiteiro).respond(answer: "caio-demo") }; "/revisao/ASK-0901" },
    "review.accept_batch" => "/revisao",
    "memory.ask" => "/perguntas/nova", "memory.conversation_rename" => "/perguntas/9101/renomear", "memory.conversation_delete" => "/perguntas/9102",
    # The Memória screen's writes (P5-10b, P5-10f, P5-10h): the mode cards' and the slots' forms, and the banks' and
    # server's buttons, on the screen; the rebuild's form is the dialog the preview frame draws (its own URL is where
    # the form is), and the update's is the gate's dialog over the screen (its button on the Servidor card).
    "memory.mode_set" => "/configuracoes/memoria", "memory.provider_set" => "/configuracoes/memoria",
    "memory.slot_test" => "/configuracoes/memoria",
    "memory.mental_models_set" => -> { full_memory; "/configuracoes/memoria" },
    "memory.sync" => "/configuracoes/memoria",
    "memory.rebuild" => "/configuracoes/memoria/reconstrucao", "memory.repair" => "/configuracoes/memoria",
    "memory.update" => "/configuracoes/memoria",
    "settings.profile_update" => "/configuracoes/perfil/editar",
    "settings.profile_apply" => "/configuracoes/perfil",
    "settings.profile_discard" => "/configuracoes/perfil",
    "settings.area_add" => "/configuracoes/perfil/areas/nova",
    "settings.area_update" => "/configuracoes/perfil/areas/producao/editar",
    "settings.number_key_set" => "/configuracoes/atalhos",
    "settings.number_key_reset" => "/configuracoes/atalhos",
    "settings.letter_keys_set" => "/configuracoes/atalhos",
    "settings.credential_set" => "/configuracoes/memoria",
    "settings.shift_add" => "/configuracoes/rotina", "settings.shift_remove" => "/configuracoes/rotina",
    "settings.auto_sync_update" => "/configuracoes/rotina", "settings.auto_sync_time_add" => "/configuracoes/rotina", "settings.auto_sync_run" => "/configuracoes/rotina",
    "settings.auto_sync_time_remove" => -> { acting_as(:owner) { Preference.current.add_auto_sync_time("07:40") } unless AutoSync::Settings.current.times.include?("07:40"); "/configuracoes/rotina" },
    "settings.source_add" => "/configuracoes/fontes/nova", "settings.source_update" => "/configuracoes/fontes", "settings.source_remove" => "/configuracoes/fontes",
    "settings.repository_add" => "/configuracoes/repositorios", "settings.repository_remove" => "/configuracoes/repositorios",
    "inbox.agent_run" => "/documentos",
    "settings.door_on" => "/configuracoes/portas?porta=backup", "settings.door_off" => "/configuracoes/portas?porta=focus",
    "settings.theme_set" => "/configuracoes/aparencia",
    "doors.backup" => "/configuracoes/backup",
    # The `processes` extension's (P3-11a): each form over the extension's page, and the buttons of a process's page.
    "processes.add" => "/processes/add", "processes.update" => "/processes/update?code=PROC-0092",
    "processes.retire" => "/portfolio/processos/PROC-0091",
    "processes.reinstate" => "/portfolio/processos/PROC-0092",
    # The opportunities' (P3-11b) and Foco's (P6-02): the forms at the commands' own addresses, and the buttons of a page.
    "opportunities.add" => "/opportunities/add",
    **%w[ update rename status score evidence promote ].to_h { |verb| [ "opportunities.#{verb}", "/opportunities/#{verb}?code=OPP-0091" ] },
    "focus.plan" => "/foco", "focus.move" => -> { "/focus/move?#{shown_block.slice("plan", "block").to_query}" }, "focus.take_out" => "/foco",
    "focus.apply" => "/foco", "focus.remove" => "/foco",
    # The folders on Drive (P6-06a): a button on each opportunity's card, and the form of the folder they go in.
    "opportunity_drive.make" => "/portfolio/pastas", "opportunity_drive.remove" => "/portfolio/pastas", "opportunity_drive.root" => "/opportunity_drive/root",
    "opportunity_drive.sync" => "/portfolio/pastas", "opportunity_drive.sync_stop" => "/portfolio/pastas",
    # Its one-pager (P6-06c): the form that takes the Detalhamento, and a button on the opportunity's card.
    "opportunity_drive.page_make" => "/opportunity_drive/page_make?code=OPP-0091", "opportunity_drive.page_sync" => "/portfolio/pastas", "opportunity_drive.page_add_rows" => "/portfolio/pastas",
    "opportunity_drive.page_suggest" => "/opportunity_drive/page_suggest?code=OPP-0091",
    "opportunity_drive.page_remove" => "/portfolio/pastas",
    "opportunity_drive.copy_make" => "/portfolio/pastas", "opportunity_drive.copy_remove" => "/portfolio/pastas",
    # The closing of one that ended (P6-06f): a button on its card, Agora não beside it, and the way back of each.
    "opportunity_drive.close" => "/portfolio/pastas", "opportunity_drive.reopen" => "/portfolio/pastas",
    "opportunity_drive.later" => "/portfolio/pastas", "opportunity_drive.bring_back" => "/portfolio/pastas",
    # Its new name after the title changed, and the one of before (P6-06i).
    "opportunity_drive.rename" => "/portfolio/pastas", "opportunity_drive.rename_back" => "/portfolio/pastas", "opportunity_drive.rename_over" => "/portfolio/pastas",
    # A line of its Resumo that is his (P6-06j): left as it is, and asked about again.
    "opportunity_drive.leave_line" => "/portfolio/pastas", "opportunity_drive.bring_line_back" => "/portfolio/pastas",
    # Relatórios' (P7-02): Gerar on the page, and the comment's form at the command's own address.
    "reports.generate" => "/relatorios", "reports.comment" => "/reports/comment?code=REL-0001",
    # The doc links' (P3-11c): the Core command's forms over the processes' record page; the Desligar needs the link
    # it lifts, made there once as the owner.
    "docs.link" => "/documentos/ligar/PROC-0091",
    "docs.unlink" => -> {
      acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: "https://example.com/amostra-do-desligar") }
      documents_doc_unlink_form_path(target: "PROC-0091", ref: "https://example.com/amostra-do-desligar")
    }
  }.freeze

  private
    # The page, with what its control needs made first.
    def page_with_control(entry)
      path_for(entry)
      page = CONTROLS.fetch(entry.name) { flunk "#{entry.name} promises a control: say where in CommandControls::CONTROLS" }
      page.respond_to?(:call) ? instance_exec(&page) : page
    end

    # Revisão with a duplicate pair open: a task like TASK-0908, opened once, makes it, and TASK-0908, the newer code,
    # is the one its Unir and Manter as duas act on.
    def duplicate_pair_page
      task = Task.find_by(title: "Imprimir o cardápio de Natal") || acting_as(:owner) { Task.open(title: "Imprimir o cardápio de Natal") }
      "/revisao?item=DUPE:#{task.code}:TASK-0908"
    end
end
