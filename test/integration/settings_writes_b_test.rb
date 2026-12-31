require "test_helper"

# Configurações writes, part B (P3-13; B-12, B-14, G-03, G-04, spec/06 §2): Rotina, Fontes, Repositórios, Portas and the
# theme, through the owner's page and the JSON face, for every presence.
class SettingsWritesBTest < ActionDispatch::IntegrationTest
  include QuietWatchMachine

  setup :let_agents_bring_all

  TOKENS = {
    "escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
    "relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "noturno" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html" }.freeze

  # -- Rotina ---------------------------------------------------------------------------------------------------------

  test "shows each weekday's line of the day, a night shift's hours after midnight on the next day" do
    sign_in_as_owner
    get settings_routine_path

    assert_select "[data-day-line=1] [data-covered]", count: 14 + 3, message: "04:00–11:00 and 22:00–23:30"
    assert_select "[data-day-line=2] [data-covered]", count: 0
    assert_select "[data-shift-form] select[name='shift[days]'] option[selected]", text: "seg a sex"
    assert_select "button[data-command=shift-add]:not([name])"
    assert_equal I18n.t("configurations.routines.show.hour_marks"), css_select("[data-hour-marks] span").map(&:text)
    assert_equal %w[ 0h 6h 12h 18h 24h ], I18n.t("configurations.routines.show.hour_marks")
    assert_no_broken_text
  end

  test "adds shifts for a run of days from Rotina, and takes one away" do
    sign_in_as_owner
    post settings_routine_shifts_path, params: { shift: { days: "seg-sex", start_time: "12:00", end_time: "16:00" } }

    assert_redirected_to settings_routine_path
    assert_equal "5 turnos 12:00–16:00 acrescentados.", flash[:notice]
    assert_equal 7, Shift.count

    shift = Shift.find_by!(weekday: 3, start_time: "12:00")
    delete settings_routine_shift_path(shift)
    assert_equal "Turno de quarta, 12:00–16:00, tirado.", flash[:notice]
    assert_equal 6, Shift.count
  end

  test "answers an overlapping shift on the owner's page in his words, and writes nothing" do
    sign_in_as_owner
    post settings_routine_shifts_path, params: { shift: { days: "1", start_time: "10:00", end_time: "12:00" } },
      headers: { "Referer" => "http://127.0.0.1/configuracoes/rotina" }

    assert_redirected_to "http://127.0.0.1/configuracoes/rotina"
    assert_equal "o turno se sobrepõe ao de segunda, 04:00–11:00", flash[:alert]
    assert_equal 2, Shift.count
  end

  test "lets an agent relaying the owner add a shift, and refuses an agent alone, an unattended run and a day that is not one" do
    as_token("relay", :post, "/configuracoes/rotina/turnos.json", { days: "6", start_time: "06:00", end_time: "10:00", quote: "sábado de manhã" })
    assert_response :created
    assert_equal [ { "weekday" => 6, "start_time" => "06:00", "end_time" => "10:00" } ], response.parsed_body.dig("data", "shifts")

    as_token("escrita", :post, "/configuracoes/rotina/turnos.json", { days: "7", start_time: "06:00", end_time: "10:00" })
    assert_refused "gate_required"
    as_token("noturno", :delete, "/configuracoes/rotina/turnos/#{shifts(:monday_dawn).id}.json", {})
    assert_refused "forbidden_presence"
    as_token("relay", :post, "/configuracoes/rotina/turnos.json", { days: "domingo", start_time: "06:00", end_time: "10:00", quote: "ok" })
    assert_refused "usage"
    assert_equal 3, Shift.count
  end

  # -- Auto-sync (P4-11a) -------------------------------------------------------------------------------------------

  test "shows Auto-sync's card on Rotina: off, catching up, no time, the time before the first shift to add, the next round in words, the rules and the empty last round" do
    sign_in_as_owner
    get settings_routine_path

    assert_select "[data-auto-sync][data-enabled=false][data-catch-up=true]" do
      assert_select "button[role=switch][aria-checked=false][aria-label='Auto-sync ligado'][aria-keyshortcuts=l][data-command=auto-sync-enabled]"
      assert_select "button[role=switch][aria-checked=true][aria-label='Recupera uma vez se a máquina dormiu'][aria-keyshortcuts=r][data-command=auto-sync-catch-up]"
      assert_select "form[action='/configuracoes/rotina/auto-sync'] input[type=hidden][name='auto_sync[enabled]'][value=true]", count: 1
      assert_select "[data-auto-sync-time]", count: 0
      assert_select "input[name='auto_sync_time[time]'][value='03:40']"
      assert_select "form[action='/configuracoes/rotina/auto-sync/horarios'] button[type=submit][data-command=auto-sync-time-add]:not([name])", text: "Acrescentar horário"
      assert_select "button[data-command=auto-sync-time-suggest]", text: "Antes do primeiro turno (03:40)"
      assert_select "[data-next-round=none]", text: "Desligado: nada roda sozinho; Sincronizar agora continua funcionando."
    end
    assert_select "button[aria-keyshortcuts=s][data-command=auto-sync-run][type=submit]", text: "Sincronizar agora"
    assert_select "[data-day-line='1'] [data-marked]", 0, "off: nothing marked on the day's line"
    assert_select "[data-last-round], [data-empty]", text: /O Auto-sync ainda não rodou\./
    assert_select "h2", text: "Última rodada"
    assert_select "h2", text: "Regras do Auto-sync"
    assert_select "#routine-auto-sync-rules ~ * li, section[aria-labelledby='routine-auto-sync-rules'] li", text: /Aprovar qualquer coisa ou responder uma pergunta/
    assert_select "section[aria-labelledby='routine-auto-sync-rules'] li", text: /Ler só as fontes listadas em Fontes, cada uma na janela dela. Por enquanto, as que vêm por um conector do seu agente só são lidas quando você está com ele/
    assert_no_broken_text
  end

  test "marks the times on the day's line and says the next round once on, and names the default before the first shift" do
    acting_as(:owner) {
      Preference.current.change_auto_sync(enabled: true)
      Preference.current.add_auto_sync_time("07:40")
    }
    sign_in_as_owner
    get settings_routine_path

    assert_select "[data-auto-sync][data-enabled=true]" do
      assert_select "[data-auto-sync-time='07:40'] form[action='/configuracoes/rotina/auto-sync/horarios'] input[type=hidden][name='auto_sync_time[time]'][value='07:40']", count: 1
      assert_select "[data-auto-sync-time='07:40'] button[data-command=auto-sync-time-remove][aria-label='Tirar 07:40']", count: 1
      assert_select "button[data-command=auto-sync-time-suggest]", text: "Antes do primeiro turno (03:40)", count: 1 # offered while no time matches it
      assert_select "[data-next-round=scheduled]", text: /Próxima rodada: .+ 07:40\./
    end
    assert_select "[data-day-line] [data-marked]", 7, "one half-hour cell a day, on every day's line"
    assert_select "[data-day-line='1'] [role=img][aria-label*='Auto-sync às 07:40']"

    acting_as(:owner) { Preference.current.remove_auto_sync_time("07:40") }
    get settings_routine_path
    assert_select "[data-auto-sync] [data-next-round=scheduled]", text: /Próxima rodada: .+ 03:40 \(20 min antes do primeiro turno\)\./
    assert_select "[data-day-line='2'] [data-marked]", 0, "Tuesday has no shift: no default that day"
  end

  test "turns Auto-sync on and its catch-up off from Rotina, saying so, and the undo puts each back" do
    sign_in_as_owner
    patch settings_routine_auto_sync_path, params: { auto_sync: { enabled: "true" } }, headers: { "Referer" => "http://127.0.0.1/configuracoes/rotina" }

    assert_redirected_to settings_routine_path
    assert_equal "Auto-sync ligado: roda sozinho nos horários.", flash[:notice]
    assert_equal [ true, true ], AutoSync::Settings.current.then { [ it.enabled?, it.catch_up? ] }

    patch settings_routine_auto_sync_path, params: { auto_sync: { catch_up: "false" } }
    assert_equal "Rodadas perdidas não são recuperadas.", flash[:notice]
    assert_equal [ true, false ], AutoSync::Settings.current.then { [ it.enabled?, it.catch_up? ] }

    patch settings_routine_auto_sync_path, params: { auto_sync: { catch_up: "false" } }
    assert_equal "Nada mudou no Auto-sync.", flash[:notice]
    assert_equal 2, Event.where(action: "preference_auto_sync_changed").count

    acting_as(:owner) { Event.where(action: "preference_auto_sync_changed").last.undo }
    assert AutoSync::Settings.current.catch_up?

    # The switches' own forms, as the browser sends them (pitfall 7a).
    get settings_routine_path
    assert_select "form[action='/configuracoes/rotina/auto-sync'] input[name='auto_sync[catch_up]'][value='false']"
  end

  test "answers the switches on the JSON face with the settings, and keeps them the owner's: relayed yes, an agent alone and an unattended run no" do
    as_token("relay", :patch, "/configuracoes/rotina/auto-sync.json", { enabled: true, quote: "pode rodar de manhã" })
    assert_response :success
    assert_equal({ "enabled" => true, "catch_up" => true, "times" => [] }, response.parsed_body["data"])
    assert_equal "Auto-sync ligado: roda sozinho nos horários.", response.parsed_body["summary"]
    assert_equal "pode rodar de manhã", Event.where(action: "preference_auto_sync_changed").sole.quote

    as_token("escrita", :patch, "/configuracoes/rotina/auto-sync.json", { catch_up: false })
    assert_refused "gate_required"
    as_token("noturno", :patch, "/configuracoes/rotina/auto-sync.json", { enabled: false })
    assert_refused "forbidden_presence"
    as_token("relay", :patch, "/configuracoes/rotina/auto-sync.json", { enabled: "yes", quote: "ok" })
    assert_refused "usage"
    as_token("relay", :patch, "/configuracoes/rotina/auto-sync.json", { enabled: true, extra: 1, quote: "ok" })
    assert_refused "usage"
    assert_equal [ true, true ], AutoSync::Settings.current.then { [ it.enabled?, it.catch_up? ] }
  end

  test "adds a time from Rotina and takes it away, refusing one that is not a time or is already there, in the owner's words" do
    sign_in_as_owner
    post settings_routine_auto_sync_times_path, params: { auto_sync_time: { time: "07:40" } }

    assert_redirected_to settings_routine_path
    assert_equal "Auto-sync também às 07:40.", flash[:notice]
    assert_equal %w[ 07:40 ], AutoSync::Settings.current.times

    post settings_routine_auto_sync_times_path, params: { auto_sync_time: { time: "07:40" } }, headers: { "Referer" => "http://127.0.0.1/configuracoes/rotina" }
    assert_redirected_to "http://127.0.0.1/configuracoes/rotina"
    assert_equal "07:40 já está na lista", flash[:alert], "the owner reads the refusal without the event's name (pitfall 9)"

    delete settings_routine_auto_sync_times_path, params: { auto_sync_time: { time: "07:40" } }
    assert_equal "Horário 07:40 tirado.", flash[:notice]
    assert_empty AutoSync::Settings.current.times

    delete settings_routine_auto_sync_times_path, params: { auto_sync_time: { time: "23:59" } }, headers: { "Referer" => "http://127.0.0.1/configuracoes/rotina" }
    assert_equal "23:59 não está na lista", flash[:alert]

    as_token("relay", :post, "/configuracoes/rotina/auto-sync/horarios.json", { time: "13:00", quote: "depois do almoço" })
    assert_response :created
    assert_equal %w[ 13:00 ], response.parsed_body.dig("data", "times")
    as_token("escrita", :post, "/configuracoes/rotina/auto-sync/horarios.json", { time: "14:00" })
    assert_refused "gate_required"
    as_token("noturno", :delete, "/configuracoes/rotina/auto-sync/horarios.json", { time: "13:00" })
    assert_refused "forbidden_presence"
    as_token("relay", :post, "/configuracoes/rotina/auto-sync/horarios.json", { time: "25:00", quote: "ok" })
    assert_refused "validation"
    as_token("relay", :post, "/configuracoes/rotina/auto-sync/horarios.json", { time: "0740", quote: "ok" })
    assert_refused "validation"
    assert_equal %w[ 13:00 ], AutoSync::Settings.current.times
  end

  test "starts a round with Sincronizar agora from Rotina, which follows it live, and keeps the start the owner's" do
    sign_in_as_owner
    assert_difference -> { Run.where(kind: "auto_sync").count }, 1 do
      post settings_routine_auto_sync_round_path, headers: { "Referer" => "http://127.0.0.1/configuracoes/rotina" }
    end

    assert_redirected_to settings_routine_path
    assert_equal "Sincronizando agora: o andamento fica em Última rodada e em Atividade.", flash[:notice]
    run = Run.where(kind: "auto_sync").sole
    assert run.queued?

    get settings_routine_path
    assert_select "#run_#{run.id}[data-controller~='live-job'] [data-run-state=na-fila]"
    assert_select "#run_#{run.id} li.step[data-step=services]", text: /Serviços/
    assert_select "#run_#{run.id} li.step[data-step=agent][data-owner=Core]"
    assert_select "#run_#{run.id} li.step[data-step=repositories][data-owner='Repositórios git']"
    assert_select "#run_#{run.id} h2", text: "Última rodada"
    assert_select "#run_#{run.id}", text: /Cada passo é isolado: uma falha fica registrada e a rodada segue\./

    post settings_routine_auto_sync_round_path, headers: { "Referer" => "http://127.0.0.1/configuracoes/rotina" }
    assert_redirected_to "http://127.0.0.1/configuracoes/rotina"
    assert_equal "Uma rodada do Auto-sync já está rodando: espere ela terminar.", flash[:alert]
    assert_equal 1, Run.where(kind: "auto_sync").count

    run.update!(status: Run::STATUSES[:succeeded])
    as_token("relay", :post, "/configuracoes/rotina/auto-sync/rodada.json", { quote: "roda agora" })
    assert_response :created
    assert_equal({ "id" => Run.where(kind: "auto_sync").last.id, "code" => "run-#{Run.where(kind: "auto_sync").last.id}", "state" => "na-fila",
      "path" => "/execucoes/#{Run.where(kind: "auto_sync").last.id}" }, response.parsed_body.dig("data", "run"))
    assert_equal "roda agora", Run.where(kind: "auto_sync").last.quote
    Run.where(kind: "auto_sync").last.update!(status: Run::STATUSES[:succeeded])

    as_token("escrita", :post, "/configuracoes/rotina/auto-sync/rodada.json", {})
    assert_refused "gate_required"
    as_token("noturno", :post, "/configuracoes/rotina/auto-sync/rodada.json", {})
    assert_refused "forbidden_presence"
    assert_equal 2, Run.where(kind: "auto_sync").count
  end

  test "shows the last round's steps as they ended: ✓ ? – ! ✕, each with its words, and Tentar de novo on a failed one" do
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false)
    sign_in_as_owner
    run = acting_as(:owner) { AutoSync.start_now }
    run.execute_now
    run.steps.find { it.key == "update" }.update!(state: "falhou", message: "Não foi possível checar a atualização agora.")
    run.steps.find { it.key == "agent" }.update!(state: "pergunta", message: "O agente rodou e deixou 1 pergunta para você na Revisão.")

    get settings_routine_path
    assert_select "#run_#{run.id} li.step[data-step=services][data-state=feito][data-content='✓'] [data-step-message]", text: "Memória desligada: nenhum serviço a ver."
    assert_select "#run_#{run.id} li.step[data-step=agent][data-state=pergunta][data-content='?'] a[href='/revisao?tipo=perguntas']", text: "Revisão"
    assert_select "#run_#{run.id} li.step[data-step=focus][data-state=pulado][data-content='–'] [data-step-message]", text: "extensão Foco desligada: nada a tirar da agenda"
    assert_select "#run_#{run.id} li.step[data-step=memory][data-state=aviso]", count: 0
    assert_select "#run_#{run.id} li.step[data-step=update][data-state=falhou][data-content='✗'] [data-step-message]", text: "Não foi possível checar a atualização agora."
    assert_select "#run_#{run.id} li.step[data-step=update] button[data-command=run-retry][aria-keyshortcuts=t]", text: "Tentar de novo"
    assert_select "#run_#{run.id} [data-command=run-retry]", 1, "one Tentar de novo for the round"
    assert_select "#run_#{run.id} li.step .badge", text: "Core", count: 6
    assert_select "#run_#{run.id} li.step .badge", text: "Repositórios git", count: 1
    assert_no_broken_text
  end

  # -- Fontes ---------------------------------------------------------------------------------------------------------

  test "adds a source from its dialog, groups it under its extension, and says when the extension goes off, with the way back on" do
    turn_on "slack"
    sign_in_as_owner
    get new_settings_source_entry_path
    assert_select "dialog#form-dialog form[action=?]", settings_source_entries_path do
      assert_select "select[name='source[kind]'] option[value=slack]", text: "Slack"
      assert_select "input[name='source[name]']"
      assert_select "input[name='source[window]'][value=?]", "7d"
    end

    post settings_source_entries_path, params: { source: { kind: "slack", name: "slack-padaria", window: "2d", read_tools: "mcp__conector__ler_canal, mcp__conector__buscar" } }
    assert_redirected_to settings_sources_path
    assert_equal [ "2d", %w[ mcp__conector__ler_canal mcp__conector__buscar ] ], Source.find_by!(key: "slack-padaria").then { [ it.window, it.read_tools ] }

    follow_redirect!
    assert_match "Fonte slack-padaria na lista.", response.body
    assert_select "[data-source-group=slack]" do
      assert_select "[data-extension-off], [data-command=source-extension-on]", 0
      assert_select "[data-source=slack]", text: /slack-padaria.*primeira leitura: 2d/m
      assert_select "button[role=switch][aria-checked=true][data-command=source-switch]"
    end

    Extension.find_by!(name: "slack").update!(enabled: false)
    get settings_sources_path
    assert_select "[data-source-group=slack]" do
      assert_select "[data-extension-off]", "extensão desligada · fontes paradas"
      assert_select "a[data-command=source-extension-on][href=?]", new_settings_extension_activation_path("slack", return_to: settings_sources_path), "Ligar Slack"
    end
    assert_select "a[aria-keyshortcuts=n][data-command=source-new]"
  end

  test "puts the source's dialog back with what was typed when its key is one Brain 2 refuses" do
    turn_on "slack"
    sign_in_as_owner
    post settings_source_entries_path, params: { source: { kind: "slack", name: "Slack Padaria", window: "2d" } }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog input[name='source[name]'][value=?]", "Slack Padaria"
    assert_match "nome curto inválido", response.body
    assert_no_match "source_added", response.body
  end

  test "switches a source off and on from its row, edits its window, and takes it off the list" do
    extensions(:google).update!(enabled: true)
    source = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-da-loja", window: "2d") }
    sign_in_as_owner

    patch settings_source_entry_path(source), params: { source: { enabled: "false" } }
    assert_not source.reload.enabled
    patch settings_source_entry_path(source), params: { source: { window: "5d" } }
    assert_equal [ "5d", false ], [ source.reload.window, source.enabled ]
    assert_equal "Fonte caixa-da-loja salva.", flash[:notice]

    get edit_settings_source_entry_path(source)
    assert_select "dialog#form-dialog input[name='source[window]'][value=?]", "5d"

    delete settings_source_entry_path(source)
    assert_not Source.exists?(source.id)
  end

  # P4-13b: Fontes offers and names a kind by the extension that reads it, and says the truth of one that nothing reads.
  test "offers on Nova fonte only the kinds of the extensions that are on, each by its extension's name for it" do
    sign_in_as_owner
    get new_settings_source_entry_path
    assert_empty css_select("dialog#form-dialog select[name='source[kind]'] option").map(&:text).reject(&:blank?), "no kind is the Core's"

    turn_on "granola", "jira", "slack"
    get new_settings_source_entry_path
    assert_equal %w[ Granola Jira Slack ], css_select("dialog#form-dialog select[name='source[kind]'] option").map(&:text).reject(&:blank?)

    extensions(:google).update!(enabled: true)
    get new_settings_source_entry_path
    assert_select "dialog#form-dialog select[name='source[kind]'] option[value='gcal']", "Agenda · Google"
    assert_select "dialog#form-dialog", /Falta um tipo\? Ele aparece quando você liga em Extensões/

    extensions(:google).update!(enabled: false)
    post settings_source_entries_path, params: { source: { kind: "gmail", name: "caixa-da-loja" } }, headers: PAGE
    assert_response :unprocessable_content
    assert_match "a extensão Google, que lê fontes do tipo Gmail, está desligada", response.body
    assert_not Source.exists?(kind: "gmail")
  end

  test "shows a source of an extension that is off, and one no extension reads, as stopped, and still takes them off" do
    extensions(:google).update!(enabled: true)
    acting_as(:owner) { Source.add(kind: "drive-doc", key: "receita-do-pao") }
    turn_on "jira"
    acting_as(:owner) { Source.add(kind: "jira", key: "jira-reforma") }
    lost = Source.new(kind: "balcao", key: "caderno-da-loja", window: "2d").tap { it.save!(validate: false) }
    sign_in_as_owner

    get settings_sources_path
    assert_select "[data-source-group=google]", /Google.*Documento do Drive/m do
      assert_select "[data-extension-off]", 0
      assert_select "[data-source=drive-doc] .status-success"
    end
    assert_select "[data-toolless]", 1
    assert_select "[data-source=jira]", /O agente não lê esta fonte: o Brain não sabe os nomes das ferramentas de leitura/ do
      assert_select ".status-warning"
    end

    extensions(:google).update!(enabled: false)
    get settings_sources_path
    assert_select "[data-source-group=google] [data-extension-off]", "extensão desligada · fontes paradas"
    assert_select "[data-source-group=google] [data-source=drive-doc] .status-neutral"
    assert_select "[data-source-group=sem-extensao]", /Sem extensão.*nada neste Brain lê estes tipos.*balcao/m do
      assert_select ".status-neutral"
      assert_select "a[data-command=source-extension-on]", 0
    end

    delete settings_source_entry_path(lost)
    assert_not Source.exists?(lost.id)
  end

  test "keeps the sources the present owner's through the JSON face: relayed yes, an agent alone and an unattended run no" do
    turn_on "jira"
    as_token("relay", :post, "/configuracoes/fontes.json", { kind: "jira", name: "jira-reforma", window: "1w", quote: "lê o jira da reforma" })
    assert_response :created
    id = Source.find_by!(key: "jira-reforma").id

    as_token("escrita", :patch, "/configuracoes/fontes/#{id}.json", { window: "2d" })
    assert_refused "gate_required"
    as_token("noturno", :delete, "/configuracoes/fontes/#{id}.json", {})
    assert_refused "forbidden_presence"
    as_token("relay", :patch, "/configuracoes/fontes/#{id}.json", { window: "x" * 11, quote: "ok" })
    assert_refused "usage"
    assert_equal "1w", Source.find(id).window
  end

  # -- Repositórios ---------------------------------------------------------------------------------------------------

  test "follows a clone from Repositórios by its folder, shows only its name, and stops following it" do
    folder = clone_folder("forno-e-farinha")
    sign_in_as_owner

    post settings_repository_entries_path, params: { repository: { path: folder } }
    assert_redirected_to settings_repositories_path
    follow_redirect!
    assert_match "Repositório forno-e-farinha acompanhado.", response.body
    assert_select "[data-repository] h2", "forno-e-farinha"
    assert_no_match folder, response.body, "the path stays off the screen (L-07)"

    delete settings_repository_entry_path(Repository.sole)
    assert_equal 0, Repository.count
  end

  test "refuses a folder that is no clone on the owner's page without repeating the path" do
    folder = Dir.mktmpdir("pasta-comum")
    sign_in_as_owner
    post settings_repository_entries_path, params: { repository: { path: folder } }, headers: { "Referer" => "http://127.0.0.1/configuracoes/repositorios" }

    assert_equal "a pasta precisa existir e ser um repositório git", flash[:alert]
    assert_not_includes flash[:alert], folder
    as_token("escrita", :post, "/configuracoes/repositorios.json", { path: folder })
    assert_refused "gate_required"
  end

  # -- Portas ---------------------------------------------------------------------------------------------------------

  test "shows the chosen door beside the list, and turns it on behind the confirm gate and off at once" do
    sign_in_as_owner
    get settings_doors_path(porta: "backup")
    assert_select "li[data-door=backup] a[aria-current=page]"
    assert_select "[data-door-detail=backup] button[aria-keyshortcuts=l][data-command=door-on]", text: "Ligar a porta"

    post settings_door_switch_path("backup"), headers: PAGE.merge("Referer" => "http://127.0.0.1/configuracoes/portas?porta=backup")
    assert_response :unprocessable_content
    assert_match %r{data-gate="confirm"}, response.body
    assert_match "Nenhuma cópia espera a sua aprovação.", response.body
    assert_not DoorSetting.find_by(door: "backup")&.enabled

    post settings_door_switch_path("backup"), params: { gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] } }, headers: PAGE
    assert_redirected_to settings_doors_path(porta: "backup")
    assert DoorSetting.find_by!(door: "backup").enabled
    assert_equal [ "owner", "ui" ], Approval.last.then { [ it.presence, it.via ] }

    delete settings_door_switch_path("backup")
    assert_not DoorSetting.find_by!(door: "backup").enabled
    assert_equal "Backup semanal desligado. As cópias já feitas ficam; um backup que você pedir ainda apaga as mais antigas.", flash[:notice]
  end

  test "authorizes a door again from Portas behind the same confirm gate, in words of its own, and sends an agent alone to the owner" do
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) }
    DoorSetting.find_by!(door: "docs").update!(declaration_fingerprint: nil)
    sign_in_as_owner

    post settings_door_switch_path("docs"), headers: PAGE.merge("Referer" => "http://127.0.0.1/configuracoes/portas?porta=docs")
    assert_response :unprocessable_content
    assert_match %r{data-gate="confirm"}, response.body
    assert_match "Cada envio por ela ainda espera a sua aprovação do conteúdo exato.", response.body
    assert DoorSetting.find_by!(door: "docs").consent_void?, "nothing is consented without the ticket"

    post settings_door_switch_path("docs"), params: { gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] } }, headers: PAGE
    assert_redirected_to settings_doors_path(porta: "docs")
    docs = DoorSetting.find_by!(door: "docs")
    assert docs.open?
    assert_equal docs.fingerprint, docs.declaration_fingerprint, "the consent is of the declaration now"
    assert_equal "Docs autorizada de novo, como declarada agora. Cada envio ainda passa por você.", flash[:notice]

    # An agent alone asking the same act is sent to the owner, and the stale consent stays as it was.
    docs.update!(declaration_fingerprint: "0" * 64)
    as_token("escrita", :post, "/configuracoes/portas/docs/chave.json", { prov: "observado", source: "SRC-0001" })
    assert_refused "gate_required"
    assert_equal "0" * 64, DoorSetting.find_by!(door: "docs").declaration_fingerprint
    assert_not DoorSetting.find_by!(door: "docs").open?

    # Nor through events.undo: the turning off he recorded is not an agent's to take back.
    acting_as(:owner) { docs.reload.turn_off }
    as_token("escrita", :post, "/eventos/#{docs.events.order(:id).last.id}/desfazer.json", { prov: "observado", source: "SRC-0001" })
    assert_refused "gate_required"
    assert_not DoorSetting.find_by!(door: "docs").enabled
  end

  test "refuses a door Portas does not list, and lets an unattended run turn none on" do
    sign_in_as_owner
    post "/configuracoes/portas/feedback/chave.json", params: {}.to_json, headers: { "Content-Type" => "application/json" }
    assert_refused "not_found"

    as_token("noturno", :post, "/configuracoes/portas/backup/chave.json", {})
    assert_refused "forbidden_presence"
  end

  test "lets an agent alone turn a door off with its source, and sends it to the owner to turn one on" do
    acting_as(:owner) { Extension.turn_on("focus", consent: %w[ focus ]) }

    as_token("escrita", :delete, "/configuracoes/portas/focus/chave.json", { prov: "observado", source: "SRC-0001" })
    assert_response :success
    assert_not DoorSetting.find_by!(door: "focus").enabled
    assert_equal [ "agent", "observado" ], Event.where(action: "door_setting_disabled").last.then { [ it.presence, it.prov ] }

    as_token("escrita", :post, "/configuracoes/portas/focus/chave.json", { prov: "observado", source: "SRC-0001" })
    assert_refused "gate_required"
    assert_not DoorSetting.find_by!(door: "focus").enabled
  end

  # -- Aparência ------------------------------------------------------------------------------------------------------

  test "sets the theme from Aparência for every page, the sidebar's switch included, and auto leaves the page to the system" do
    sign_in_as_owner
    get settings_appearance_path
    assert_select "[data-theme-card][data-current]", count: 1
    assert_select "[data-theme-card=auto][data-current]"
    assert_select "html:not([data-theme])"

    patch settings_appearance_theme_path, params: { appearance: { theme: "brain-dark" } }, headers: { "Referer" => "http://127.0.0.1/configuracoes/aparencia" }
    assert_equal "Tema: escuro.", flash[:notice]
    get settings_appearance_path
    assert_select "[data-theme-card][data-current]", count: 1
    assert_select "[data-theme-card=dark][data-current]"
    get root_path
    assert_select "html[data-theme=brain-dark]"
    assert_select "form[action='/configuracoes/aparencia/tema'] input[type=hidden][name='appearance[theme]'][value=brain-dark]"
    assert_select "form[action='/configuracoes/aparencia/tema'] button[type=submit]", count: 0, message: "the switch sends its form itself, so no page has a second submit button"

    patch settings_appearance_theme_path, params: { appearance: { theme: "auto" } }
    get root_path
    assert_select "html:not([data-theme])"

    as_token("escrita", :patch, "/configuracoes/aparencia/tema.json", { theme: "brain" })
    assert_refused "gate_required"
    as_token("relay", :patch, "/configuracoes/aparencia/tema.json", { theme: "brain-escuro", quote: "ok" })
    assert_refused "usage"
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def as_token(token, verb, path, body)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        process(verb, path, params: body.to_json, headers: { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" })
      end
    end

    def assert_refused(code)
      assert_equal code, response.parsed_body.dig("error", "code"), response.body
    end
end
