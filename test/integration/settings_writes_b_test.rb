require "test_helper"

# Configurações writes, part B (P3-13; B-12, B-14, G-03, G-04, spec/06 §2): Rotina, Fontes, Repositórios, Portas and the
# theme, through the owner's page and the JSON face, for every presence.
class SettingsWritesBTest < ActionDispatch::IntegrationTest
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

  # -- Fontes ---------------------------------------------------------------------------------------------------------

  test "adds a source from its dialog, groups it under its extension, and says the extension is off" do
    sign_in_as_owner
    get new_settings_source_entry_path
    assert_select "dialog#form-dialog form[action=?]", settings_source_entries_path do
      assert_select "select[name='source[kind]'] option[value=slack]", text: "Slack"
      assert_select "input[name='source[name]']"
      assert_select "input[name='source[window]'][value=?]", "7d"
    end

    post settings_source_entries_path, params: { source: { kind: "slack", name: "slack-padaria", window: "2d", read_tools: "slack_read_channel, slack_search" } }
    assert_redirected_to settings_sources_path
    assert_equal [ "2d", %w[ slack_read_channel slack_search ] ], Source.find_by!(key: "slack-padaria").then { [ it.window, it.read_tools ] }

    follow_redirect!
    assert_match "Fonte slack-padaria na lista.", response.body
    assert_select "[data-source-group=slack]" do
      assert_select "[data-extension-off]", text: /desligada/
      assert_select "[data-source=slack]", text: /slack-padaria.*janela de 2d/m
      assert_select "button[role=switch][aria-checked=true][data-command=source-switch]"
    end
    assert_select "a[aria-keyshortcuts=n][data-command=source-new]"
  end

  test "puts the source's dialog back with what was typed when its key is one Brain 2 refuses" do
    sign_in_as_owner
    post settings_source_entries_path, params: { source: { kind: "slack", name: "Slack Padaria", window: "2d" } }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog input[name='source[name]'][value=?]", "Slack Padaria"
    assert_match "nome curto inválido", response.body
    assert_no_match "source_added", response.body
  end

  test "switches a source off and on from its row, edits its window, and takes it off the list" do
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

  test "keeps the sources the present owner's through the JSON face: relayed yes, an agent alone and an unattended run no" do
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
    folder = File.join(Dir.mktmpdir, "forno-e-farinha").tap { FileUtils.mkdir_p(File.join(it, ".git")) }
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
    assert_match "Cada envio por ela ainda espera a sua aprovação do conteúdo exato.", response.body
    assert_not DoorSetting.find_by(door: "backup")&.enabled

    post settings_door_switch_path("backup"), params: { gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] } }, headers: PAGE
    assert_redirected_to settings_doors_path(porta: "backup")
    assert DoorSetting.find_by!(door: "backup").enabled
    assert_equal [ "owner", "ui" ], Approval.last.then { [ it.presence, it.via ] }

    delete settings_door_switch_path("backup")
    assert_not DoorSetting.find_by!(door: "backup").enabled
    assert_equal "Backup desligada.", flash[:notice]
  end

  test "refuses a door Portas does not list, and lets an unattended run turn none on" do
    sign_in_as_owner
    post "/configuracoes/portas/feedback/chave.json", params: {}.to_json, headers: { "Content-Type" => "application/json" }
    assert_refused "not_found"

    as_token("noturno", :post, "/configuracoes/portas/backup/chave.json", {})
    assert_refused "forbidden_presence"
  end

  test "lets an agent alone turn a door off with its source, and sends it to the owner to turn one on" do
    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }

    as_token("escrita", :delete, "/configuracoes/portas/backup/chave.json", { prov: "observado", source: "SRC-0001" })
    assert_response :success
    assert_not DoorSetting.find_by!(door: "backup").enabled
    assert_equal [ "agent", "observado" ], Event.where(action: "door_setting_disabled").last.then { [ it.presence, it.prov ] }

    as_token("escrita", :post, "/configuracoes/portas/backup/chave.json", { prov: "observado", source: "SRC-0001" })
    assert_refused "gate_required"
    assert_not DoorSetting.find_by!(door: "backup").enabled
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
