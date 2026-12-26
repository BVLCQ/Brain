require "test_helper"

# "Pedir a proposta" (P8-04b): the owner in person starts one restricted agent step on what he wrote; it ends well only on a
# proposal of its own token, which changes nothing until he applies it, and the token ends with it. In a fake home
# (FakeHarnessMachine), whose answer stands in for the agent.
class Setup::DraftTest < ActiveSupport::TestCase
  include ConnectedAgent

  setup do
    acting_as(:owner) do
      Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save
      Setup::Answers.new(work: "Cuido da padaria").save
    end
  end

  test "is the owner's in person alone, relayed words included" do
    ready

    %i[ relay agent unattended ].each do |who|
      assert_no_difference(-> { Run.count }, who.to_s) { assert_raises(Brain::Error, who.to_s) { acting_as(who) { Setup::Draft.start_now } } }
    end
    assert_equal({ "step" => "sobre", "originals" => Setup::Answers.originals.pluck(:code) }, start.reload.arguments)
  end

  test "reads what he wrote with a token of its own, and its proposal waits for him" do
    ready
    prompt = nil
    @harness_machine.answer = ->(call) {
      prompt = call.argv[2]
      token = AccessToken.authenticate(File.read(File.join(call.chdir, Harness::Session::TOKEN_FILE)).strip)
      Current.set(presence: token.presence, actor_kind: "agent", actor_name: token.signer) do
        Profile.current.propose(about: "<b>Padeiro</b>", prov: "doc", source: Setup::Answers.originals.sole.code)
        assert_raises(Brain::Error::ForbiddenPresence) { Profile.current.apply_proposal }
      end
      agent_result
    }
    run = start.tap(&:execute_now).reload

    assert_equal [ "feito", "O agente leu e propôs o perfil; ele espera você aplicar." ], run.steps.sole.then { [ it.state, it.message ] }
    assert_includes prompt, Setup::Answers.originals.sole.code
    assert_includes prompt, "name: profile"
    assert Brain::SkillPack.find("profile")
    assert_nil Profile.current.about, "a proposal writes nothing in the profile"
    assert_equal "Proposta do perfil run-#{run.id}", Profile.current.proposal["by"]
    assert_predicate AccessToken.find_by!(name: "Proposta do perfil run-#{run.id}"), :revoked?
  end

  test "tells the agent to read a document Brain already had, and none he did not give here" do
    ready
    known, apart = %w[ um outro ].map { |text| acting_as(:agent) { Original.capture(io: StringIO.new(text), filename: "#{text}.md", source: "SRC-0901") } }
    file = Tempfile.new.tap { it.write("um") && it.rewind }
    acting_as(:owner) { Setup::Answers.new(files: [ ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: "de-novo.md") ]).save }

    prompt = nil
    @harness_machine.answer = ->(call) { (prompt = call.argv[2]) && agent_result }
    start.execute_now
    assert_includes prompt, known.code
    assert_not_includes prompt, apart.code
    assert_equal Setup::Answers.originals.pluck(:code).sort, prompt.scan(/SRC-\d+/).sort
  end

  test "counts a proposal of this attempt alone, not one of an earlier attempt that he discarded" do
    ready
    @harness_machine.answer = ->(_call) { propose_as_the_run && FakeHarnessMachine::SILENT }
    run = start.tap(&:execute_now)
    acting_as(:owner) { Profile.current.discard_proposal && run.reload.retry }

    @harness_machine.answer = ->(_call) { agent_result }
    run.reload.execute_now
    assert_equal "aviso", run.reload.steps.sole.state
  end

  test "waits for a canceled one's agent, which works until its step ends" do
    ready
    run = start
    Run::Lock.hold(run) do
      acting_as(:owner) { run.cancel }
      assert_equal "O agente ainda está no pedido anterior: espere ele terminar.", refusal
    end
    assert start
  end

  test "says that nothing was proposed, whatever proposal another agent left" do
    ready
    acting_as(:agent) { Profile.current.propose(role: "padeiro", prov: "doc", source: "SRC-0901") }
    @harness_machine.answer = ->(_call) { agent_result }

    assert_equal [ "aviso", "O agente leu o que você guardou e não propôs mudança no perfil." ], start.tap(&:execute_now).reload.steps.sole.then { [ it.state, it.message ] }
  end

  test "revokes the token and speaks in the owner's words when the agent fails" do
    ready
    { FakeHarnessMachine::SILENT => "O agente não respondeu a tempo. O que você escreveu está guardado; peça de novo.",
      agent_result(ok: false) => "O agente parou antes do fim. O que você escreveu está guardado; peça de novo." }.each do |answer, words|
      @harness_machine.answer = ->(_call) { answer }
      run = start.tap(&:execute_now).reload
      assert_equal [ "falhou", words ], run.steps.sole.then { [ it.state, it.message ] }
      assert_predicate AccessToken.find_by!(name: "Proposta do perfil run-#{run.id}"), :revoked?
    end
  end

  test "refuses a second while one is under way, and one with no agent, no profile or nothing written" do
    ready
    start
    assert_equal "O agente ainda está no pedido anterior: espere ele terminar.", refusal
    Run.where(kind: Setup::Draft::KIND).update_all(status: Run::STATUSES[:canceled])

    Harness.update_all(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    assert_equal "Ainda não dá para pedir a proposta. O que você escreveu fica guardado. Motivo: nenhum agente conectado em Agentes", refusal
    Profile.delete_all
    assert_equal "Primeiro diga quem é você, no passo “Você e sua rotina”.", refusal
    acting_as(:owner) { Setup::Answers.originals.each { it.discard(reason: "engano") } }
    assert_equal "Escreva sobre você ou envie um documento primeiro.", refusal
  end

  private
    def ready
      @harness_machine.install_program("claude-code")
      connect_agent
    end

    def start
      acting_as(:owner) { Setup::Draft.start_now }
    end

    def propose_as_the_run
      Current.set(presence: "unattended", actor_kind: "agent", actor_name: AccessToken.last.signer) do
        Profile.current.propose(about: "Padeiro", prov: "doc", source: "SRC-0901")
      end
    end

    def refusal
      assert_raises(Brain::Error::Validation) { start }.message
    end

    def agent_result(ok: true)
      document = { "type" => "result", "subtype" => "success", "session_id" => "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d", "is_error" => !ok, "permission_denials" => [] }
      FakeHarnessMachine::Result.new(ok:, out: JSON.generate(document), code: ok ? 0 : 1, timed_out: false)
    end
end
