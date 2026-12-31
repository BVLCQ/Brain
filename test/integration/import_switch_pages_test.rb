require "test_helper"
require_relative "../support/switching"

# A troca e a volta (P9-03a, the owner's pick A of `imp-troca`): what the page says before, while and after, the two gates, and who opens it.
class ImportSwitchPagesTest < ActionDispatch::IntegrationTest
  include Switching, GateLines, ConnectedAgent

  PAGE = "/configuracoes/instancia/importar/troca"
  STREAM = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1#{PAGE}" }.freeze

  setup { get dev_session_path }

  test "before a report there is only what to do first, and the way back is in sight" do
    visit

    assert_select ".tab-active", text: "3. A troca e a volta"
    assert_select "[data-switch-held=no_report]", text: /Primeiro importe e confira/
    assert_select "[data-command=brain2-switch]", 0
    assert_select "[data-switch-back] button[disabled]", text: "Voltar para o Brain 2"
    assert_select "[aria-keyshortcuts][disabled]", 0, "a key presses only what works"
    assert_select "[data-switch-standing]", 0
    assert_empty @machine.calls, "nothing of this computer is read to draw it"
  end

  test "switches on his yes, says one line per step and which one is on, and goes back" do
    import_brain2
    get "/configuracoes/instancia/importar/relatorio"
    assert_select "a[href='#{PAGE}']", text: "Usar o Brain 3…"
    visit
    assert_select "[data-switch-use] li", 6
    assert_select "[data-switch-use]", text: /passam a se chamar “Brain”.*A memória deste Brain, feita só do que está nele.*O que custa espera outro sim seu/m
    assert_select "[data-switch-use]", text: /ainda não/, count: 0
    assert_empty @machine.calls

    press :post
    [ "um backup deste Brain", "Param 3 rotinas do Brain 2", "com.segundo-cerebro.idle.plist", "Sai 1 linha do Brain 2 da agenda", "Fecha a tela do Brain 2", "Auto-sync deste Brain está desligado",
      "O app passa a se chamar “Brain”", "Sai do lugar 1 ícone do Brain 2", "o celular também", "“brain” passa a ser deste Brain", "não escreve na pasta do Brain 2", "põe tudo de volta no lugar" ].each { assert_includes shown, it }
    assert_equal [ @before, 0 ], [ @machine.picture, jobs.count ], "nothing before his yes"

    confirm :post
    assert_redirected_to PAGE
    assert_equal [ "brain2.switch", "run_launched" ], Approval.last.then { [ it.command, it.approvable.action ] }
    visit
    assert_select "#run_#{jobs.sole.id} li", 6
    assert_select "#run_#{jobs.sole.id}", text: /Pode sair desta tela/
    assert_select "[data-switch-back] button[disabled]"
    assert_select "[aria-keyshortcuts][disabled]", 0

    switch!(jobs.sole)
    visit
    assert_select "[data-switch-back] button[aria-keyshortcuts=v]:not([disabled])"
    assert_select "[data-switch-standing=alone]", text: /Só este Brain.*Guardado à parte: 3 rotinas, 1 linha da agenda, 1 ícone e o comando dele.*Auto-sync deste Brain está desligado/m
    assert_select "[data-switch-use]", 0
    assert_select "#run_#{jobs.sole.id} li[data-state=feito]", 5
    assert_select "#run_#{jobs.sole.id} li[data-state=pulado]", text: /Nenhuma extensão de memória está ligada/
    assert_select "[data-switch-memory=unprovided] + a[aria-keyshortcuts=m][href='/configuracoes/memoria#memory-bancos']", text: "Abrir Memória"
    get "/configuracoes/instancia"
    assert_select "[data-instance-switch] a[href='#{PAGE}']"

    acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
    visit
    press :delete
    [ "Primeiro, o Auto-sync deste Brain é desligado", "Voltam ao lugar 3 rotinas", "Volta 1 linha", "O app volta a se chamar “Brain 3”", "Volta ao lugar 1 ícone do Brain 2", "“brain” volta a ser do Brain 2", "O que você fez neste Brain fica nele" ].each { assert_includes shown, it }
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

  test "who switched before the agents' part completes it from here, with its own gate, and is told what was left" do
    config = Pathname(@harness_machine.root).join(".claude.json")
    config.write(JSON.pretty_generate("mcpServers" => { "brain" => { "command" => "#{@brain2}/brain", "args" => [ "mcp" ] } }))
    connect_agent
    import_brain2
    switch!
    assert_equal %w[ brain ], JSON.parse(config.read)["mcpServers"].keys
    visit
    assert_select "[data-switch-use]", 0
    assert_select "[data-switch-waiting]", 0
    assert_select "[data-switch-away]", text: /o registro dele em 1 agente/
    get "/configuracoes/instancia"
    assert_select "dd.font-mono", text: "brain"

    config.write(JSON.pretty_generate("mcpServers" => { "brain" => { "command" => "#{@brain2}/brain", "args" => [ "mcp" ] } }))
    connect_agent
    journal = Brain2::Aside.place.join("0001/journal.json")
    journal.write(JSON.generate(JSON.parse(journal.read).except("agents", "agents_at")))
    visit
    assert_select "[data-switch-standing=alone] [data-switch-waiting]", text: "Falta trocar nos agentes: Claude Code."
    assert_select "[data-switch-use] h2", text: "Completar a troca"
    assert_select "[data-switch-use] li", 0
    assert_select "[data-command=brain2-switch]", text: "Completar a troca"
    get "/configuracoes/instancia"
    assert_select "dd.font-mono", text: "brain3"

    visit
    press :post
    assert_select "[data-gate-act]", text: "Completar a troca"
    assert_select "dialog button[type=submit]", text: /Completar a troca/
    assert_select "[data-gate-warning]", text: /O servidor do Brain 2 só lia\. O deste Brain também escreve/
    [ "O Brain não encontrou nada do Brain 2 ligado neste computador.", "Em 1 agente, este Brain passa a se chamar “brain”", "“Claude Code”", "Sai de 1 agente o registro do Brain 2" ].each { assert_includes shown, it }
    confirm :post
    config.write(config.read.sub('"type": "stdio"', '"type": "outro"'))
    switch!(jobs.last)
    visit
    assert_select "[data-switch-left]", text: "Claude Code está como estava: o registro deste Brain foi mudado à mão."
    assert_select "[data-switch-left-way]", 0

    config.write(config.read.sub('"type": "outro"', '"type": "stdio"'))
    Harness::TokenFile.new(slug: "claude-code", home: Harness.machine.home).write("token-do-outro-brain-da-padaria-demo") # secret-scan: allow
    visit
    assert_select "[data-switch-left]", text: "Claude Code está como estava: a conexão dele é de outro Brain, ou este não consegue provar que é dele."
    assert_select "[data-switch-left-way]", text: "Para usar neste Brain um agente que é de outro, conecte-o em Agentes."
    assert_select "[data-switch-use]", 0, "nothing more to complete"
  end

  test "after the way back says which agent's entry is still kept and what to do, and goes back again for that alone" do
    config = Pathname(@harness_machine.root).join(".claude.json")
    config.write(JSON.pretty_generate("mcpServers" => { "brain" => { "command" => "#{@brain2}/brain", "args" => [ "mcp" ] } }))
    connect_agent
    import_brain2
    before = config.read
    visit
    press :post
    assert_select "[data-gate-act]", text: "Usar o Brain 3 no lugar do Brain 2"
    assert_includes shown, "Só espera o que você mudar à mão até lá"
    switch!
    whole = config.read
    config.write(whole.sub('"type": "stdio"', '"type": "outro"'))
    press :delete
    [ "“Claude Code” fica como está, e o registro do Brain 2 dele continua guardado aqui", "desconecte-o em Agentes" ].each { assert_includes shown, it }
    go_back!

    visit
    assert_select "[data-switch-standing=returned_short] [data-switch-owed=changed]", text: /\AO registro do Brain 2 em Claude Code continua guardado aqui: o registro deste Brain foi mudado à mão\. Desfaça essa mudança.*use “Voltar para o Brain 2” de novo\.\z/
    assert_select "[data-switch-lost]", text: "Falta: o registro dele em 1 agente."
    assert_select "[data-switch-back]", text: /Falta devolver o que ainda está guardado aqui, e este botão faz só isso/
    assert_select "[data-switch-back] button[aria-keyshortcuts=v]:not([disabled])"
    on_a_mac { get "/configuracoes/instancia" }
    assert_select "[data-instance-switch]", text: /O Brain 2 já voltou, mas algo dele não pôde voltar ao lugar/
    get "/configuracoes/instancia/desinstalar"
    assert_select "[data-uninstall-brain2]"
    assert_select "[data-uninstall-delete-brain2]", text: /só existe aqui: o registro dele em 1 agente/
    assert_select "[data-uninstall-delete-brain2] input[type=checkbox]:not([checked])"

    config.write(whole)
    visit
    assert_select "[data-switch-owed=ready]", text: /já pode voltar/
    press :delete
    assert_includes shown, "O resto já voltou antes."
    assert_includes shown, "o que é do “brain” volta a valer para o Brain 2, cujo servidor só lê"
    [ "Auto-sync deste Brain é desligado", "rotinas do Brain 2, como estavam", "crontab" ].each { assert_not_includes shown, it }
    confirm :delete
    go_back!(jobs.last)
    visit
    assert_select "[data-switch-standing=returned]"
    assert_select "[data-switch-owed]", 0
    assert_select "[data-switch-back] button[disabled]"
    assert_equal before, config.read
  end

  test "Desinstalar lets what is kept of Brain 2 go with the data only by a yes of its own" do
    import_brain2
    switch!
    asked = -> { post "/configuracoes/instancia/desinstalar", params: { uninstall: { items: %w[ service ], delete_data: "1", confirmation: "x", **it } } }
    asked.call({})
    assert_select "[data-uninstall-errors]", text: /marque que isso também pode ser apagado/
    asked.call({ delete_brain2: "1" })
    assert_select "[data-uninstall-errors]", text: /digite o nome da pasta/
    assert_select "[data-uninstall-errors]", text: /marque que isso também/, count: 0
    assert_select "[data-uninstall-delete-brain2]", text: /3 rotinas, 1 linha da agenda, 1 ícone e o comando dele/
    Brain2::Aside.place.join("0001/journal.json").write("{")
    get "/configuracoes/instancia/desinstalar"
    assert_select "[data-uninstall-delete-brain2]", text: /não consegue ler/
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
    assert_select "[data-uninstall-brain2]", text: /guarda o que tirou do lugar do Brain 2.*volte para ele antes de desinstalar/m
  end

  test "says what of the names is missing, what was left and why, and when what is kept can go back" do
    import_brain2
    other = @machine.install_icon("Brain", id: nil, into: Pathname(@harness_machine.root).join("Applications"))
    switch!
    visit
    assert_select "[data-switch-names-left=icon_held]", text: /O app continua a se chamar “Brain 3”.*Completar a troca/
    assert_select "[data-switch-names-waiting]", 0
    assert_select "[data-switch-use]", 0

    FileUtils.rm_rf(other)
    visit
    assert_select "[data-switch-names-waiting]", text: "Falta trocar o nome do app, do ícone ou do comando."
    assert_select "[data-switch-use] h2", text: "Completar a troca"
    switch!
    visit
    assert_select "[data-switch-names-waiting], [data-switch-names-left], [data-switch-use]", 0

    theirs = @machine.install_icon("Brain", id: nil)
    go_back!
    visit
    assert_select "[data-switch-standing=returned_short] [data-switch-names-left=icon_occupied]", text: /“Brain”, do Brain 2, continua guardado aqui/
    assert_select "[data-switch-names-ready]", 0
    FileUtils.rm_rf(theirs)
    visit
    assert_select "[data-switch-names-ready]", text: /já pode voltar/
    go_back!
    visit
    assert_select "[data-switch-standing=returned]"
  end

  test "the gate, the step and the page say what is true of this Brain's icon" do
    import_brain2
    apps, system = %w[ Applications System/Applications ].map { Pathname(@harness_machine.root).join(it) }
    # None: the switch makes one, and the way back takes it.
    FileUtils.rm_rf(apps.join("Brain 3.app"))
    visit
    press :post
    assert_select "[data-gate-act]"
    assert_includes shown, "a troca faz um para este Brain, chamado “Brain”"
    confirm :post
    switch!(jobs.last)
    visit
    assert_select "#run_#{jobs.last.id}", text: /Este Brain estava sem ícone, e a troca fez um para ele/
    assert_select "[data-switch-icon], [data-switch-names-waiting]", 0
    press :delete
    assert_includes shown, "Sai o ícone que a troca fez para este Brain"
    go_back!

    # The window he installed opens it.
    window = @machine.install_window
    visit
    press :post
    assert_includes shown, "quem o abre é a janela que você instalou pelo navegador"
    run = switch!
    visit
    assert_select "#run_#{run.id}", text: /quem o abre é a janela/
    assert_select "[data-switch-icon=window]", text: /Este Brain não tem ícone próprio neste computador/
    assert_select "[data-switch-use]", 0
    go_back!
    FileUtils.rm_rf(window)

    # In the system's folder, closed to this Brain.
    system.join("Brain.app").rename(apps.join("Brain.app"))
    @machine.install_icon("Brain 3", id: Brain::Launcher::Icon::BUNDLE_ID)
    system.chmod(0o555)
    visit
    press :post
    assert_includes shown, "O ícone deste Brain continua “Brain 3”, e abre este Brain: o sistema não deixa o Brain mudar o nome dele"
    run = switch!
    visit
    assert_select "#run_#{run.id}", text: /O ícone deste Brain continua “Brain 3”/
    assert_select "[data-switch-names-left=icon_closed]", text: /Dê a ele o nome “Brain” você mesmo/
    assert_select "[data-switch-use] h2", text: "Completar a troca"
    system.chmod(0o755)
    switch!
    system.chmod(0o555)
    go_back!
    visit
    assert_select "[data-switch-standing=returned_short]", text: /Falta só acertar algo deste Brain/
    assert_select "[data-switch-names-left=icon_closed_back]", text: /O ícone deste Brain continua “Brain”, e abre este Brain, não o Brain 2/
    assert_select "[data-switch-lost], [data-switch-names-ready]", 0
    assert_select "[data-switch-back]", text: /Falta só o que a troca mudou neste Brain/
    on_a_mac { get "/configuracoes/instancia" }
    assert_select "[data-instance-switch]", text: /Falta só acertar algo que a troca mudou neste Brain/
    system.chmod(0o755)
    go_back!
    visit
    assert_select "[data-switch-standing=returned]"
  ensure
    system&.chmod(0o755)
  end

  test "the page says when the icon that the switch makes is still missing" do
    import_brain2
    apps = Pathname(@harness_machine.root).join("Applications")
    FileUtils.rm_rf(apps.join("Brain 3.app"))
    apps.chmod(0o555)
    switch!
    visit
    assert_select "[data-switch-icon=make]", text: "Este Brain está sem ícone, e falta fazer o dele."
    assert_select "[data-switch-use] h2", text: "Completar a troca"
  ensure
    apps&.chmod(0o755)
  end

  test "a command that the switch made and could not take out is said to be this Brain's" do
    import_brain2
    command = Pathname(@harness_machine.root).join(".local/bin/brain").tap(&:delete)
    switch!
    command.dirname.chmod(0o555)
    go_back!
    visit
    assert_select "[data-switch-names-left=command_undone]", text: /O comando “brain”, que a troca fez para este Brain, continua neste computador/
    assert_select "[data-switch-lost], [data-switch-names-ready]", 0
    assert_select "[data-switch-back] button[aria-keyshortcuts=v]:not([disabled])"
    get "/configuracoes/instancia/desinstalar"
    assert_select "[data-uninstall-brain2]", 0
  ensure
    command&.dirname&.chmod(0o755)
  end

  test "Instância says that Brain 2 is stopped only while it is" do
    import_brain2
    card = -> { on_a_mac { get "/configuracoes/instancia" }; css_select("[data-instance-switch]").text.squish }
    switch!
    assert_match(/Brain 2 parado/, card.call)

    @machine.install "com.segundo-cerebro.idle"
    assert_match(/Troca do Brain 2.*está ligado de novo/, card.call)
    @health_machine.installed = false
    assert_match(/Troca do Brain 2.*não consegue ver agora/, card.call)
  end

  test "Desinstalar says nothing of routines when none is kept" do
    install_nothing_but_the_screen
    import_brain2
    switch!
    assert_predicate Brain2::Aside.current, :open?
    get "/configuracoes/instancia/desinstalar"
    assert_select "[data-uninstall-brain2]", 0
  end

  test "after the way back says when what went back is gone or off" do
    import_brain2
    switch!
    go_back!
    @machine.agents.children.each(&:delete)
    visit
    assert_select "[data-switch-standing=returned_short]", text: /voltaram.*mas nem tudo do Brain 2 está no lugar e ligado agora.*Falta: 3 rotinas/m
  end

  test "a checkout with something kept opens the page, asks this computer for nothing and offers no yes" do
    import_brain2
    switch!
    @health_machine.installed = false
    @machine.calls.clear
    visit
    assert_select "[data-switch-standing=unseen]"
    press :delete
    assert_select "input[name='gate[ticket]']", 0
    assert_select "[data-switch-refusal]", text: /só funciona num Brain instalado/
    assert_empty @machine.calls
  end

  test "no copy and no restore begins between what the ticket is compared with and the start" do
    import_brain2
    { post: :start, delete: :start_back }.each do |verb, start|
      press verb
      held = nil
      just_before(Brain2::Switch, start) { held = Run::Lock.kind_held?(Backup::KIND) }
      confirm verb
      assert held, verb
      switch!(jobs.last)
    end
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

  test "with a memory whose extension is broken the page opens, says so, and goes back on his yes" do
    import_brain2
    switch!(start_switch.tap { skip_the_copy(it) })
    official = use_memory_of("Soro::Sumiu")
    visit
    assert_select "[data-switch-memory=unseen]", text: /confira em Configurações › Extensões/
    assert_select "[data-switch-memory] + a", 0, "Memória asks the same extension"
    press :delete
    assert_includes shown, I18n.t("brain2_switch.way_back.memory_unseen")
    confirm :delete
    assert_equal "concluido", go_back!(jobs.last).status
  ensure
    Brain::Extensions.registry = official if official
  end

  test "a memory that changed after he read the gate, either way, asks him again" do
    import_brain2
    on = -> { acting_as(:owner) { Extension.turn_on("hindsight") } }
    press :post
    assert_includes shown, I18n.t("brain2_switch.memory.gate.unprovided")
    on.call
    confirm :post
    assert_response :unprocessable_entity
    assert_empty jobs
    switch!

    press :delete
    Run.create!(kind: "memory_rebuild", status: Run::STATUSES[:queued], presence: "owner", actor_kind: "owner", arguments: {})
    confirm :delete
    assert_response :unprocessable_entity
    assert_equal 1, jobs.count
  end

  private
    def install_nothing_but_the_screen
      @machine.agents.children.each(&:delete)
      @machine.loaded.clear
      @machine.crontab = nil
      FileUtils.rm_rf(@machine.apps)
      @machine.instance.short_command_path.delete
    end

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
