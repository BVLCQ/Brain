require "test_helper"

# A round of the Auto-sync (P4-11a; spec/07 §5; G-05, G-06, D-10, F-08, L-11): the nine steps in the spec's order, each
# isolated and speaking as the system whatever voice started the round, each ending with its result in words or skipped
# with the reason; the agent step, which mints the round's `unattended` token, starts the first connected restrictable agent
# on `update` under Harness::Restriction from a folder of Brain's, with no bypass flag, records the session and the
# denials as questions (P4-10), and revokes the token; with no agent, a warning and the round goes on. Who may start a
# round is the kind's class (ADR-0003). In a fake home (FakeHarnessMachine), whose answer stands in for the agent.
class AutoSync::RoundTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, GitFixtures, ConnectedAgent, QuietWatchMachine

  URL = FakeHarnessMachine::URL
  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"
  DENIED = { "tool_name" => "mcp__slack__read_channel", "tool_input" => { "channel" => "C0123" } }.freeze
  STEPS = %w[ services repositories agent focus folders memory exports backup brief update ].freeze

  setup do
    stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]")
  end

  test "defines the round as an isolated routine of ten steps in the spec's order, each labelled, speaking as the system" do
    kind = Run.kinds.fetch("auto_sync")

    assert kind.isolated?
    assert kind.system_voice?
    assert_not kind.in_person?
    assert_equal "owner_act", kind.as
    assert_equal STEPS, kind.steps.map(&:key)
    assert_equal %w[ Serviços Repositórios Agente Foco Pastas\ no\ Drive Memória Exportações Backup Resumo\ do\ dia Atualização ], STEPS.map { kind.label(it) }
    assert_equal [ "git_repos", "focus", "opportunity_drive", "hindsight" ], kind.steps.map(&:owner).compact
    assert_equal [ false, true ], [ kind[:agent].idempotent, kind[:services].idempotent ], "a session may not run again after a crash in its middle"
    assert_equal "Rodada do Auto-sync", kind.title
    assert_match(/Id desta rodada: run-91\. Uma dúvida nova vira brain_review\.ask, com run run-91\.\z/, AutoSync.prompt(Run.new(id: 91)))
    assert_includes AutoSync.prompt(Run.new(id: 91)), Brain::SkillPack.text(Brain::SkillPack.find("update"))
  end

  test "starts a round for the owner and for a relay with his words, never for an agent alone or the routine itself" do
    run = acting_as(:owner) { AutoSync.start_now(prov: "declarado") }

    assert_equal "auto_sync", run.kind
    assert_equal STEPS, run.steps.map(&:key)
    assert_equal [ "owner", "owner", "declarado" ], [ run.presence, run.actor_kind, run.events.sole.prov ]
    assert_enqueued_with job: Run::ExecutionJob, args: [ run ]

    run.update!(status: Run::STATUSES[:succeeded])
    acting_as(:relay) { AutoSync.start_now }
    assert_equal [ "agent", "pode registrar" ], Run.where(kind: AutoSync::KIND).last.then { [ it.presence, it.quote ] }
    Run.where(kind: AutoSync::KIND).last.update!(status: Run::STATUSES[:succeeded])

    acting_as(:agent) { assert_raises(Brain::Error::GateRequired) { AutoSync.start_now } }
    acting_as(:unattended) { assert_raises(Brain::Error::ForbiddenPresence) { AutoSync.start_now } }
    assert_equal 2, Run.where(kind: AutoSync::KIND).count
  end

  test "refuses a second round while one is under way, and lets one start again once the other ended or was interrupted" do
    run = acting_as(:owner) { AutoSync.start_now }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { AutoSync.start_now } }
    assert_equal "Uma rodada do Auto-sync já está rodando: espere ela terminar.", error.message

    run.update!(status: Run::STATUSES[:succeeded])
    acting_as(:owner) { AutoSync.start_now }
    assert_equal 2, Run.where(kind: AutoSync::KIND).count

    Run.where(kind: AutoSync::KIND).last.update!(status: Run::STATUSES[:running])
    acting_as(:owner) { AutoSync.start_now } # an interrupted round, which no process holds, keeps no other from starting
    assert_equal 3, Run.where(kind: AutoSync::KIND).count
  end

  test "starters racing for a round leave one: the check and the start hold the kind's lock together" do
    rounds, refusals = [], []
    starters = 2.times.map do
      Thread.new do
        acting_as(:owner) do
          begin
            rounds << AutoSync.start_now
          rescue Brain::Error::Validation => refused
            refusals << refused
          end
        end
      end
    end
    starters.each(&:join)

    assert_equal [ 1, 1 ], [ rounds.size, refusals.size ]
    assert_equal [ I18n.t("auto_sync.refusals.running") ], refusals.map(&:message), "the second starter finds the first one's round"
    assert_equal 1, Run.where(kind: AutoSync::KIND).count
  end

  test "runs every step but the agent's with no agent available, says so, and ends concluído with the words of each step" do
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false)
    run = acting_as(:owner) { AutoSync.start_now }
    assert_difference -> { Narrative.where(kind: "brief").count }, 1 do
      run.execute_now
    end

    run.reload
    assert run.succeeded?
    assert_equal %w[ feito pulado aviso pulado pulado pulado pulado pulado feito feito ], run.steps.map(&:state)
    assert_equal [ "agente indisponível: nenhum agente conectado em Agentes", "Memória desligada: nenhum serviço a ver.",
      "extensão Repositórios git desligada: nada a buscar", "extensão Foco desligada: nada a tirar da agenda",
      "extensão Pastas no Drive desligada: nenhuma pasta para criar no Drive",
      "Memória desligada: nada a sincronizar.", "Nenhum objetivo exportado: nada a atualizar.",
      "O backup semanal está desligado em Portas: nada a copiar.", "Resumo do dia escrito.", "Brain na versão mais nova." ],
      %w[ agent services repositories focus folders memory exports backup brief update ].map { |key| run.steps.find { it.key == key }.message }
    assert_empty run.events.where(action: "run_step_failed")
    assert_equal %w[ run_launched ] + %w[ run_step_started run_step_done ] * 9 + %w[ run_step_started run_succeeded ], run.events.order(:id).pluck(:action)
    assert_equal [ "system" ], run.events.where(action: "run_step_started").pluck(:presence).uniq
    brief = Narrative.latest("brief")
    assert_equal [ "Sem novidades desde a última sincronização.", Current.today ], [ brief.body, brief.written_on ]
    assert_equal [ "system", "sistema" ], brief.events.sole.then { [ it.presence, it.prov ] }

    acting_as(:owner) { Export.write(kind: "goal", subject: "GOAL-91") }
    goals(:sem_sustos).update_columns(title: "Título novo")
    again = acting_as(:owner) { AutoSync.start_now }
    assert_no_difference(-> { Narrative.where(kind: "brief").count }) { again.execute_now }
    assert_equal "Já há um resumo de hoje.", again.reload.steps.find { it.key == "brief" }.message
    assert_equal [ "feito", "Atualizadas: GOAL-91." ], again.steps.find { it.key == "exports" }.then { [ it.state, it.message ] }
  end

  test "names in the warning the connected agent Brain cannot restrict, with its reason, and the round goes on" do
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false)
    Harness.create!(slug: "codex", name: "Codex", agent_kind: "codex", mcp_registered: true, cli_installed: true)

    run = acting_as(:owner) { AutoSync.start_now }
    run.execute_now

    assert run.reload.succeeded?
    assert_equal "aviso", run.steps.find { it.key == "agent" }.state
    assert_equal "agente indisponível: Codex está conectado, mas não pode rodar sozinho. Este agente não pode ser restrito às ferramentas do Brain, pelo que se testou até agora: o Brain não o inicia sozinho.",
      run.steps.find { it.key == "agent" }.message
    assert_empty @harness_machine.calls.select { it.argv.first.end_with?("/codex") }, "nothing started"
  end

  test "runs the agent on update under the restriction, with the round's own unattended token in a file of Brain's, and records what it learned" do
    @harness_machine.install_program("claude-code")
    connect_agent
    seen = {}
    @harness_machine.answer = ->(call) {
      token_file = File.join(call.chdir, Harness::Session::TOKEN_FILE)
      config = JSON.parse(File.read(File.join(call.chdir, "brain-mcp.json")))
      seen[:token] = File.read(token_file).strip
      seen[:mode] = File.stat(token_file).mode & 0o777
      seen[:config_token_file] = config.dig("mcpServers", "brain3", "args").last
      seen[:harness_token_file] = Harness::TokenFile.new(slug: "claude-code", home: @harness_machine.home).path
      agent_result(denials: [ DENIED, DENIED ])
    }
    run = acting_as(:owner) { AutoSync.start_now }
    run.execute_now

    run.reload
    assert run.succeeded?, run.steps.map { [ it.key, it.state, it.message ] }.inspect
    agent = run.steps.find { it.key == "agent" }
    assert_equal [ "pergunta", "O agente rodou e deixou 1 pergunta para você na Revisão." ], [ agent.state, agent.message ]
    assert_equal SESSION, run.session
    assert_equal harnesses(:claude_code).id, run.harness.id
    assert_equal [ "run-#{run.id}" ], Question.where(kind: "permissao", run: run.code).pluck(:run)
    assert_equal "O agente não pôde usar mcp__slack__read_channel (sem detalhe). Liberar sempre?", Question.where(kind: "permissao", run: run.code).sole.text
    token = AccessToken.find_by(name: "Auto-sync run-#{run.id}")
    assert token
    assert_equal [ "unattended", %w[ read write ], true ], [ token.presence, token.scopes, token.revoked? ]
    assert_equal token.token_digest, AccessToken.digest(seen[:token]), "the file held the round's own token"
    assert_nil(AccessToken.authenticate(seen[:token]), "revoked: it lets nobody in now")
    assert_equal(0o600, seen[:mode], "the token file is the owner's alone to read")
    pattern = Regexp.new("\\A#{Regexp.escape(@harness_machine.root.to_s)}/agents-work/\\h{16}/run\\.token\\z")
    assert_match(pattern, seen[:config_token_file], "the config names the file in the working folder")
    assert_not_equal(seen[:harness_token_file], seen[:config_token_file], "the owner's token file is never handed to the round")
    assert_not(File.exist?(File.dirname(seen[:config_token_file])), "the working folder, token file included, is gone")

    call = @harness_machine.calls.find { it.argv.first.end_with?("/claude") }
    assert call.argv.none? { it.match?(/skip-permissions|yolo|full-auto|bypass|force/i) }
    assert_equal [ "--permission-mode", "dontAsk" ], call.argv.last(2)
    assert call.argv[1..2] == [ "-p", AutoSync.prompt(run) ]
    assert call.chdir.start_with?(@harness_machine.root.to_s)
    assert_equal [ "access_token_issued", "access_token_revoked" ], token.events.order(:id).pluck(:action)
    assert_equal [ "system", "system" ], token.events.order(:id).pluck(:presence)
  end

  test "ends the agent step as done when the agent asked nothing, and fails it in plain words when it timed out or did not exit, revoking the token all the same" do
    @harness_machine.install_program("claude-code")
    connect_agent

    @harness_machine.answer = ->(_call) { agent_result }
    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)
    assert_equal [ "feito", "O agente rodou a atualização até o fim; nenhuma fonte com leitura a conferir." ],
      run.reload.steps.find { it.key == "agent" }.then { [ it.state, it.message ] }
    assert AccessToken.find_by!(name: "Auto-sync run-#{run.id}").revoked?

    @harness_machine.answer = ->(_call) { FakeHarnessMachine::SILENT }
    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)
    assert_equal [ "falhou", "O agente não respondeu a tempo. O que ele gravou fica; a próxima rodada segue de lá." ],
      run.reload.steps.find { it.key == "agent" }.then { [ it.state, it.message ] }
    assert run.succeeded?, "the round goes on past the failed step"
    assert AccessToken.find_by!(name: "Auto-sync run-#{run.id}").revoked?

    @harness_machine.answer = ->(_call) { agent_result(ok: false) }
    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)
    assert_equal "O agente parou antes do fim. O que ele gravou fica.", run.reload.steps.find { it.key == "agent" }.message
    assert_nil run.session, "a failed run grants nothing, whatever it printed"
    assert AccessToken.find_by!(name: "Auto-sync run-#{run.id}").revoked?
  end

  test "fails the agent step with the owner's words for a refusal on the way, and never starts a bypass flag" do
    @harness_machine.install_program("claude-code")
    connect_agent
    @harness_machine.path = ""

    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)

    assert_equal [ "falhou", "O programa deste agente não está nesta máquina. Instale-o ou conecte outro agente." ],
      run.reload.steps.find { it.key == "agent" }.then { [ it.state, it.message ] }
    assert_empty @harness_machine.calls.select { it.argv.first.end_with?("/claude") }
    assert AccessToken.find_by!(name: "Auto-sync run-#{run.id}").revoked?
  end

  test "reports the reads of the run: fails in Saúde's words when nothing pulled, passes naming the missed ones on a partial read, and tells the sources out of the count as nothing to read" do
    @harness_machine.install_program("claude-code")
    connect_agent
    Extension.create!(name: "slack", version: "1.0.0", enabled: true)
    extensions(:google).update!(enabled: true)
    sources = acting_as(:owner) do
      [ Source.add(kind: "slack", key: "slack-padaria", window: "2d", read_tools: [ "mcp__conector__ler_canal" ]), Source.add(kind: "gmail", key: "caixa-da-padaria", window: "3d") ]
    end

    # A clean exit that pulled nothing: the round says so, and Saúde's words are the step's.
    @harness_machine.answer = ->(_call) { agent_result }
    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)
    agent = run.reload.steps.find { it.key == "agent" }
    assert_equal [ "falhou", "A rotina rodou e não trouxe nada das fontes: caixa-da-padaria e slack-padaria." ], [ agent.state, agent.message ]
    assert run.succeeded?, "an isolated round goes on past the silent step"
    assert_equal({ "pulled" => [], "missed" => %w[ caixa-da-padaria slack-padaria ] }, run.arguments["reading"])

    # A partial read, reported the way the agent reports (`brain_sources.report`) while the round runs.
    @harness_machine.answer = ->(_call) {
      acting_as(:agent) { sources.first.report(outcome: "novidades", prov: "observado") }
      agent_result
    }
    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)
    agent = run.reload.steps.find { it.key == "agent" }
    assert_equal [ "feito", "O agente rodou a atualização, mas não leu: caixa-da-padaria." ], [ agent.state, agent.message ]
    assert_equal({ "pulled" => [ "slack-padaria" ], "missed" => [ "caixa-da-padaria" ] }, run.arguments["reading"])

    # A full read: the ✓ of before.
    @harness_machine.answer = ->(_call) {
      acting_as(:agent) do
        sources.first.report(outcome: "novidades", prov: "observado")
        sources.last.report(outcome: "sem_novidade", prov: "observado")
      end
      agent_result
    }
    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)
    assert_equal [ "feito", "O agente rodou a atualização até o fim." ],
      run.reload.steps.find { it.key == "agent" }.then { [ it.state, it.message ] }

    # The kinds that leave no trace when nothing changed never hold the step hostage, whatever they did.
    Extension.find_or_create_by!(name: "git_repos") { it.version = "1.0.0" }.update!(enabled: true)
    acting_as(:owner) do
      Source.add(kind: "github", key: "bvlcq-brain")
      sources.each { it.revise(enabled: false) }
    end
    @harness_machine.answer = ->(_call) { agent_result }
    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)
    assert_equal [ "feito", "O agente rodou a atualização até o fim; nenhuma fonte com leitura a conferir." ],
      run.reload.steps.find { it.key == "agent" }.then { [ it.state, it.message ] }
  end

  test "keeps the token a token the routine may do with: read and write, never relay, gone in four hours, minted by the system alone" do
    @harness_machine.install_program("claude-code")
    connect_agent
    @harness_machine.answer = ->(_call) { agent_result }
    run = acting_as(:owner) { AutoSync.start_now }
    run.execute_now

    token = AccessToken.find_by!(name: "Auto-sync run-#{run.id}")
    assert_equal [ "unattended", %w[ read write ] ], [ token.presence, token.scopes ]
    assert_not token.allows?(:relay)
    assert token.expires_at > Time.current + AccessToken::RUN_LIFETIME - 1.minute
    assert token.expires_at <= AccessToken::RUN_LIFETIME.from_now + 1.minute

    acting_as(:owner) { assert_raises(Brain::Error::ForbiddenPresence) { AccessToken.issue_run(name: "x", expires_at: 1.hour.from_now) } }
    acting_as(:unattended) { assert_raises(Brain::Error::ForbiddenPresence) { AccessToken.issue_run(name: "x", expires_at: 1.hour.from_now) } }
    acting_as(:system) { assert_raises(ActiveRecord::RecordInvalid) { AccessToken.issue_run(name: "x" * 81, expires_at: 1.hour.from_now) } }
  end

  test "fetches the repositories through git_repos when it is on, and syncs the memory through its provider when one is set" do
    include_git = -> {
      acting_as(:owner) { Extension.turn_on("git_repos") }
      folder = File.join(File.realpath(Dir.mktmpdir("repo-amostra")), "forno-site-demo")
      remote_with_clone(folder)
      acting_as(:owner) { Repository.add(path: folder) }
    }
    include_git.call
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)

    run = acting_as(:owner) { AutoSync.start_now }
    run.execute_now

    run.reload
    assert run.succeeded?, run.steps.map { [ it.key, it.state, it.message ] }.inspect
    assert_equal "feito", run.steps.find { it.key == "repositories" }.state
    assert_equal "1 repositório buscado: 1 com novidades, 0 sem novidade, 0 com falha.", run.steps.find { it.key == "repositories" }.message, "a first read is a full one"
    assert_equal "feito", run.steps.find { it.key == "memory" }.state
    assert_match(/\A\d+ documentos enviados, \d+ confirmados, \d+ esquecidos; \d+ seguem pendentes\.\z/, run.steps.find { it.key == "memory" }.message)
  ensure
    Memory::Sync.store = nil
  end

  test "records a failure when a step raises, in plain words, and goes on" do
    run = acting_as(:owner) { AutoSync.start_now }
    kind = Run.kinds.fetch("auto_sync")
    work = kind.steps.first.work
    kind.steps[0] = kind.steps.first.with(work: ->(*) { raise ArgumentError, "<b>interno</b>" })

    run.execute_now
  ensure
    kind&.steps&.[]=(0, kind.steps.first.with(work:)) if work

    run.reload
    assert run.succeeded?, "an isolated round goes on past a failed step"
    assert_equal [ "falhou", "Este passo deu um erro inesperado. Tente de novo." ], run.steps.find { it.key == "services" }.then { [ it.state, it.message ] }
    assert_equal({ "kind" => "auto_sync", "step" => "services", "attempt" => 1 }, run.events.find_by(action: "run_step_failed").particulars)
  end

  private
    def agent_result(denials: [], session: SESSION, ok: true, timed_out: false)
      document = { "type" => "result", "subtype" => "success", "session_id" => session, "is_error" => !ok, "permission_denials" => denials }
      FakeHarnessMachine::Result.new(ok:, out: JSON.pretty_generate(document), code: ok ? 0 : 1, timed_out:)
    end
end
