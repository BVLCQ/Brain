require "test_helper"

# The agent's draft of Objetivos e projetos (P8-04i): one step with no tool on what he gave, its answer read as data, and a draft
# that waits on its run and writes nothing in the plan. In a fake home (FakeHarnessMachine), whose answer stands in for the agent.
class Setup::PlanDraftTest < ActiveSupport::TestCase
  include ConnectedAgent, DiskFixtures

  GIVEN = "Quero abrir o segundo ponto até 30/06/2027, porque a loja de hoje não cresce mais.\nPara isso: a reforma da galeria, com a licença de funcionamento até 10 de fevereiro de 2027."
  TREE = { goals: [ { title: "Abrir o segundo ponto", why: "a loja de hoje não cresce mais", horizon: "2027-06-30",
    projects: [ { title: "A reforma da galeria", deliverables: [ { title: "Licença de funcionamento", due: "2027-02-10" } ] } ] } ] }.freeze
  PLAN = [ "Goal.count", "Project.count", "Deliverable.count", "PlanChange.count", "Approval.count", "Artifact.count", "Question.count" ].freeze

  setup do
    @harness_machine.install_program("claude-code")
    connect_agent
  end

  test "drafts from his text alone, with no tool, no server and no token, and writes nothing in the plan" do
    call = config = nil
    answering(TREE) { |asked| call, config = asked, File.read(File.join(asked.chdir, "brain-mcp.json")) }
    draft = assert_no_difference([ *PLAN, "AccessToken.count" ]) { drafted }

    assert_equal [ "waiting", TREE[:goals].sole[:title], "30/06/2027", "a loja de hoje não cresce mais" ],
      [ draft.standing, *draft.goals.sole.values_at("title", "horizon", "why") ]
    assert_equal "10/02/2027", draft.goals.dig(0, "projects", 0, "deliverables", 0, "due")
    assert_empty draft.marked("reworded") + draft.marked("denied")
    assert_equal({ "mcpServers" => {} }, JSON.parse(config))
    assert_includes call.argv.each_cons(2).to_a, [ "--settings", '{"disableAllHooks":true,"enableArtifact":false}' ]
    assert_no_match(/token|brain/i, call.env.except("HOME", "PATH").to_s)
    assert_not_includes call.argv, "--allowedTools"
    assert_equal [ "--tools", "" ], call.argv.each_cons(2).find { it.first == "--tools" }
    assert_empty call.argv & Harness::Restriction::BYPASS_FLAGS
    assert_includes call.argv[2], GIVEN
  end

  test "frames his text as data, between marks it cannot know, with nothing hidden in it, and within what a prompt takes" do
    source = Setup::PlanDraft::Source.of(original("oculto.md", "a\u202Eb\u200Bc\u{E0041}").code)
    first, second = Array.new(2) { Setup::PlanDraft.prompt(source)[/===== (\h{16})\nabc\n===== \1\n/, 1] }
    assert first && second
    assert_not_equal first, second
    assert_operator Setup::PlanDraft.prompt(Setup::PlanDraft::Source.new("a" * Setup::PlanDraft::SOURCE_MAX)).length, :<=, Harness::Restriction::PROMPT_MAX
  end

  test "marks a title that is not in his words, and leaves out a why and a day he did not write" do
    answering goals: [ { title: "Dobrar o faturamento", why: "para ganhar mais", horizon: "2027-12-31", progress: 80, status: "feito",
      projects: [ { title: "a REFORMA da galeria!", deliverables: [ { title: "Licença", due: "2027-02-11" } ] } ] } ]
    draft = drafted

    assert_equal({ "title" => "Dobrar o faturamento", "mark" => "reworded", "why" => "", "horizon" => "" }, draft.goals.sole.except("projects"))
    assert_equal [ nil, nil, "" ], draft.goals.sole["projects"].sole.then { [ it["mark"], it["deliverables"].sole["mark"], it["deliverables"].sole["due"] ] }
    assert_equal [ "Dobrar o faturamento" ], draft.marked("reworded")
  end

  test "tells a day he wrote from one he did not, in each way he may write it" do
    travel_to Time.utc(2026, 12, 26, 15) do
      source = Setup::PlanDraft::Source.new("até 30/06/27, 2027-03-01, 1º de março de 2028, até 5/1, 24 de dezembro, 31/02/2027, 1.234/56, " \
        "30.07.2027, 15-08-2027, 1 de set, 20 de out. de 2028, 1/2 do salão, para 3/4 da galeria e 7/8")
      written = %w[ 2027-06-30 2027-03-01 2028-03-01 2027-01-05 2027-12-24 2027-07-30 2027-08-15 2027-09-01 2028-10-20 ]
      written.each { assert source.names?(Date.iso8601(it)), it }
      %w[ 2026-06-30 2028-06-30 2026-12-24 2026-01-05 2027-03-02 2027-03-03 2027-02-01 2027-04-03 2027-08-07 ].each { assert_not source.names?(Date.iso8601(it)), it }
    end
    assert_not Setup::PlanDraft::Source.new("ponto").says?("")
    assert_not Setup::PlanDraft::Source.new("segundo ponto").says?("ponto segundo")
    assert_not Setup::PlanDraft::Source.new("segundo pontos").says?("segundo ponto")
  end

  test "cleans the agent's text of what cannot be seen, and keeps what looks like a page as text" do
    answering goals: [ { title: "\u200BAbrir\u2028o\u0085segundo\u2029ponto\e[31m \u202E<b>\u0000", projects: [ { title: "\u200B", deliverables: [ {} ] } ] }, { title: "\u2060" } ]
    assert_equal [ { "title" => "Abrir o segundo ponto <b>", "mark" => "reworded", "why" => "", "horizon" => "", "projects" => [] } ], drafted.goals
  end

  test "reads the tree inside words or a fence, and brings no draft of an answer that is wrong, empty, cut short or huge" do
    whole = JSON.generate(TREE)
    answering "Aqui está:\n```json\n#{whole}\n```\nBom trabalho!"
    assert drafted.goals.any?

    unreadable = "O agente respondeu, mas não veio um rascunho inteiro. Peça de novo ou monte à mão."
    { "" => unreadable, "Não consegui." => unreadable, whole[0..-3] => unreadable, whole[0...80] => unreadable, "[]" => unreadable, "{}" => unreadable, "}{" => unreadable,
      '{"goals": "x"}' => unreadable, '{"goals": ["x"]}' => unreadable, '{"goals": [{"title": "a", "projects": {"0": {}}}]}' => unreadable,
      "#{'{"goals":[' * 30}#{"]}" * 30}" => unreadable, whole.sub("{", "{#{" " * 100_000}") => unreadable, "#{whole}}" => unreadable,
      '{"goals": [{"title": 12}, {"title": "  "}, {}]}' => "O agente leu e não achou nenhum objetivo no que você deu. Conte o que quer alcançar, ou monte à mão.",
      JSON.generate(goals: Array.new(201) { { title: "Meta #{it}" } }) => "O agente respondeu com 201 linhas, e cabem 200 por vez. Dê uma parte do plano agora e o resto depois."
    }.each do |answer, words|
      answering(answer)
      ask.execute_now
      assert_equal [ "concluido", words ], Setup::PlanDraft.last.then { [ it.run.status, it.ending ] }, answer.first(60)
      assert_not_predicate Setup::PlanDraft.last, :there?
      assert Setup::PlanDraft.current, "the draft there was is still there"
    end
  end

  test "keeps nothing of a run he canceled, and waits for its agent" do
    run = ask
    @harness_machine.answer = lambda do |_call|
      acting_as(:owner) { Run.find(run.id).cancel }
      assert_equal "O agente ainda está no pedido anterior: espere ele terminar.", assert_raises(Brain::Error::Validation) { ask }.message
      agent_result(JSON.generate(TREE))
    end
    run.execute_now
    assert_predicate run.reload, :canceled?
    assert_nil run.arguments["draft"]
    assert_nil Setup::PlanDraft.current
  end

  test "says why when the agent stops, does not answer, is signed out or asks for a tool, and asks him nothing" do
    signed_out = FakeHarnessMachine::Result.new(ok: false, code: 1, timed_out: false, out: JSON.generate(type: "result", is_error: true, result: "Not logged in · Please run /login"))
    { FakeHarnessMachine::SILENT => "O agente não respondeu a tempo. O que você deu está guardado; peça de novo.",
      agent_result("", ok: false) => "O agente parou antes do fim. O que você deu está guardado; peça de novo.",
      signed_out => "Claude Code está sem conta: entre na sua conta no próprio agente e tente de novo.",
      signed_out.with(out: signed_out.out.sub(/Not logged in.*login/, "You've hit your session limit · resets 3pm")) => "Claude Code chegou ao limite de uso da sua conta. Tente de novo mais tarde.",
      signed_out.with(out: signed_out.out.sub("true", "false")) => "O agente parou antes do fim. O que você deu está guardado; peça de novo.",
      signed_out.with(ok: true, code: 0) => "Claude Code está sem conta: entre na sua conta no próprio agente e tente de novo." }.each do |answer, words|
      @harness_machine.answer = ->(_call) { answer }
      run = ask.tap(&:execute_now).reload
      assert_equal [ "falhou", words ], run.steps.sole.then { [ it.state, it.message ] }
      acting_as(:owner) { run.cancel }
    end

    denied = [ { tool_name: "Bash", tool_input: { command: "ls" } } ]
    @harness_machine.answer = ->(_call) { agent_result(JSON.generate(TREE), denied:) }
    assert_no_difference(PLAN) { assert_equal "waiting", drafted.standing }
  end

  test "is the owner's in person alone, on what he gave this step" do
    code = given.code
    %i[ relay agent unattended ].each do |who|
      assert_no_difference(-> { Run.count }, who.to_s) { assert_raises(Brain::Error, who.to_s) { acting_as(who) { Setup::PlanDraft.start_now(code) } } }
    end
    other = acting_as(:owner) { Original.note(text: "Outro texto") }
    assert_equal "Este documento não foi dado neste passo.", assert_raises(Brain::Error::Validation) { ask(other) }.message
  end

  test "asks only an agent that can answer with no tool, and says so when the one he has cannot" do
    Harness.update_all(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    assert_match "nenhum agente conectado", Setup::PlanDraft.unavailable_reason
    @harness_machine.install_program("hermes")
    connect_agent("hermes")
    assert_nil Harness::AgentStep.unavailable_reason
    assert_match(/Hermes.*sem dar nenhuma ferramenta/, Setup::PlanDraft.unavailable_reason)
    assert_match(/sem dar nenhuma ferramenta/, assert_raises(Brain::Error::Validation) { ask }.message)
    acting_as(:owner) do
      Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save
      Setup::Answers.new(work: "Cuido da padaria").save
      assert Setup::Draft.start_now, "a draft of the profile needs no such agent"
    end
  end

  test "does not ask the agent about a text it cannot have whole, and says which" do
    scan = original("plano.txt", "\x00\x01\x02\xFF" * 50)
    broken = original("quebrado.txt", "produção\xE7 nova")
    blank = original("vazio.txt", " \u200B\n")
    long = original("longo.md", "plano " * 1_200)
    gone = original("fora.md", "Abrir o segundo ponto").tap { |it| acting_as(:owner) { it.discard(reason: "engano") } }
    calls = @harness_machine.calls.size

    { scan => /#{scan.code} tem letras que o Brain não conseguiu ler/, broken => /#{broken.code} tem letras/, blank => /não achou texto que dê para ler em #{blank.code}/, long => /#{long.code} tem 7\.199 caracteres de texto, e o agente lê até 7\.000/, gone => /#{gone.code} foi descartado/ }.each do |original, words|
      run = acting_as(:owner) { Run.start(:setup_draft, arguments: { step: "planejamento", originals: [ original.code ] }) }.tap(&:execute_now)
      assert_match words, Setup::PlanDraft.last.ending
      assert_predicate run.reload, :succeeded?
    end
    assert_equal calls, @harness_machine.calls.size
  end

  test "joins his tree after his own lines, and leaves one draft at a time, gone once the tree it went to is made" do
    answering(TREE)
    first = drafted
    tree = first.join(Setup::Tree.new(goals: [ { title: "Meu objetivo", horizon: "31/02/2027" }, {} ]))
    assert_equal [ "Meu objetivo", "Abrir o segundo ponto" ], tree.goals.map(&:title)
    assert_equal "31/02/2027", tree.goals.first[:horizon]
    assert_equal({ goals: 2, projects: 1, deliverables: 1 }, tree.counts)

    second = drafted
    assert_equal second.run, Setup::PlanDraft.current.run
    second.settle
    assert Setup::PlanDraft.current, "one he did not take still waits"
    second.stand("taken")
    second.stand("waiting")
    second.settle
    assert_nil Setup::PlanDraft.current, "he looked at it again, and it went to the plan all the same"
    assert_nil first.run.reload.arguments["draft"]
    assert_raises(Brain::Error::Validation) { Setup::PlanDraft.find(second.run.id) }
  end

  test "leaves the draft there was when he cancels right after the new one was read" do
    answering(TREE)
    first = drafted
    run = ask
    just_after(run, :record_draft) { acting_as(:owner) { Run.find(run.id).cancel } }
    run.execute_now
    assert_predicate run.reload, :canceled?
    assert_equal first.run, Setup::PlanDraft.current.run
  end

  test "marks a title he only says after a não" do
    { "Não quero abrir outra loja" => "denied", "Nunca mais vou abrir outra loja. Nem pensar." => "denied", "Quero deixar de abrir outra loja" => "denied",
      "Cresci sem abrir outra loja" => "denied", "A fila não anda. Quero abrir outra loja" => nil, "Quero abrir outra loja, não vender esta" => nil,
      "Não quero abrir outra loja.\nMudei: abrir outra loja" => nil, "Quero vender" => "reworded" }.each do |text, mark|
      answer = Setup::PlanDraft::Answer.new(JSON.generate(goals: [ { title: "Abrir outra loja" } ]), Setup::PlanDraft::Source.new(text))
      assert_equal [ mark ], answer.goals.pluck("mark"), text
    end
  end

  test "counts what he describes and what a file has the same way, at the edge" do
    { 6_999 => true, 7_000 => true, 7_001 => false }.each do |size, taken|
      text = "Abrir o segundo ponto " + "é" * (size - 22)
      request = Setup::PlanRequest.new(way: "descrever", description: "\r\n #{text} \r\n")
      assert_equal taken, acting_as(:owner) { request.save }, size
      answering(TREE)
      run = acting_as(:owner) { Run.start(:setup_draft, arguments: { step: "planejamento", originals: [ (request.original || original("#{size}.txt", "#{text}\n\n")).code ] }) }
      run.execute_now
      assert_equal taken, Setup::PlanDraft.new(run.reload).there?, size
    end
  end

  test "reads a text as a Windows computer writes it" do
    text = "Aumentar a produção de pães “artesanais”"
    [ text.encode("Windows-1252"), "\uFEFF#{text}".encode("UTF-16LE"), "\uFEFF#{text}".encode("UTF-16BE"), "\uFEFF#{text}" ].each_with_index do |bytes, index|
      assert_equal text, Setup::PlanDraft::Source.of(original("windows-#{index}.txt", bytes.b).code).text, index
    end
  end

  test "says to try again when a PDF could not be read this time" do
    file = original("plano.pdf", "%PDF-1.4 demo")
    %i[ busy slow stopped ].each do |why|
      just_before(Original::PdfText, :new) { raise Original::PdfText::Interrupted.new(why) }
      assert_match(/Não deu para ler #{file.code} desta vez/, assert_raises(Run::Warning) { Setup::PlanDraft::Source.of(file.code) }.message, why)
    end
  end

  private
    def given
      request = Setup::PlanRequest.new(way: "descrever", description: GIVEN)
      acting_as(:owner) { assert request.save }
      request.original
    end

    def original(filename, content)
      acting_as(:owner) { Original.capture(io: StringIO.new(content.b), filename:) }
    end

    def ask(original = given)
      acting_as(:owner) { Setup::PlanDraft.start_now(original.code) }
    end

    def drafted
      ask.execute_now
      Setup::PlanDraft.last.tap { assert it.there?, it.run.steps.sole.message }
    end

    def answering(answer, &seen)
      answer = JSON.generate(answer) if answer.is_a?(Hash)
      @harness_machine.answer = ->(call) { seen&.call(call); agent_result(answer) }
    end

    def agent_result(result, ok: true, denied: [])
      document = { type: "result", session_id: "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d", is_error: !ok, result:, permission_denials: denied }
      FakeHarnessMachine::Result.new(ok:, out: JSON.generate(document), code: ok ? 0 : 1, timed_out: false)
    end
end
