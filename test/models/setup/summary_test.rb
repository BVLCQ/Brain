require "test_helper"
require_relative "../../support/login_service"

# Pronto's rows (P8-04k): each step as its records are now, whatever the setup showed him before; what nobody tried said to be
# untried; and what waits for him. The agent's home, the memory's machine and the login service are all fakes.
class Setup::SummaryTest < ActiveSupport::TestCase
  include ConnectedAgent, SetupMemory

  setup do
    Harness.delete_all
    AccessToken.delete_all
    extensions(:hindsight).update!(enabled: false)
  end

  test "has a row for each step but the first and itself, with its place" do
    assert_equal %w[ voce sobre agente extensoes conectores maquina app planejamento ], summary.rows.map { it.step.key }
    turn_on "hindsight"
    assert_equal Setup.new.steps.map(&:key) - %w[ inicio pronto ], summary.rows.map { it.step.key }
  end

  test "tells who he is from his records, and that nobody said it" do
    assert_equal :missing, state(:voce), "he has no profile yet"
    acting_as(:owner) { Setup::Introduction.new(name: "Você da Silva-demo", called: Person.owner.name, role: "sócio-padeiro").save }
    assert_equal [ :settled, [ "Você da Silva-demo · sócio-padeiro.", "#{Shift.count} turnos de trabalho." ] ], tell(:voce)

    Shift.delete_all
    assert_equal [ :missing, "Nenhum turno de trabalho." ], [ state(:voce), facts(:voce).last ]
    Person.where(owner: true).update_all(owner: false)
    assert_equal [ :missing, "O Brain ainda não sabe quem é você." ], [ state(:voce), facts(:voce).first ]
  end

  test "tells a skipped step by its task while it is open, and as missing once it is closed or gone" do
    task = skip("sobre")
    assert_equal [ :skipped, task ], row(:sobre).then { [ it.state, it.task ] }
    acting_as(:owner) { task.close(how: "não preciso") }
    assert_equal [ :missing, nil ], row(:sobre).then { [ it.state, it.task ] }
    assert_includes summary.pending.map { it.step.key }, "sobre"

    task = skip("sobre")
    task.update_columns(link: nil)
    assert_equal :missing, state(:sobre)
  end

  test "keeps a skip's task in sight when its step went away with its extension" do
    turn_on "hindsight"
    task = skip("memoria")
    assert_empty summary.left_over
    turn_off "hindsight"
    assert_equal [ [ task ], false ], [ summary.left_over, summary.rows.any? { it.step.key == "memoria" } ]
    assert_equal summary.pending.size + 1, summary.pending_count
  end

  test "tells the profile's text, what waits to be applied, the draft at work and one that stopped" do
    introduce
    assert_equal [ :missing, [ "O seu perfil ainda não tem um texto sobre você." ] ], tell(:sobre)
    acting_as(:owner) { Setup::Answers.new(work: "Cuido da padaria").save }
    assert_equal [ :settled, "Você deu 1 documento, guardado em Documentos." ], [ state(:sobre), facts(:sobre).last ]

    run = draft_run("sobre", :queued)
    assert_equal [ :under_way, [ run ] ], [ state(:sobre), summary.following ]
    run.update_columns(status: Run::STATUSES[:failed])
    assert_equal [ :attention, [ "O último pedido ao agente parou antes do fim: veja o motivo e peça de novo" ] ], [ state(:sobre), needs(:sobre) ]
    assert_empty summary.following

    acting_as(:agent) { Profile.current.propose(about: "Padeiro", prov: "doc", source: "SRC-0901") }
    assert_equal [ "Uma proposta para o seu perfil espera você aplicar ou descartar" ], needs(:sobre)
    acting_as(:owner) { Profile.current.apply_proposal }
    assert_equal [ :settled, "O seu perfil tem um texto sobre você.", [] ], [ state(:sobre), facts(:sobre).first, needs(:sobre) ], "the draft that failed matters no more"
    acting_as(:owner) { Profile.current.revise(about: "") }
    assert_equal "O seu perfil ainda não tem um texto sobre você.", facts(:sobre).first
  end

  test "says an agent answered only once it did, and nothing of one he disconnected" do
    assert_equal [ :missing, [ "Nenhum agente conectado." ] ], tell(:agente)
    harness = connect_agent
    assert_equal :settled, state(:agente)
    assert_match(/\AClaude Code: conectado; respondeu ao teste em \d\d\/\d\d\/\d{4}\.\z/, facts(:agente).sole)

    Run.where(kind: Harness::Connectable::RUN_KINDS).update_all(status: Run::STATUSES[:canceled])
    assert_equal [ "Claude Code: conectado, mas nenhum teste chegou ao fim ainda." ], facts(:agente)
    acting_as(:owner) { harness.reload.disconnect }
    assert_equal [ :missing, [ "Nenhum agente conectado." ] ], tell(:agente)
  end

  test "tells a test at work and one that stopped, beside what still stands" do
    harness = connect_agent
    acting_as(:owner) { harness.start_test(url: ConnectedAgent::URL) }
    assert_equal [ :under_way, Run.last ], [ state(:agente), summary.following.sole ]
    Run.last.update_columns(status: Run::STATUSES[:failed])
    assert_equal [ :attention, [ "Claude Code: o último trabalho parou num erro. Veja o motivo" ] ], [ state(:agente), needs(:agente) ]
    assert_match "conectado", facts(:agente).first
    assert_equal [ "/configuracao/agente?agente=claude-code" ], paths(:agente)
  end

  test "leads to the agent whose job stopped or left something, and not to the one that works" do
    connect_agent
    codex = Harness.create!(slug: "codex", name: "Codex", agent_kind: "codex")
    run = acting_as(:owner) { Run.start(:harness_connect, arguments: { "harness" => codex.id, "url" => ConnectedAgent::URL }) }
    run.update_columns(status: Run::STATUSES[:failed])
    assert_equal [ [ "Codex: o último trabalho parou num erro. Veja o motivo" ], [ "/configuracao/agente?agente=codex" ] ], [ needs(:agente), paths(:agente) ]
    assert_equal "codex", Setup::AgentChoice.new("codex").key
    assert_equal "claude-code", Setup::AgentChoice.new.key, "without the address the step opens on the one that works"
  end

  test "says of an agent of another kind only that its token was used, or was not" do
    token = acting_as(:owner) { AccessToken.issue(name: "Agente do notebook", scopes: %w[ read ], origin: Harness::Roster::OTHER) }
    assert_equal [ :settled, [ "Outro agente: o token existe, e ninguém o usou ainda." ] ], tell(:agente)
    token.update_columns(last_used_at: Time.utc(2026, 12, 20, 15))
    assert_equal [ "Outro agente: usou o token dele em 20/12/2026." ], facts(:agente)
    acting_as(:owner) { token.revoke }
    assert_equal :missing, state(:agente)
  end

  test "names the extensions that are on and the ones that are off, as they are now" do
    turn_on "granola"
    assert_equal :nothing, state(:extensoes)
    assert_match(/\ALigadas: .*Granola.*\.\z/, facts(:extensoes).first)
    turn_off "granola"
    assert_match(/\ADesligadas: .*Granola.*\.\z/, facts(:extensoes).last)
    assert_no_match(/Brain 2/, facts(:extensoes).join)
    Extension.on.find_each { it.update!(enabled: false) }
    assert_equal "Nenhuma extensão ligada.", facts(:extensoes).first
  end

  test "tells each source by what became of it: unread, switched off, with no tools, failing, stopped" do
    Source.delete_all
    Repository.delete_all
    turn_on "google"
    assert_equal [ :missing, [ "Nenhuma fonte na lista: nada é lido." ] ], tell(:conectores)

    gmail = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-demo", read_tools: [ "mcp__google__ler" ]) }
    assert_equal [ :settled, [ "1 na lista: caixa-demo.", "O que o agente lê espera você conectar um." ] ], tell(:conectores)
    connect_agent
    assert_equal "O seu agente ainda não leu nenhuma.", facts(:conectores).last
    gmail.update_columns(last_pulled_at: Time.current)
    assert_equal [ "1 na lista: caixa-demo." ], facts(:conectores)

    gmail.update_columns(consecutive_failures: 2)
    assert_equal [ :attention, [ "A leitura falhou nas últimas vezes: caixa-demo" ] ], [ state(:conectores), needs(:conectores) ]
    assert_equal [ "/configuracoes/fontes" ], paths(:conectores), "where the error is"
    gmail.update_columns(enabled: false)
    assert_equal [ :settled, "Você parou a leitura de 1." ], [ state(:conectores), facts(:conectores).last ]
    gmail.update_columns(enabled: true, consecutive_failures: 0)

    turn_on "slack"
    acting_as(:owner) { Source.add(kind: "slack", key: "canal-demo") }
    assert_equal [ "Faltam os nomes das ferramentas para ler: canal-demo" ], needs(:conectores)
    assert_equal [ "/configuracoes/fontes" ], paths(:conectores)
    turn_off "slack"
    assert_equal [ "1 fonte está parada: a extensão dela está desligada" ], needs(:conectores)
    assert_equal [ "/configuracao/conectores" ], paths(:conectores), "where the extension is turned on"
    turn_off "google"
    assert_equal [ :attention, "Nenhuma fonte na lista: nada é lido." ], [ state(:conectores), facts(:conectores).first ]
  end

  test "does not say that nothing is read while a watched document is" do
    Source.delete_all
    Repository.delete_all
    turn_on "google"
    document = acting_as(:owner) { Source.add(kind: Source::WATCHED_KIND, key: "documento-demo") }
    assert_equal [ :missing, [ "Nenhuma fonte na lista." ] ], tell(:conectores)
    document.update_columns(enabled: false)
    assert_equal [ "Nenhuma fonte na lista: nada é lido." ], facts(:conectores)
  end

  test "names six sources and counts the rest" do
    Source.delete_all
    Repository.delete_all
    turn_on "google"
    acting_as(:owner) { ("a".."h").each { |key| Source.add(kind: "gmail", key:) } }
    assert_equal "8 na lista: a, b, c, d, e, f e mais 2.", facts(:conectores).first
  end

  # What Memória's own step says of each standing (memory_choice_test has the whole matrix).
  { [ :queued, false ] => [ :under_way, "O trabalho da memória está em andamento." ], [ :failed, false ] => [ :attention, "O último trabalho da memória parou num erro." ],
    [ :running, false ] => [ :attention, "O trabalho da memória parou no meio." ], [ :canceled, false ] => [ :attention, "O último trabalho da memória foi cancelado." ],
    [ :succeeded, true ] => [ :settled, "O servidor respondeu agora." ], [ :succeeded, false ] => [ :attention, "Instalada, mas o servidor não respondeu agora." ]
  }.each do |(status, answers), (state, words)|
    test "with the memory's last job #{status} and its server #{answers ? "answering" : "silent"}, it is #{state}" do
      turn_on "hindsight"
      choose "embed"
      run = memory_run(status)
      server_started if status == :succeeded
      @hindsight_up = answers

      assert_equal [ state, [ "Modo: embed.", words ] ], tell(:memoria)
      assert_equal state == :under_way ? [ run ] : [], summary.following
      assert_equal state == :attention, needs(:memoria).any?
    end
  end

  test "tells memory not chosen, not installed, and off by his choice" do
    turn_on "hindsight"
    MemorySetup.delete_all
    assert_equal [ :missing, [ "Nenhum modo escolhido." ] ], tell(:memoria)
    choose "embed"
    assert_equal [ :missing, "Escolhida, mas ainda não instalada neste computador." ], [ state(:memoria), facts(:memoria).last ]
    choose "none"
    assert_equal [ :settled, [ "Desligada, como você escolheu: a busca usa os seus registros e documentos." ] ], tell(:memoria)
  end

  test "says text leaves the machine only while memory works, and that it will before that" do
    turn_on "hindsight"
    acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "openai", "key" => "chave-demo-0012" } }) }
    will = "Vai sair texto desta máquina para openai, quando a memória funcionar."
    assert_equal [ "Escolhida, mas ainda não instalada neste computador.", will ], facts(:memoria).last(2)
    run = memory_run(:failed)
    assert_equal will, facts(:memoria).last
    run.update_columns(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    server_started
    assert_equal "Sai texto desta máquina para openai.", facts(:memoria).last
    @hindsight_up = false
    assert_equal will, facts(:memoria).last
  end

  test "tells when Auto-sync runs, and that it does not with no time and no shift" do
    assert_equal [ :nothing, [ "O Auto-sync está desligado.", "Neste computador o Brain não liga sozinho: abra pelo ícone." ] ], tell(:maquina)
    auto_sync enabled: true
    assert_equal "O Auto-sync roda antes do primeiro turno do dia.", facts(:maquina).first
    auto_sync enabled: true, times: %w[ 08:40 17:00 ]
    assert_equal "O Auto-sync roda às 08:40 e 17:00.", facts(:maquina).first
    auto_sync enabled: true, times: []
    Shift.delete_all
    assert_equal [ :attention, [ "Dar um horário ao Auto-sync, ou desligá-lo" ] ], [ state(:maquina), needs(:maquina) ]
    assert_equal :nobody, summary.reader
    connect_agent
    assert_equal :asked, summary.reader, "no round is coming"
    auto_sync enabled: true, times: %w[ 08:40 ]
    assert_equal :rounds, summary.reader
  end

  test "tells what the next login does, and what the last check found" do
    @health_machine.login_start = login = LoginService.new(@health_machine.data_dir.join("home")).login_start
    assert_equal "O Brain abre junto com o sistema.", facts(:maquina).last
    @health_machine.system_name = "wsl"
    assert_equal "O Brain abre quando o WSL2 abre.", facts(:maquina).last
    login.change(false)
    assert_equal "O Brain abre só pelo ícone.", facts(:maquina).last

    run = acting_as(:owner) { Setup::MachineCheck.start }
    assert_equal [ :under_way, [ run ] ], [ state(:maquina), summary.following ]
    run.steps.first.update_columns(state: Run::Step::STATES[:warned])
    run.update_columns(status: Run::STATUSES[:succeeded], finished_at: Time.utc(2026, 12, 20, 15))
    assert_equal "A última conferência, em 20/12/2026, achou algo para você ver.", facts(:maquina).last
  end

  test "counts the plan as it stands, and tells the draft that waits and the ask that stopped" do
    assert_equal :settled, state(:planejamento)
    assert_match(/\A#{Goal.count} objetivos, #{Project.count} projetos? e #{Deliverable.count} entregáve/, facts(:planejamento).sole)
    run = draft_run("planejamento", :succeeded, "draft" => { "standing" => "waiting", "goals" => [] })
    assert_equal [ :attention, [ "Um rascunho do agente espera você ler" ] ], [ state(:planejamento), needs(:planejamento) ]
    run.update_columns(arguments: run.arguments.merge("draft" => { "standing" => "discarded", "goals" => [] }))
    assert_equal :settled, state(:planejamento)

    [ Goal, Project, Deliverable ].each { |model| model.define_singleton_method(:count) { |*| 0 } }
    Goal.define_singleton_method(:exists?) { |*| false }
    assert_equal [ :missing, [ "Nenhum objetivo ainda." ] ], tell(:planejamento)
    draft_run("planejamento", :failed)
    assert_equal :attention, state(:planejamento)
  ensure
    [ Goal, Project, Deliverable ].each { it.singleton_class.remove_method(:count) if it.singleton_methods(false).include?(:count) }
    Goal.singleton_class.remove_method(:exists?) if Goal.singleton_methods(false).include?(:exists?)
  end

  private
    def summary = Setup::Summary.new(Setup.new)
    def row(key) = summary.rows.find { it.step.key == key.to_s }
    def state(key) = row(key).state
    def facts(key) = row(key).facts
    def needs(key) = row(key).needs.map(&:text)
    def paths(key) = row(key).needs.map(&:path)
    def tell(key) = row(key).then { [ it.state, it.facts ] }

    def turn_on(name) = acting_as(:owner) { Extension.turn_on(name) }
    def turn_off(name) = acting_as(:owner) { Extension.find_by!(name:).turn_off }
    def skip(key) = acting_as(:owner) { Setup::Skip.new(Setup::CORE.find { it.key == key }).open }
    def introduce = acting_as(:owner) { Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save }
    def auto_sync(**settings) = Preference.current.update!(auto_sync: settings.stringify_keys)

    def draft_run(step, status, more = {})
      acting_as(:owner) { Run.start(:setup_draft, arguments: { "step" => step, "originals" => [ "SRC-0901" ] }) }.tap do |run|
        run.update_columns(status: Run::STATUSES.fetch(status), arguments: run.arguments.merge(more))
      end
    end
end
