require "application_system_test_case"

# Configurações writes, part B, in a real browser (P3-13): a shift added on Rotina and seen on the day's line, a source
# added with n, a door turned on with l through the confirm gate, and the theme set from Aparência; each page and form
# in both themes with axe, and at a phone's width.
class SettingsWritesBSystemTest < ApplicationSystemTestCase
  # A search that keeps something out at its end, past what a source's line holds.
  TOO_LONG = "project = FORNO #{"AND key != FORNO-1 " * 34}AND project != FINANCEIRO".freeze

  include ActiveJob::TestHelper
  # One test here starts a round from the page's button, and the round's first step runs the watch: with memory off
  # the watch now asks the local decider's lock (P5-10c), which the refusing machine stops. The quiet fake answers it.
  include QuietWatchMachine

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "adds a shift for a run of days on Rotina, and the day's line shows it" do
    visit settings_routine_path
    within("[data-shift-form]") do
      select "seg a sex", from: "Dias"
      # A Time, not a string: Capybara sets a time field's value from a Time, but types a string's keys, and CI's
      # Chromium (en-US, a 12-hour field) reads "12:00" typed over the preset "08:00 AM" as 00:00.
      fill_in "Começa", with: Time.utc(2026, 12, 14, 12, 0)
      fill_in "Termina", with: Time.utc(2026, 12, 14, 16, 0)
      click_button "Acrescentar turno"
    end

    assert_selector "#toasts", text: "5 turnos 12:00–16:00 acrescentados."
    assert_selector "[data-day-line='3'] [data-covered]", count: 8
    assert_equal 7, Shift.count
  end

  test "adds a source with n, and turns a door on with l through the confirm gate" do
    turn_on "slack"
    visit settings_sources_path
    focus_page
    press "n"
    assert_selector "dialog[open] h2", text: "Nova fonte"
    select "Slack", from: "Tipo"
    fill_in "Nome curto", with: "slack-padaria"
    fill_in "O que ler", with: "o canal dos sócios"
    press [ :control, :enter ]
    assert_selector "#toasts", text: "Fonte slack-padaria na lista."
    assert_selector "[data-source=slack] [data-source-title]", text: "o canal dos sócios"
    assert_selector "[data-source-group=slack] [data-source=slack]", text: "slack-padaria"

    visit settings_doors_path(porta: "backup")
    focus_page
    press "l"
    assert_selector "dialog#gate-dialog[open]", text: "Nenhuma cópia espera a sua aprovação."
    until_read
    press "a"
    assert_selector "#toasts", text: "Backup ligado."
    assert DoorSetting.find_by!(door: "backup").enabled
  end

  # P4-13d: the example follows the kind he picks, and is never what he sends; an edit in one tab leaves the other's alone.
  test "shows each kind's own example, sends none of them, and keeps what he types through another's write" do
    turn_on "google", "slack"
    visit new_settings_source_entry_path
    assert_selector "dialog[open]"
    target = -> { find_field("O que ler")["placeholder"] }
    { "Slack" => "slack", "Agenda · Google" => "gcal" }.each do |option, kind|
      select option, from: "Tipo"
      assert_equal "Ex.: #{Source::Kind.find(kind).target_hint}", target.call
      assert_field "O que ler", with: ""
    end
    fill_in "Nome curto", with: "agenda"
    until_answered { click_button "Pôr na lista" }
    assert_selector "[data-source=gcal] [data-untold]", text: "Você ainda não disse o que ler aqui"
    source = Source.sole
    assert_nil source.target

    click_link "Editar agenda"
    assert_equal "Ex.: agenda principal", target.call
    fill_in "O que ler", with: "a agenda da padaria"
    until_refreshed { acting_as(:owner) { source.revise(window: "3d") } }
    assert_field "O que ler", with: "a agenda da padaria"
    until_answered { click_button "Salvar a fonte" }
    assert_selector "[data-source-title]", text: "a agenda da padaria"
    assert_equal [ "a agenda da padaria", "3d" ], source.reload.then { [ it.target, it.window ] }, "the window the other tab wrote stays"
  end

  test "refuses a text too long with all of it still there, as a paste brings it" do
    turn_on "slack"
    visit new_settings_source_entry_path
    fill_in "Nome curto", with: "socios"
    paste TOO_LONG, into: "O que ler"
    until_answered { click_button "Pôr na lista" }
    assert_selector "[data-field-error]", text: "o que ler é longo demais — no máximo 500 caracteres"
    assert_field "O que ler", with: TOO_LONG
    assert_empty Source.all

    source = acting_as(:owner) { Source.add(kind: "slack", key: "obra", target: "o canal da obra") }
    visit edit_settings_source_entry_path(source)
    paste TOO_LONG, into: "O que ler"
    until_answered { click_button "Salvar a fonte" }
    assert_field "O que ler", with: TOO_LONG
    assert_equal "o canal da obra", source.reload.target
  end

  test "hides what to read for a kind that is not asked, through another's write, and sends nothing of it" do
    turn_on "google", "slack", "git_repos"
    visit new_settings_source_entry_path
    select "Slack", from: "Tipo"
    fill_in "O que ler", with: "o canal dos sócios"
    select Source::Kind.find("github").option, from: "Tipo"
    assert_no_field "O que ler"
    until_refreshed { acting_as(:owner) { Source.add(kind: "slack", key: "obra") } }
    assert_no_field "O que ler"
    select "Slack", from: "Tipo"
    assert_field "O que ler", with: "o canal dos sócios"
    select Source::Kind.find("github").option, from: "Tipo"
    assert_not_includes evaluate_script("[...new FormData(document.querySelector('dialog[open] form')).keys()]"), "source[target]"
    fill_in "Nome curto", with: "receitas"
    until_answered { click_button "Pôr na lista" }
    assert_selector "[data-source=github]", text: "receitas"
    assert_nil Source.find_by!(key: "receitas").target
  end

  test "shows a door whose consent the declaration left behind, and authorizes it again with l through the same confirm gate" do
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) }
    DoorSetting.find_by!(door: "docs").update!(declaration_fingerprint: nil)

    visit settings_doors_path(porta: "docs")
    within("[data-door-detail=docs]") do
      assert_selector "p[data-door-consent=missing]", text: /não tem o seu consentimento registrado/
      assert_selector "button[data-command=door-on][aria-keyshortcuts=l]", text: "Autorizar de novo"
      assert_selector "button[data-command=door-off][aria-keyshortcuts=d]", text: "Desligar a porta"
    end
    assert_no_axe_violations

    focus_page
    press "l"
    assert_selector "dialog#gate-dialog[open]", text: "Cada envio por ela ainda espera a sua aprovação do conteúdo exato."
    until_read
    press "a"
    assert_selector "#toasts", text: "Docs autorizada de novo, como declarada agora."
    within("[data-door-detail=docs]") do
      assert_no_selector "p[data-door-consent]"
      assert_no_selector "button[data-command=door-on]"
      assert_selector "button[data-command=door-off]", text: "Desligar a porta"
    end
    assert DoorSetting.find_by!(door: "docs").open?
  end

  test "keeps on Backup why a folder was refused, and what he typed, through another's write, until he saves again" do
    visit dev_session_path
    assert_selector "h1", text: "Início"
    visit settings_backup_path
    assert_text I18n.t("configurations.backup.show.weekly_off")
    find("[data-backup-settings] summary").click
    fill_in "backup[folder]", with: "Documentos/cópias"
    click_button "Salvar"
    assert_selector "[data-backup-refusal]", text: I18n.t("backups.refusals.folder_relative")

    acting_as(:owner) { DoorSetting.find_or_initialize_by(door: "backup").turn_on }
    assert_no_text I18n.t("configurations.backup.show.weekly_off")
    assert_selector "[data-backup-refusal]", text: I18n.t("backups.refusals.folder_relative")
    assert_field "backup[folder]", with: "Documentos/cópias"

    fill_in "backup[folder]", with: ""
    click_button "Salvar"
    assert_no_selector "[data-backup-refusal]"
  end

  test "sets the dark theme from Aparência, kept on every page" do
    emulate_color_scheme("light")
    visit settings_appearance_path
    # A committed change refreshes every open page over the owner's stream, and the refresh is a visit
    # that morphs the whole body (#45): acting on a node it replaced dies with a stale-node transport
    # error. Turbo holds <html> aria-busy until a refresh's morph renders, so settle before acting (#40).
    assert_page_settled
    within("[data-theme-card=dark]") { click_button "Usar" }

    assert_selector "#toasts", text: "Tema: escuro."
    # The pick's own write streams a refresh of the page behind the answer (#45): the card showing the
    # pick is the refreshed control the owner waits for — wait on it before reading the theme (#40).
    assert_selector "[data-theme-card=dark][data-current]"
    assert_equal "brain-dark", page.evaluate_script("document.documentElement.dataset.theme")
    visit root_path
    assert_equal "brain-dark", page.evaluate_script("document.documentElement.dataset.theme")
  end

  # Auto-sync (P4-11a): the switch by its key, the time before the first shift by its button, and a round by `s`, which the
  # page follows live to its end; with no agent connected in the scratch home, the agent step says so and the rest runs.
  test "turns Auto-sync on with l, adds the time before the first shift, and says the next round" do
    visit settings_routine_path
    assert_selector "[data-auto-sync-switch=enabled] button[role=switch][aria-checked=false]"
    assert_selector "[data-next-round=none]", text: "Desligado: nada roda sozinho; Sincronizar agora continua funcionando."

    focus_page
    press "l"
    assert_selector "#toasts", text: "Auto-sync ligado: roda sozinho nos horários."
    assert_selector "[data-auto-sync-switch=enabled] button[role=switch][aria-checked=true]"
    assert_selector "[data-next-round=scheduled]", text: /Próxima rodada: .+03:40 \(20 min antes do primeiro turno\)\./
    assert_selector "[data-day-line='1'] [data-marked]", count: 1

    # The switch's write streams its refresh of the card (#45): the switch and the next round above are
    # the refreshed render, and the suggestion button is a node that morph replaces — settle first (#40).
    assert_page_settled
    click_button "Antes do primeiro turno (03:40)"
    assert_selector "#toasts", text: "Auto-sync também às 03:40."
    assert_selector "[data-auto-sync-time='03:40'] button[aria-label='Tirar 03:40']"
    assert_no_selector "button[data-command=auto-sync-time-suggest]"
    assert_selector "[data-next-round=scheduled]", text: /Próxima rodada: .+03:40\./

    focus_page
    press "r"
    assert_selector "#toasts", text: "Rodadas perdidas não são recuperadas."
    assert_selector "[data-auto-sync-switch=catch_up] button[role=switch][aria-checked=false]"
    assert AutoSync::Settings.current.then { [ it.enabled?, it.catch_up?, it.times ] } == [ true, false, %w[ 03:40 ] ]
  end

  test "adds a time from the field, refuses one already there in the owner's words, and takes it away" do
    visit settings_routine_path
    within("[data-auto-sync-time-form]") do
      # A Time, not a string: the browser's time field is set from it (pitfall 33a).
      fill_in "Novo horário", with: Time.utc(2026, 12, 14, 7, 40)
      click_button "Acrescentar horário"
    end
    assert_selector "#toasts", text: "Auto-sync também às 07:40."
    assert_selector "[data-auto-sync-time='07:40']"

    # The add's write streams its refresh of the card (#45): the badge above is the refreshed render,
    # and the form's nodes are ones the morph replaces — settle before filling it again (#40).
    assert_page_settled
    within("[data-auto-sync-time-form]") do
      fill_in "Novo horário", with: Time.utc(2026, 12, 14, 7, 40)
      click_button "Acrescentar horário"
    end
    assert_selector "#toasts", text: "07:40 já está na lista"
    assert_selector "[data-auto-sync-time]", count: 1

    assert_page_settled
    find("[data-auto-sync-time='07:40'] button[aria-label='Tirar 07:40']").click
    assert_selector "#toasts", text: "Horário 07:40 tirado."
    assert_no_selector "[data-auto-sync-time]"
  end

  test "starts a round with s and follows it live to its end, the agent step saying no agent is connected" do
    stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]")
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false)
    visit settings_routine_path
    assert_selector "[data-empty]", text: "O Auto-sync ainda não rodou."

    focus_page
    press "s"
    assert_selector "#toasts", text: "Sincronizando agora: o andamento fica em Última rodada e em Atividade."
    run = Run.where(kind: "auto_sync").sole
    # The card and its steps ride the run's stream (Run#broadcast_progress): under a loaded runner the stock 2 s
    # budget is below the bound it guards (#40). A stream that never delivers still fails this — the card never comes.
    assert_selector "#run_#{run.id} [data-run-state]", text: /na fila|rodando/, wait: 10
    assert_selector "#run_#{run.id} li.step[data-step=agent]", text: "Agente", wait: 10
    assert_no_selector "[data-empty]", text: "O Auto-sync ainda não rodou."

    perform_enqueued_jobs
    # Each step's resolution is its own broadcast, and the card's refresh morphs behind them, one delivery each
    # under load (#40). A step that never ends still fails its wait.
    assert_selector "#run_#{run.id} [data-run-state=concluido]", wait: 10
    assert_selector "#run_#{run.id} li.step[data-step=services][data-state=feito][data-content='✓']", wait: 10
    assert_selector "#run_#{run.id} li.step[data-step=agent][data-state=aviso][data-content='!'] [data-step-message]",
      text: "agente indisponível: nenhum agente conectado em Agentes", wait: 10
    assert_selector "#run_#{run.id} li.step[data-step=repositories][data-state=pulado][data-content='–']", wait: 10
    assert_selector "#run_#{run.id} li.step[data-step=update][data-state=feito]", text: /Brain na versão mais nova\./, wait: 10
    assert_selector "#run_#{run.id} [data-command=run-retry]", count: 0
    assert_no_axe_violations
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Rotina, Fontes, Repositórios, Portas, Aparência and the source's forms, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      extensions(:google).update!(enabled: true)
      source = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-da-loja", window: "2d") }
      acting_as(:owner) { Repository.create!(path: Dir.mktmpdir("forno-e-farinha")) }

      [ settings_routine_path, settings_sources_path, settings_repositories_path, settings_doors_path, settings_appearance_path ].each do |path|
        visit path
        assert_selector "main h1"
        assert_no_axe_violations
      end

      [ new_settings_source_entry_path, edit_settings_source_entry_path(source) ].each do |path|
        visit path
        assert_selector "dialog[open]"
        assert_no_axe_violations
      end
    end
  end

  private
    # A paste, as the browser takes one: it would cut it to a field's `maxlength`, in silence.
    def paste(text, into:)
      find_field(into).click
      execute_script("document.activeElement.select(); document.execCommand('insertText', false, arguments[0])", text)
    end

    def focus_page
      find("main h1").click
    end

    def press(*keys)
      if keys.first.is_a?(Array)
        modifier, *rest = keys.first
        page.driver.browser.action.key_down(modifier).send_keys(*rest).key_up(modifier).perform
      else
        page.driver.browser.action.send_keys(*keys).perform
      end
    end
end

class SettingsWritesBMobileSystemTest < MobileSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
  end

  test "lays out Rotina's line of the day, Fontes and Portas at a phone's width, with axe" do
    [ settings_routine_path, settings_sources_path, settings_doors_path ].each do |path|
      visit path
      assert_selector "main h1"
      assert_no_axe_violations
    end
  end

  # P4-13b: the longest names Fontes has, a card whose extension is off and one nothing here reads, at 390 px.
  test "fits Fontes and Nova fonte on a phone, with its sources stopped or waiting for their tools and with wide letters, and turns one on" do
    turn_on "google", "jira"
    acting_as(:owner) { Source.add(kind: "jira", key: "jira-reforma-da-segunda-loja", target: "projeto-#{"FORNO" * 30} #{"e o resto da reforma " * 16}") }
    acting_as(:owner) { Source.add(kind: "drive-doc", key: "receita-do-pao-de-queijo-com-parmesao-e-manteiga-da-padaria") }
    Source.new(kind: "balcao", key: "caderno-da-loja", window: "2d").save!(validate: false)
    visit new_settings_source_entry_path
    assert_selector "dialog[open] option", text: "Documento do Drive · Google"
    assert_fits_with_wide_letters
    assert_no_axe_violations

    extensions(:google).update!(enabled: false)
    visit settings_sources_path
    assert_selector "[data-source-group=google] [data-extension-off]", text: "extensão desligada · fontes paradas"
    assert_selector "[data-source-group=sem-extensao] [data-extension-off]", text: "nada neste Brain lê estes tipos"
    assert_selector "[data-source=jira] [data-toolless]", text: "o Brain não sabe os nomes das ferramentas de leitura"
    assert_fits_with_wide_letters
    assert_no_axe_violations

    click_link "Ligar Google"
    within("dialog[open]") { click_button "Ligar" }
    assert_current_path settings_sources_path
    assert_no_selector "[data-source-group=google] [data-extension-off]"
    assert Extension.on.exists?(name: "google")
  end

  # The two longest things Backup says of an old copy: the last one with a package, and one Brain could not check, with a name of forty letters.
  test "fits on a phone what Backup says of the old copies that stay for packages, with wide letters" do
    machine, Health::Checks.machine = Health::Checks.machine, FakeHealthMachine.new
    names = 2.times.map { |day| Backup::Work.new(folder: Backup::Folder.default.prepare, token: SecureRandom.hex(8), why: Backup::ASKED, clock: -> { day.days.ago }).shelve.name }
    long = "pedidos_da_padaria_demo_da_segunda_loja_"
    Run.create!(kind: Backup::KIND, status: Run::STATUSES[:succeeded], presence: "owner", actor_kind: "owner", arguments: { "folder" => Backup::Folder.current.to_s, "token" => "ab",
      "why" => Backup::ASKED, "spared" => { names.first => { "last_call" => [ long ], "read" => true }, names.last => { "packages" => [ long, "agenda_demo" ], "read" => false } } })
    visit settings_backup_path
    assert_selector "[data-backup-spared]", text: "Sai no próximo backup, e é a última cópia com o pacote da extensão “#{long}”."
    assert_selector "[data-backup-spared]", count: 2
    [ page.method(:evaluate_script), ->(js) { with_wide_letters { page.evaluate_script(js) } } ].each do |measured|
      assert_equal [], measured.call("[...document.querySelectorAll('main .card, main .card p, main .card li')].filter(it => it.getBoundingClientRect().right > innerWidth || it.scrollWidth > it.clientWidth + 1).map(it => it.outerHTML.slice(0, 120))")
    end
    assert_fits_with_wide_letters
    assert_no_axe_violations
  ensure
    Health::Checks.machine.remove
    Health::Checks.machine = machine
  end

  # Auto-sync's card at 390×844 (P4-11a): the switches stacked, the time before the first shift a touch away, and the
  # switch turning by touch; keys are off on a phone (E-21).
  test "shows Auto-sync's card on Rotina at a phone's width, and turns it on by touch" do
    visit settings_routine_path
    assert_selector "main h1", text: "Rotina e Auto-sync"
    assert_selector "[data-auto-sync] button[role=switch][aria-label='Auto-sync ligado']"
    within("[data-auto-sync]") do
      assert_selector "button[data-command=auto-sync-time-suggest]", text: "Antes do primeiro turno (03:40)"
      assert_selector "[data-next-round]", text: /Desligado: nada roda sozinho/
    end
    assert_no_axe_violations

    find("[data-auto-sync-switch=enabled] button[role=switch]").click
    assert_selector "#toasts", text: "Auto-sync ligado: roda sozinho nos horários."
    assert_selector "[data-auto-sync-switch=enabled] button[role=switch][aria-checked=true]"
    assert_no_axe_violations
  end

  private
    # Other systems' fonts are wider: this Mac's let a row pass that CI's Linux does not.
    def assert_fits_with_wide_letters
      wide, window = page.evaluate_script(<<~JS)
        (() => {
          const letters = new CSSStyleSheet(), page = document.documentElement
          letters.replaceSync("* { letter-spacing: 0.12em !important; transition: none !important }")
          document.adoptedStyleSheets.push(letters)
          const inner = [...document.querySelectorAll("main .card, dialog[open] .modal-box")].map(it => it.scrollWidth - it.clientWidth)
          const widths = [ page.scrollWidth + Math.max(0, ...inner), page.clientWidth ]
          document.adoptedStyleSheets.pop()
          return widths
        })()
      JS
      assert_operator wide, :<=, window
    end
end
