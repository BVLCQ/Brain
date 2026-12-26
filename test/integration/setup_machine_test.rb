require "test_helper"
require_relative "../support/login_service"

# A máquina in the setup (spec/08 §4, P8-04f): the Auto-sync's times over his shifts, by Rotina's own commands; starting with
# the system, drawn only where a login opens this Brain; and the check of the computer, one at a time.
class SetupMachineTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  STEP = "/configuracao/maquina"

  setup { get dev_session_path }

  test "draws the day with the shifts and the times, off as well as on" do
    get STEP
    assert_response :success
    assert_select "h1", text: "A máquina"
    assert_select "[data-step=maquina] a[aria-current=step]"
    assert_select "[data-day] [data-stretch]", minimum: 1
    assert_select "[role=img][aria-label*='O Auto-sync está desligado']"
    assert_select "[data-mark].opacity-40", minimum: 1

    patch settings_routine_auto_sync_path, params: { auto_sync: { enabled: "true" }, return_to: STEP }
    assert_redirected_to STEP
    post settings_routine_auto_sync_times_path, params: { auto_sync_time: { time: "13:00" }, return_to: STEP }
    assert_redirected_to STEP
    follow_redirect!
    assert_select "[data-mark='13:00']:not(.opacity-40)", count: 1
    assert_select "[role=img][aria-label*='Auto-sync: 13:00.']"
    delete settings_routine_auto_sync_times_path, params: { auto_sync_time: { time: "13:00" }, return_to: STEP }
    assert_redirected_to STEP
  end

  test "comes back to Rotina from Rotina, and to no address but a step's" do
    [ {}, { return_to: "https://example.com/configuracao/maquina" }, { return_to: "/tarefas" } ].each do |back|
      patch settings_routine_auto_sync_path, params: { auto_sync: { enabled: "true" }, **back }
      assert_redirected_to settings_routine_path
      post settings_routine_auto_sync_times_path, params: { auto_sync_time: { time: "13:00" }, **back }
      assert_redirected_to settings_routine_path
      delete settings_routine_auto_sync_times_path, params: { auto_sync_time: { time: "13:00" }, **back }
      assert_redirected_to settings_routine_path
    end
    get settings_routine_path
    assert_select "[data-day], input[name=return_to]", count: 0
  end

  test "draws no switch where Brain does not open by itself, and refuses one sent all the same" do
    get STEP
    assert_select "[data-login-start=elsewhere]", text: "Neste computador o Brain não liga sozinho: abra pelo ícone."
    assert_select "[role=switch][aria-labelledby=setup-login-start]", count: 0

    patch setup_login_start_path, params: { enabled: "false" }, headers: { "Referer" => "http://127.0.0.1#{STEP}" }
    assert_redirected_to STEP
    assert_equal "Neste computador o Brain não liga sozinho: abra pelo ícone.", flash[:alert].upcase_first
  end

  test "turns starting with the system off and on" do
    service = LoginService.new(@health_machine.data_dir.join("home"))
    @health_machine.login_start = service.login_start

    { "false" => "off", "true" => "on" }.each do |sent, state|
      patch setup_login_start_path, params: { enabled: sent }
      assert_redirected_to STEP
      follow_redirect!
      assert_select "[data-login-start=#{state}] [role=switch][aria-checked=#{state == "on"}][aria-keyshortcuts=i]"
      assert_select "[data-login-start=#{state}] input[name=enabled][value=#{sent == "true" ? "false" : "true"}]"
    end
    [ "", "off", "1" ].each do |other|
      patch setup_login_start_path, params: { enabled: other }
      assert_response :bad_request
    end
    assert_equal 2, service.changes.size
  end

  test "says under WSL2 that it is WSL2's opening that starts Brain, on the card and in the answer" do
    @health_machine.login_start = LoginService.new(@health_machine.data_dir.join("home")).login_start
    get STEP
    assert_select "[data-login-wsl]", count: 0

    @health_machine.system_name = "wsl"
    get STEP
    assert_select "section [data-login-wsl]", text: /liga quando o WSL2 abre, e não quando você entra no Windows/
    patch setup_login_start_path, params: { enabled: "false" }
    patch setup_login_start_path, params: { enabled: "true" }
    assert_equal "O Brain vai ligar quando o WSL2 abrir, e não quando você entrar no Windows.", flash[:notice]
  end

  test "checks the computer, one check at a time, and says when" do
    get STEP
    assert_select "button[aria-keyshortcuts=m]", text: "Conferir a máquina"
    post setup_machine_check_path
    assert_redirected_to STEP
    post setup_machine_check_path
    assert_equal "A máquina já está sendo conferida. Espere terminar.", flash[:alert]
    follow_redirect!
    assert_select "button[disabled]", text: "Conferir de novo"

    perform_enqueued_jobs
    get STEP
    assert_select "[data-step-message]", text: /fuso da máquina/
    assert_select "main", text: /Conferida em \d\d\/\d\d\/\d{4}/
    assert_select "button[aria-keyshortcuts=m]:not([disabled])", text: "Conferir de novo"
    assert_select "[data-activity-target=opener], [aria-controls=activity]", count: 0
    assert_no_match(/Atividade/, css_select("main").text, "the setup has no activity drawer")
    get run_path(Setup::MachineCheck.last)
    assert_select "[data-activity-target=opener]", text: "Ver em Atividade"
  end

  test "says a check that was canceled or failed is not a check that was made, and starts another" do
    %w[ cancelado falhou ].each do |status|
      acting_as(:owner) { Setup::MachineCheck.start }
      Setup::MachineCheck.last.update!(status:, finished_at: Time.current)
      get STEP
      assert_select "main", text: /Conferida em/, count: 0
      assert_select "button[aria-keyshortcuts=m]:not([disabled])", text: "Conferir de novo"
      assert_difference -> { Run.where(kind: "setup_machine_check").count }, 1, status do
        post setup_machine_check_path
      end
      assert_nil flash[:alert], status
      Setup::MachineCheck.last.update!(status: "concluido", finished_at: Time.current)
    end
  end

  test "marks this computer in the table of the three systems" do
    get STEP
    assert_select "#setup-systems th", text: /Linux esta máquina/, count: 1
    assert_select "#setup-systems td.bg-base-200", count: 4
  end

  test "answers no agent's token" do
    Current.reset
    reset!
    [ [ :patch, setup_login_start_path ], [ :post, setup_machine_check_path ] ].each do |verb, path|
      public_send(verb, path, params: { enabled: "false" }, headers: { "Authorization" => "Bearer brain-demo" }, as: :json)
      assert_includes [ 401, 403, 404 ], response.status, path
    end
    assert_empty Run.where(kind: "setup_machine_check")
  end
end
