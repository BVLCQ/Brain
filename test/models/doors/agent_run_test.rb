require "test_helper"

# The door run through the agent (P6-01b, P4-12, spec/06 §2, ADR-0007): the Core verifies the owner's approval on the
# exact payload, builds the prompt from the payload alone, starts the restricted agent with exactly the tools the door
# declared — no Brain tool, no allow rule beside them — and stores what the agent reported as data, one immutable
# `Doors::Attempt` per run, `ok` only when the agent exited cleanly and the Drive read-back compared with the
# content. Who may run it is ADR-0003's door row, held by the runner itself (D-10): the owner, or a relay with his
# literal yes; nobody present never runs, approval in force or not. A retry claims its attempt before the agent starts,
# so two presses racing write once. In a fake home (FakeHarnessMachine), whose scripted answer stands in for the agent
# on the `google` extension's Drive door. The refusals are Brain's words, never what the agent printed (L-07).
class Doors::AgentRunTest < ActiveSupport::TestCase
  include ConnectedAgent, TestExtension

  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"
  FILE_ID = "1AbC_dEfGhIjKlMnOpQrStUvWxYz0123456789"
  LINK = "https://drive.google.com/file/d/#{FILE_ID}".freeze
  CONTENT = "# Relatório da semana\n\n- Pão de queijo: 42 vendas\n- Broa de milho: 31 vendas\n".freeze
  PAYLOAD = { "kind" => "drive_file", "title" => "Relatório da semana", "content" => CONTENT }.freeze

  setup do
    @machine = @harness_machine
    @machine.install_program("claude-code")
    connect_agent
    harnesses(:claude_code).rules_file.write(%w[ Read mcp__github__get_issue ])
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ drive calendar ]) }
    @drive = DoorSetting.find_by!(door: "drive")
  end

  test "hands the agent exactly the approved payload and the door's tools, and stores the attempt as data" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }

    attempt = nil
    acting_as(:owner) { attempt = Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

    assert attempt.ok?
    assert_equal "ok", attempt.status
    assert_nil attempt.message
    assert_equal [ "drive", "drive_file", "owner", SESSION ], [ attempt.door, attempt.kind, attempt.presence, attempt.session ]
    assert_equal @approval, attempt.approval
    assert_equal @approval.payload_digest, attempt.payload_digest, "the attempt carries the approval's digest"
    assert_equal harnesses(:claude_code), attempt.harness
    assert_equal @drive.tools, attempt.tools
    assert_equal({ "status" => "ok", "file" => { "id" => FILE_ID, "link" => LINK, "size" => CONTENT.bytesize } }, attempt.report)
    assert_equal({ "size" => { "expected" => CONTENT.bytesize, "found" => CONTENT.bytesize },
      "text" => { "match" => true, "expected_digest" => Approval.digest(CONTENT), "found_digest" => Approval.digest(CONTENT) } }, attempt.read_back)
    assert_empty attempt.denials
    refute_includes attempt.attributes.values.compact.map(&:to_s), CONTENT, "the content is never stored on the attempt"

    event = attempt.events.sole
    assert_equal [ "attempt_succeeded", "owner", { "door" => "drive", "kind" => "drive_file", "retry" => false } ], [ event.action, event.presence, event.particulars ]

    call = @machine.calls.last
    prompt = call.argv[2]
    assert_includes prompt, JSON.pretty_generate(PAYLOAD), "the prompt carries the approved payload verbatim"
    assert_includes prompt, "get_file_metadata"
    assert_includes prompt, "download_file_content"
    assert_includes prompt, I18n.t("doors.agent_run.prompts.drive_file").lines.first.strip
    assert_allowed_only(call)
    assert_equal [ "--permission-mode", "dontAsk" ], call.argv.last(2)
    assert call.argv.none? { it.match?(/skip-permissions|yolo|full-auto|bypass|force/i) }
    assert_not_includes call.argv, "--resume"
    assert call.chdir.start_with?(@machine.root.to_s)
    assert_not(File.exist?(call.chdir), "the working folder goes with the run")
  end

  test "resumes the session it is given, under the same tools" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }

    acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token, session: SESSION) }

    call = @machine.calls.last
    assert_equal [ "--resume", SESSION ], call.argv[call.argv.index("--resume"), 2]
    assert_allowed_only(call)
  end

  test "refuses a run with no approval, and one whose payload is not the approved one, starting nothing" do
    error = acting_as(:owner) { assert_raises(Brain::Error::GateRequired) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) } }
    assert_equal "Drive: precisa da aprovação do dono", error.message

    approve(PAYLOAD)
    other = PAYLOAD.merge("content" => "#{CONTENT}- mais uma linha\n")
    error = acting_as(:owner) { assert_raises(Brain::Error::GateRequired) { Doors::AgentRun.call("drive", payload: other, token: run_token) } }
    assert_equal "Drive: a aprovação vale para outro conteúdo — mostre o novo ao dono e aprove de novo", error.message

    assert_no_difference -> { Doors::Attempt.count } do
      acting_as(:owner) { assert_raises(Brain::Error::GateRequired) { Doors::AgentRun.call("drive", payload: other, token: run_token) } }
    end
    assert_empty agent_calls, "nothing started"
  end

  test "refuses a payload of a kind it does not know, one missing what its kind carries, and a drive write on a door whose tools cannot read it back" do
    approve(PAYLOAD)
    acting_as(:owner) { Approval.grant(DoorSetting.find_by!(door: "calendar"), via: "ui", payload: PAYLOAD) }

    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("drive", payload: "só um texto", token: run_token) } }
    assert_equal "A porta corre com um conteúdo na forma que o Brain conhece (um arquivo do Drive, com título e conteúdo): nada foi iniciado.", error.message
    acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("drive", payload: PAYLOAD.merge("kind" => "drive_folder"), token: run_token) } }
    acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("drive", payload: PAYLOAD.except("content"), token: run_token) } }
    acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("drive", payload: PAYLOAD.merge("title" => ""), token: run_token) } }

    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("calendar", payload: PAYLOAD, token: run_token) } }
    assert_equal "Agenda: sem get_file_metadata, download_file_content na lista de ferramentas, o agente não lê a escrita de volta e o Brain não confirma o que o Drive guardou. Nada foi iniciado.", error.message
    assert_empty agent_calls, "nothing started"
  end

  test "reads a payload with symbol keys as the one approved with string keys, for its digest is canonical" do
    acting_as(:owner) { @approval = Approval.grant(@drive, via: "ui", payload: { kind: "drive_file", title: "Relatório da semana", content: CONTENT }) }
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }

    attempt = acting_as(:owner) { Doors::AgentRun.call("drive", payload: { kind: "drive_file", title: "Relatório da semana", content: CONTENT }, token: run_token) }

    assert attempt.ok?
    assert_equal @approval, attempt.approval
    assert_equal @drive.tools, attempt.tools
  end

  test "a half-stored document answers falhou with the sizes, and its retry is a new run naming the file" do
    approve(PAYLOAD)
    half = CONTENT.first(CONTENT.length / 2)
    @machine.answer = ->(_call) { answer_written(PAYLOAD, size: 20_304, text: half) }

    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

    assert failed.falhou?
    assert_equal "O Drive guardou 20304 bytes de #{CONTENT.bytesize}: o arquivo ficou incompleto. Tente de novo.", failed.message
    assert_equal({ "size" => { "expected" => CONTENT.bytesize, "found" => 20_304 },
      "text" => { "match" => false, "expected_digest" => Approval.digest(CONTENT), "found_digest" => Approval.digest(half) } }, failed.read_back)
    assert_equal FILE_ID, failed.file_id
    assert failed.retryable?
    assert_equal "attempt_failed", failed.events.sole.action

    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    retried = nil
    acting_as(:owner) { retried = failed.retry(payload: PAYLOAD, token: run_token) }

    assert retried.ok?
    assert_equal failed, retried.retry_of
    assert_equal failed.payload_digest, retried.payload_digest, "the same payload, under the same approval"
    assert_equal @approval, retried.approval
    assert_equal({ "door" => "drive", "kind" => "drive_file", "retry" => true }, retried.events.sole.particulars)
    assert_equal "attempt_succeeded", retried.events.sole.action
    assert_includes @machine.calls.last.argv[2], FILE_ID, "the retry's prompt names the file to replace"
    assert_includes @machine.calls.last.argv[2], "trash_file"
    assert_includes @machine.calls.last.argv[2], failed.message
    assert_allowed_only(@machine.calls.last)
    assert_equal 2, Doors::Attempt.count, "the retry is a new row; the failed one stays"
  end

  test "a text that reads back different answers falhou, even at the right size" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD, text: CONTENT.sub("42", "41")) }

    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

    assert failed.falhou?
    assert_equal "O Drive guardou outro conteúdo: o texto lido de volta não é o que foi enviado. Tente de novo.", failed.message
    assert_equal CONTENT.bytesize, failed.read_back.dig("size", "found")
    assert_equal false, failed.read_back.dig("text", "match")
    assert failed.retryable?
  end

  test "an answer without the read-back answers falhou: nothing confirms what the Drive kept" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_document({ "status" => "ok", "file" => { "id" => FILE_ID } }) }

    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

    assert failed.falhou?
    assert_equal "O agente não leu o arquivo de volta: nada confirma o que o Drive guardou. Confira no Drive antes de enviar de novo.", failed.message
    assert_equal FILE_ID, failed.file_id
    assert_equal({}, failed.read_back)
  end

  test "a refused tool is recorded as data, whatever the verdict" do
    approve(PAYLOAD)
    denials = [ { "tool_name" => "mcp__claude_ai_Google_Drive__share_file", "tool_input" => { "fileId" => FILE_ID } } ]
    recorded = [ { "tool" => "mcp__claude_ai_Google_Drive__share_file" } ]
    @machine.answer = ->(_call) { answer_written(PAYLOAD, denials: denials) }

    attempt = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

    assert attempt.ok?, "a denial alone does not fail a run that wrote and read back right"
    assert_equal recorded, attempt.denials

    @machine.answer = ->(_call) { answer_written(PAYLOAD, ok: false, code: 1, denials: denials) }
    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }
    assert failed.falhou?
    assert_empty failed.denials, "a run that did not exit cleanly teaches nothing, its output included (Harness::Session::Output)"
  end

  test "a run that timed out, exited badly, answered unreadably, or said falhou, leaves falhou with Brain's words and no retry" do
    approve(PAYLOAD)
    cases = {
      -> { answer_written(PAYLOAD, ok: false, timed_out: true) } => "O agente não respondeu a tempo: nada confirma o que o Drive guardou. Confira no Drive antes de enviar de novo.",
      -> { answer_written(PAYLOAD, ok: false, code: 2) } => "O agente saiu com o código 2 antes de confirmar a escrita: nada confirma o que o Drive guardou. Confira no Drive antes de enviar de novo.",
      -> { answer_text("Feito! O arquivo está no Drive.") } => "A resposta do agente não trouxe o resultado como um documento JSON: nada confirma o que o Drive guardou. Confira no Drive antes de enviar de novo.",
      -> { answer_document({ "status" => "falhou", "message" => "O conector recusou create_file: quota excedida." }) } => "O agente parou antes de confirmar a escrita. Envie de novo."
    }

    cases.each do |script, message|
      @machine.answer = ->(_call) { script.call }
      failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

      assert failed.falhou?, message
      assert_equal message, failed.message
      assert_not failed.retryable?, message
      assert_equal({}, failed.read_back, message)
    end
    assert_equal "O conector recusou create_file: quota excedida.", Doors::Attempt.last.report["message"], "the agent's own message is kept as data"
  end

  test "keeps the agent's message whole with U+2028, U+2029 and U+0085 as data, reads it back clean through AgentText, and drops one with a control character" do
    approve(PAYLOAD)
    odd = "Linha um\u2028linha dois\u2029linha três\u0085linha quatro <script>x</script>"
    @machine.answer = ->(_call) { answer_document({ "status" => "falhou", "message" => odd }) }

    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

    assert_equal odd, failed.report["message"], "stored whole, as data"
    assert_equal JSON.parse(failed.report.to_json), failed.report, "and answers as JSON whole"
    shown = AgentText.new(failed.report["message"]).sections.flat_map { it.blocks }.flat_map { it.lines.flatten.map(&:text) }
    assert_equal [ "Linha um", "linha dois", "linha três", "linha quatro <script>x</script>" ], shown, "the separators break lines; the markup stays text"

    @machine.answer = ->(_call) { answer_document({ "status" => "falhou", "message" => "parou\u0001aqui" }) }
    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }
    assert_equal({ "status" => "falhou" }, failed.report, "a message with a control character is no message Brain keeps")

    @machine.answer = ->(_call) { answer_document({ "status" => "falhou", "message" => "x" * (Doors::Attempt::MESSAGE_MAX + 1) }) }
    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }
    assert_equal({ "status" => "falhou" }, failed.report, "a message past the cap is no message Brain keeps")
  end

  test "reads the document inside the prose and fences the agent wraps it in" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_text("Claro! Aqui está:\n```json\n#{JSON.generate(written(PAYLOAD))}\n```\nQualquer coisa, é só falar.") }

    attempt = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

    assert attempt.ok?
    assert_equal FILE_ID, attempt.file_id
  end

  test "refuses a retry of another payload, of an attempt that named no file, and of one already retried" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD, size: 10) }
    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }
    @machine.answer = ->(_call) { answer_written(PAYLOAD, ok: false, timed_out: true) }
    unnamed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

    # Another content has an approval of its own, yet is not the one the failed attempt ran under.
    other = PAYLOAD.merge("title" => "Outro")
    acting_as(:owner) { Approval.grant(@drive, via: "ui", payload: other) }
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { failed.retry(payload: other, token: run_token) } }
    assert_equal "A nova tentativa usa exatamente o conteúdo que a tentativa anterior aprovou: este é outro. Mostre o novo ao dono e aprove de novo.", error.message

    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { unnamed.retry(payload: PAYLOAD, token: run_token) } }
    assert_equal "A tentativa anterior não reportou o arquivo que escreveu: o Brain não repete a escrita, para não deixar dois arquivos. Confira no Drive e exclua o que houver, e envie de novo.", error.message

    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    acting_as(:owner) { failed.retry(payload: PAYLOAD, token: run_token) }
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { failed.retry(payload: PAYLOAD, token: run_token) } }
    assert_equal "Esta tentativa já teve a sua nova tentativa.", error.message
    assert_equal 1, Doors::Attempt.where(retry_of_id: failed.id).count, "one retry per attempt"
    assert_equal 3, agent_calls.size, "the refused retries started nothing: failed, unnamed, and the one retry"
  end

  test "refuses a retry of an attempt that succeeded, in words of its own, starting nothing" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    succeeded = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }

    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { succeeded.retry(payload: PAYLOAD, token: run_token) } }
    assert_equal "A nova tentativa é de uma tentativa que falhou: esta deu certo, e o Brain não escreve de novo o que o Drive já guardou.", error.message
    assert_equal 1, agent_calls.size, "no second write of what the Drive confirmed"
    assert_equal 1, Doors::Attempt.count
  end

  test "two retries of one attempt racing leave one run: the check and the run hold the attempt's claim together" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD, size: 10) }
    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    runs_before = agent_calls.size

    retried, refusals = [], []
    presses = 2.times.map do
      Thread.new do
        acting_as(:owner) do
          begin
            retried << failed.retry(payload: PAYLOAD, token: run_token)
          rescue Brain::Error::Validation => refused
            refusals << refused
          end
        end
      end
    end
    presses.each(&:join)

    assert_equal [ 1, 1 ], [ retried.size, refusals.size ]
    assert_equal [ I18n.t("doors.agent_run.refusals.retried") ], refusals.map(&:message), "the second press finds the first's row before anything starts"
    assert_equal runs_before + 1, agent_calls.size, "one agent run: the second press trashed and wrote nothing"
    assert_equal 1, Doors::Attempt.where(retry_of_id: failed.id).count
  end

  test "refuses a retry on a door that cannot trash the failed attempt's file, for a second create could duplicate it" do
    # Every door a manifest declares today lists trash_file beside the read-back tools (P0-07 §4), so the rule is read
    # where it stands: the retry's own check, on the Drive door's list without the trash tool.
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD, size: 10) }
    failed = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }
    assert failed.retryable?
    without_trash = @drive.tools - %w[ mcp__claude_ai_Google_Drive__trash_file ]

    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.send(:refuse_retry, @drive, without_trash, PAYLOAD, failed) } }
    assert_equal "Drive: sem trash_file na lista de ferramentas, o agente não troca o arquivo que ficou incompleto: nada foi iniciado.", error.message
    assert_equal 1, agent_calls.size, "no retry started"
  end

  test "the owner approves and runs; an agent alone, a relay without the owner's words and an unattended run never approve" do
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Approval.grant(@drive, via: "mcp", payload: PAYLOAD) } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:relay) { Approval.grant(@drive, via: "mcp", payload: PAYLOAD) } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Approval.grant(@drive, via: "cli", payload: PAYLOAD) } }
    assert_empty Approval.where(approvable: @drive)
    assert_empty agent_calls

    acting_as(:relay) { Current.set(via: "mcp", quote: "aprovo") { @approval = Approval.grant(@drive, via: "mcp", payload: PAYLOAD) } }
    assert_equal "aprovo", @approval.quote
  end

  test "with the approval in force, nobody but the owner's voice runs: unattended and the system are forbidden presence, an agent alone and a relay without the literal need the gate, and nothing starts" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }

    # An approval in force is no voice: the run is refused in each before anything is read of the payload or started.
    refused = {
      unattended: [ Brain::Error::ForbiddenPresence, "attempt_run: proibido no noturno — exige o dono presente (aprovação/envio/publicação)" ],
      system: [ Brain::Error::ForbiddenPresence, "attempt_run: o sistema não abre uma porta sozinho — precisa da aprovação do dono" ],
      agent: [ Brain::Error::GateRequired, "attempt_run: o que sai da máquina precisa da aprovação do dono" ],
      relay: [ Brain::Error::GateRequired, "approval_granted: exige a resposta literal do dono ('ok' ou 'aprovo') — recebido 'pode registrar'" ]
    }
    refused.each do |who, (code, message)|
      error = acting_as(who) { assert_raises(code, who.to_s) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token, **provenance_of(who)) } }
      assert_equal message, error.message, who.to_s
    end
    assert_not Doors::Attempt.exists?, "no row"
    assert_empty agent_calls, "nothing started"
    assert Approval.active.exists?(@approval.id), "the approval stays in force: a run does not consume it, for the retry needs it"

    # The owner's literal yes relayed (D-06) runs the door, as it approved it; the attempt and its event say the relay's.
    attempt = acting_as(:relay) { Current.set(via: "mcp", quote: "aprovo") { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) } }
    assert attempt.ok?
    assert_equal [ "agent", "claude-code", "aprovo", "mcp" ], [ attempt.presence, attempt.actor_name, attempt.events.sole.quote, attempt.events.sole.particulars["via"] ]

    attempt = acting_as(:owner) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) }
    assert attempt.ok?
    assert_equal "owner", attempt.presence
    assert_equal 2, agent_calls.size
  end

  test "refuses a door that is not declared, one whose extension is off, one without a token, with no agent, and one whose probe lacks a tool" do
    error = assert_raises(Brain::Error::NotFound) { Doors::AgentRun.call("forno", payload: PAYLOAD, token: run_token) }
    assert_equal "Não há porta declarada com este nome.", error.message

    acting_as(:owner) { Extension.find_by!(name: "google").turn_off }
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) } }
    assert_equal "Drive está fechada: ligue-a em Portas, com a extensão dela ligada.", error.message
    assert @drive.reload.enabled, "the consent is kept while the extension is off"
    acting_as(:owner) { Extension.turn_on("google") }

    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: nil) } }
    assert_equal "A porta corre com um token da rodada dela, nunca com o seu.", error.message

    approve(PAYLOAD)
    Connections::Probe.create!(connection: "google", status: "ok", tools: [ { "name" => @drive.tools.first, "inputs" => [] } ])
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) } }
    assert_equal "Drive: o conector não tem mais #{@drive.tools.drop(1).join(", ")}. Sonde de novo em Conexões › Google: nada foi iniciado.", error.message

    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    Connections::Probe.create!(connection: "google", status: "ok", tools: @drive.tools.map { |name| { "name" => name, "inputs" => [] } })
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("drive", payload: PAYLOAD, token: run_token) } }
    assert_equal "Nenhum agente conectado em Agentes: a porta não corre.", error.message
    assert_empty agent_calls, "nothing started"
  end

  test "refuses a door that declares no tools for its agent" do
    acting_as(:owner) { @test_extension.turn_on }
    acting_as(:owner) { DoorSetting.create!(door: "batch_board", enabled: true) }
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("batch_board", payload: PAYLOAD, token: run_token) } }
    assert_equal "Quadro de fornadas não declarou as ferramentas do agente: nada foi iniciado.", error.message
  end

  private
    def approve(payload)
      acting_as(:owner) { @approval = Approval.grant(@drive, via: "ui", payload:) }
    end

    def run_token
      acting_as(:system) { AccessToken.issue_run(name: "Porta Drive", expires_at: 1.hour.from_now) }.token
    end

    def agent_calls
      @machine.calls.select { it.argv.first.end_with?("/claude") }
    end

    # The document the agent answers for a write of `payload`, read back as the content (or as `size:`/`text:` say).
    def written(payload, size: nil, text: nil)
      { "status" => "ok", "file" => { "id" => FILE_ID, "link" => LINK, "size" => size || payload["content"].bytesize, "text" => text || payload["content"] } }
    end

    def answer_written(payload, size: nil, text: nil, ok: true, code: nil, timed_out: false, denials: [])
      answer_text(JSON.generate(written(payload, size:, text:)), ok:, code:, timed_out:, denials:)
    end

    def answer_document(document, ok: true, code: nil, timed_out: false, denials: [])
      answer_text(JSON.generate(document), ok:, code:, timed_out:, denials:)
    end

    # Claude Code's result document (Harness::Session::Output), its `result` the agent's answer.
    def answer_text(text, ok: true, code: nil, timed_out: false, denials: [])
      out = JSON.generate({ "type" => "result", "subtype" => "success", "session_id" => SESSION, "is_error" => !ok, "permission_denials" => denials, "result" => text })
      FakeHarnessMachine::Result.new(ok:, out:, code: code || (ok ? 0 : 1), timed_out:)
    end

    # The allow-list, and what may never ride in it: a Brain tool, an allow rule of the harness's.
    def assert_allowed_only(call)
      allowed = call.argv[(call.argv.index("--allowedTools") + 1)...call.argv.index("--permission-mode")]
      assert_equal @drive.tools, allowed
      assert_empty allowed.grep(/\A#{Regexp.escape("mcp__brain3__")}/), "no Brain tool rides with a door's tools"
      assert_empty allowed & harnesses(:claude_code).allow_rules, "no allow rule rides with a door's tools"
    end
end
