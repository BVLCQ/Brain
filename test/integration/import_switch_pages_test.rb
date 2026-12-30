require "test_helper"
require_relative "../support/switching"

# A troca e a volta (P9-03a, the owner's pick A of `imp-troca`): what the page says before, while and after, the two gates, and who opens it.
class ImportSwitchPagesTest < ActionDispatch::IntegrationTest
  include Switching, GateLines

  PAGE = "/configuracoes/instancia/importar/troca"
  STREAM = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1#{PAGE}" }.freeze

  setup { get dev_session_path }

  test "before a report there is only what to do first, and the way back is in sight" do
    visit

    assert_select ".tab-active", text: "3. A troca e a volta"
    assert_select "[data-switch-held=no_report]", text: /Primeiro importe e confira/
    assert_select "[data-command=brain2-switch]", 0
    assert_select "[data-switch-back] button[disabled]", text: "Voltar para o Brain 2"
    assert_select "[data-switch-standing]", 0
    assert_empty @machine.calls, "nothing of this computer is read to draw it"
  end

  test "switches on his yes, says one line per step and which one is on, and goes back" do
    import_brain2
    get "/configuracoes/instancia/importar/relatorio"
    assert_select "a[href='#{PAGE}']", text: "Usar o Brain 3…"
    visit
    assert_select "[data-switch-use] li", 3
    assert_select "[data-switch-use]", text: /Seus agentes, o nome do app e a memória ficam como estão/
    assert_empty @machine.calls

    press :post
    [ "um backup deste Brain", "Param 3 rotinas do Brain 2", "com.segundo-cerebro.idle.plist", "Sai 1 linha do Brain 2 da agenda", "Fecha a tela do Brain 2", "Auto-sync deste Brain está desligado",
      "não escreve na pasta do Brain 2", "põe tudo de volta no lugar" ].each { assert_includes shown, it }
    assert_equal [ @before, 0 ], [ @machine.picture, jobs.count ], "nothing before his yes"

    confirm :post
    assert_redirected_to PAGE
    assert_equal [ "brain2.switch", "run_launched" ], Approval.last.then { [ it.command, it.approvable.action ] }
    visit
    assert_select "#run_#{jobs.sole.id} li", 3
    assert_select "#run_#{jobs.sole.id}", text: /Pode sair desta tela/
    assert_select "[data-switch-back] button[disabled]"

    switch!(jobs.sole)
    visit
    assert_select "[data-switch-standing=alone]", text: /Só o Brain 3.*Guardado à parte: 3 rotinas e 1 linha da agenda.*Auto-sync deste Brain está desligado/m
    assert_select "[data-switch-use]", 0
    assert_select "#run_#{jobs.sole.id} li[data-state=feito]", 3
    get "/configuracoes/instancia"
    assert_select "[data-instance-switch] a[href='#{PAGE}']"

    acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
    visit
    press :delete
    [ "Primeiro, o Auto-sync deste Brain é desligado", "Voltam ao lugar 3 rotinas", "Volta 1 linha", "fica no Brain 3" ].each { assert_includes shown, it }
    confirm :delete
    assert_redirected_to PAGE
    go_back!(jobs.last)
    assert_equal @before, @machine.picture
    visit
    assert_select "[data-switch-standing=returned]", text: /As rotinas dele voltaram ao lugar/
    assert_select "[data-switch-back] button[disabled]"
    assert_select "[data-command=brain2-switch]", text: "Usar o Brain 3"
    get "/configuracoes/instancia"
    assert_select "[data-instance-switch]", 0
  end

  test "what Brain 2 wrote since the import stops the first press, and offers to import again" do
    import_brain2
    @brain2.join("vault/RAW/2026/11/meetings/nova.md").write("# Nova\n")

    press :post
    assert_select "[data-switch-wrote]", text: /O Brain 2 gravou algo depois da importação.*importar de novo/m
    assert_select "[data-switch-wrote] a[href='/configuracoes/instancia/importar']", text: "Importar de novo"
    assert_select "input[name='gate[ticket]']", 0
    assert_select "[data-switch-refusal]", 0

    press :post, anyway: true
    assert_match(/\AO Brain 2 gravou algo depois da importação/, shown)
    confirm :post, anyway: true
    assert_redirected_to PAGE
    assert_equal 1, jobs.count
  end

  test "what changed between the reading and the yes is asked again" do
    import_brain2
    press :post
    @machine.install "com.segundo-cerebro.updatecheck"
    confirm :post

    assert_response :unprocessable_entity
    assert_includes shown, "Param 4 rotinas"
    assert_empty jobs
  end

  test "a switch that stopped in the middle says what is kept and what is on, and goes back from there" do
    import_brain2
    @machine.refuse << /bootout.*nightly/
    run = switch!
    visit

    assert_select "[data-switch-standing=halfway]", text: /A troca não terminou.*Guardado à parte: 1 rotina.*Ligado do Brain 2: 2 rotinas, 1 linha da agenda e a tela/m
    assert_select "[data-switch-standing=halfway] > div > p", 4, "an alert lays its children side by side: the sentences go in one"
    assert_select "#run_#{run.id}", text: /O sistema não deixou parar/
    assert_select "#run_#{run.id} [data-command=run-retry]", 1
    assert_select "[data-switch-use]", 0, "Tentar de novo is the one way on"
    @machine.refuse.clear
    press :delete
    confirm :delete
    assert_equal [ jobs.last, "run_launched" ], Approval.last.then { [ it.approvable.eventable, it.approvable.action ] }, "his yes is of the way back, not of what gave way"
    go_back!(jobs.last)
    assert_equal [ @before, "cancelado" ], [ @machine.picture, run.reload.status ]
  end

  test "a switch that stopped and was canceled can be asked again from the page" do
    import_brain2
    @machine.refuse << /bootout.*nightly/
    switch!.then { |run| acting_as(:owner) { run.cancel } }
    visit

    assert_select "[data-switch-standing=halfway]"
    assert_select "[data-switch-use] [data-command=brain2-switch]", 1
  end

  test "with the extension off the way back is still here, and nothing else" do
    import_brain2
    switch!
    turn_off "brain2_import"
    visit

    assert_response :success
    assert_select "a.tab[href='/configuracoes/instancia/importar/relatorio']", 0
    assert_select "[data-switch-use]", 0
    assert_select "[data-switch-standing=unseen]"
    press :delete
    confirm :delete
    go_back!(jobs.last)
    assert_equal @before, @machine.picture

    turn_off "brain2_import"
    FileUtils.rm_rf(Brain2::Aside.place)
    visit
    assert_response :not_found
  end

  test "Desinstalar says that Brain 2 is stopped, and whose word brings it back" do
    get "/configuracoes/instancia/desinstalar"
    assert_select "[data-uninstall-brain2]", 0
    import_brain2
    switch!
    get "/configuracoes/instancia/desinstalar"
    assert_select "[data-uninstall-brain2]", text: /volte para o Brain 2 antes de desinstalar/
  end

  test "no token presses either, whoever speaks, nor reads the page" do
    import_brain2
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }.token
    reset!
    %i[ get post delete ].each do |verb|
      on_a_mac { public_send(verb, PAGE, params: { quote: "pode trocar" }, headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }) }
      assert_includes 400..499, response.status, verb
    end
    assert_equal [ @before, 0 ], [ @machine.picture, jobs.count ]
  end

  private
    def visit = on_a_mac { get(PAGE) }.tap { assert_no_broken_text if response.successful? }
    def jobs = Run.where(kind: Brain2::Switch::KINDS).order(:id)
    def shown = gate_lines_shown.join("\n")

    def press(verb, **params)
      on_a_mac { public_send(verb, PAGE, params:, headers: STREAM) }
      assert_response :unprocessable_entity
    end

    def confirm(verb, **params)
      ticket = Nokogiri::HTML(response.body).at_css("input[name='gate[ticket]']")["value"]
      on_a_mac { public_send(verb, PAGE, params: { **params, gate: { ticket: } }, headers: STREAM) }
    end
end
