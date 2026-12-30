require "test_helper"

# The door run through the agent (P6-01b, P4-12, spec/06 §2, ADR-0007): the Core verifies the owner's approval on the
# exact payload, builds the prompt from the payload alone, starts the restricted agent with exactly the tools the door
# declared — no Brain tool, no allow rule beside them — and stores what the agent reported as data, one immutable
# `Doors::Attempt` per run, `ok` only when the agent exited cleanly and the text it read back compared with the
# content. Who may run it is ADR-0003's door row, held by the runner itself (D-10): the owner, or a relay with his
# literal yes; nobody present never runs, approval in force or not. Each run claims its payload before the agent starts,
# so two presses racing write once. In a fake home (FakeHarnessMachine), whose scripted answer stands in for the agent
# on the `google` extension's Docs door. The refusals are Brain's words, never what the agent printed (L-07).
class Doors::AgentRunTest < ActiveSupport::TestCase
  include ConnectedAgent, TestExtension

  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"
  FILE_ID = "1AbC_dEfGhIjKlMnOpQrStUvWxYz0123456789"
  REVISION = "rev-0001"
  CONTENT = "# Relatório da semana\n\n- Pão de queijo: 42 vendas\n- Broa de milho: 31 vendas\n".freeze
  PAYLOAD = { "kind" => "drive_doc", "title" => "Relatório da semana", "content" => CONTENT, "folder" => "1PastaDaPadaria_demo", "document" => nil, "expects" => nil, "create_if_gone" => false }.freeze
  # What a new Doc's turn is handed: neither the one that rewrites nor the one that trashes.
  WRITES = %w[ mcp__claude_ai_Google_Docs__read_doc mcp__claude_ai_Google_Drive__create_file ].freeze

  setup do
    @machine = @harness_machine
    @machine.install_program("claude-code")
    connect_agent
    harnesses(:claude_code).rules_file.write(%w[ Read mcp__github__get_issue ])
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) }
    @docs = DoorSetting.find_by!(door: "docs")
  end

  test "hands the agent exactly the approved payload and the door's tools, and stores the attempt as data" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }

    attempt = nil
    acting_as(:owner) { attempt = Doors::AgentRun.call("docs", payload: PAYLOAD) }

    assert attempt.ok?
    assert_equal "ok", attempt.status
    assert_nil attempt.message
    assert_equal [ "docs", "drive_doc", "owner", SESSION ], [ attempt.door, attempt.kind, attempt.presence, attempt.session ]
    assert_equal @approval, attempt.approval
    assert_equal @approval.payload_digest, attempt.payload_digest, "the attempt carries the approval's digest"
    assert_equal harnesses(:claude_code), attempt.harness
    assert_equal WRITES, attempt.tools
    assert_equal({ "status" => "ok", "file" => { "id" => FILE_ID, "revision" => REVISION } }, attempt.report)
    assert_equal({ "match" => true, "expected_digest" => Approval.digest(CONTENT.chomp), "found_digest" => Approval.digest(CONTENT.chomp) }, attempt.read_back["text"])
    assert_empty attempt.denials
    refute_includes attempt.attributes.values.compact.map(&:to_s), CONTENT, "the content is never stored on the attempt"

    event = attempt.events.sole
    assert_equal [ "attempt_succeeded", "owner", { "door" => "docs", "kind" => "drive_doc" } ], [ event.action, event.presence, event.particulars ]

    call = @machine.calls.last
    prompt = call.argv[2]
    assert_includes prompt, JSON.pretty_generate(PAYLOAD), "the prompt carries the approved payload verbatim"
    assert_includes prompt, "read_doc"
    assert_includes prompt, I18n.t("doors.agent_run.prompts.drive_doc").lines.first.strip
    assert_allowed_only(call)
    assert_equal [ "--permission-mode", "dontAsk" ], call.argv.last(2)
    assert call.argv.none? { it.match?(/skip-permissions|yolo|full-auto|bypass|force/i) }
    assert_not_includes call.argv, "--resume"
    assert call.chdir.start_with?(@machine.root.to_s)
    assert_not(File.exist?(call.chdir), "the working folder goes with the run")
  end

  # Issue 397: what the agent did is read from its answer, so the run needs nothing of Brain's.
  test "reaches no Brain while the agent works: no server in its config, no token in its folder or minted, none of his hooks" do
    approve(PAYLOAD)
    config = files = nil
    @machine.answer = lambda do |call|
      config = JSON.parse(File.read(call.argv[call.argv.index("--mcp-config") + 1]))
      files = Dir.children(call.chdir)
      answer_written(PAYLOAD)
    end

    assert_no_difference -> { AccessToken.count } do
      assert acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }.ok?
    end

    assert_equal({ "mcpServers" => {} }, config)
    assert_equal [ Harness::Restriction::CONFIG_FILE ], files, "no token file"
    assert_includes @machine.calls.last.argv.each_cons(2).to_a, [ "--settings", '{"disableAllHooks":true,"enableArtifact":false}' ]
  end

  test "runs on the agent it can hold to the door's tools alone, and refuses when only another is connected" do
    approve(PAYLOAD)
    hermes = @machine.install_program("hermes")
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    Harness.of("hermes").update!(mcp_registered: true, cli_installed: true, skill_installed: true)

    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    assert_equal "Nenhum agente conectado em Agentes aceita só as ferramentas da porta: conecte o Claude Code. Nada foi iniciado.", error.message
    assert_empty @machine.calls.select { it.argv.first == hermes }, "its toolset is Brain's whole"
    assert_empty EgressEntry.door_runs
  end

  test "resumes the session it is given, under the same tools" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }

    acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD, session: SESSION) }

    call = @machine.calls.last
    assert_equal [ "--resume", SESSION ], call.argv[call.argv.index("--resume"), 2]
    assert_allowed_only(call)
  end

  test "refuses a run with no approval, and one whose payload is not the approved one, starting nothing" do
    error = acting_as(:owner) { assert_raises(Brain::Error::GateRequired) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    assert_equal "Docs: precisa da aprovação do dono", error.message

    approve(PAYLOAD)
    other = PAYLOAD.merge("content" => "#{CONTENT}- mais uma linha\n")
    error = acting_as(:owner) { assert_raises(Brain::Error::GateRequired) { Doors::AgentRun.call("docs", payload: other) } }
    assert_equal "Docs: a aprovação vale para outro conteúdo — mostre o novo ao dono e aprove de novo", error.message

    assert_no_difference -> { Doors::Attempt.count } do
      acting_as(:owner) { assert_raises(Brain::Error::GateRequired) { Doors::AgentRun.call("docs", payload: other) } }
    end
    assert_empty agent_calls, "nothing started"
  end

  test "refuses a payload of a kind it does not know, one missing what its kind carries, and a write on a door whose tools cannot read it back" do
    approve(PAYLOAD)
    acting_as(:owner) { Extension.turn_on("focus", consent: %w[ focus ]) && Approval.grant(DoorSetting.find_by!(door: "focus"), via: "ui", payload: PAYLOAD) }

    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: "só um texto") } }
    assert_equal "A porta corre com um conteúdo na forma que o Brain conhece (um documento do Drive, com título e conteúdo, ou o que uma extensão pede): nada foi iniciado.", error.message
    acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD.merge("kind" => "drive_folder")) } }
    acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD.except("content")) } }
    acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD.merge("title" => "")) } }

    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("focus", payload: PAYLOAD) } }
    assert_equal "Foco na agenda: sem get_file_metadata, read_doc, update_doc, create_file na lista de ferramentas, o agente não lê a escrita de volta e o Brain não confirma o que o Drive guardou. Nada foi iniciado.", error.message
    assert_empty agent_calls, "nothing started"
  end

  test "reads a payload with symbol keys as the one approved with string keys, for its digest is canonical" do
    acting_as(:owner) { @approval = Approval.grant(@docs, via: "ui", payload: PAYLOAD.symbolize_keys) }
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }

    attempt = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD.symbolize_keys) }

    assert attempt.ok?
    assert_equal @approval, attempt.approval
    assert_equal WRITES, attempt.tools
  end

  test "a text that reads back different answers falhou, keeping its digest and never the text, and the approval stays for another run" do
    approve(PAYLOAD)
    half = CONTENT.lines.first
    @machine.answer = ->(_call) { answer_written(PAYLOAD, text: half) }

    failed = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }

    assert failed.falhou?
    assert_equal "O texto lido de volta não é o que foi enviado. Confira o documento e envie de novo.", failed.message
    assert_equal({ "match" => false, "expected_digest" => Approval.digest(CONTENT.chomp), "found_digest" => Approval.digest(half.chomp) }, failed.read_back["text"])
    assert_equal FILE_ID, failed.file_id
    assert_equal [ "attempt_failed", { "door" => "docs", "kind" => "drive_doc" } ], failed.events.sole.then { [ it.action, it.particulars ] }

    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    again = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }
    assert again.ok?
    assert_equal [ @approval, failed.payload_digest ], [ again.approval, again.payload_digest ]
    assert_equal 2, Doors::Attempt.count, "another run is a new row; the failed one stays"
  end

  test "an answer without the read-back answers falhou: nothing confirms what the Drive kept" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_document({ "status" => "ok", "file" => { "id" => FILE_ID } }) }

    failed = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }

    assert failed.falhou?
    assert_equal "O agente não leu o documento de volta por inteiro: nada confirma o que o Drive guardou. Confira no Drive antes de enviar de novo.", failed.message
    assert_equal FILE_ID, failed.file_id
    assert_equal({}, failed.read_back)
  end

  test "a refused tool is recorded as data, whatever the verdict" do
    approve(PAYLOAD)
    denials = [ { "tool_name" => "mcp__claude_ai_Google_Drive__share_file", "tool_input" => { "fileId" => FILE_ID } } ]
    recorded = [ { "tool" => "mcp__claude_ai_Google_Drive__share_file" } ]
    @machine.answer = ->(_call) { answer_written(PAYLOAD, denials: denials) }

    attempt = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }

    assert attempt.ok?, "a denial alone does not fail a run that wrote and read back right"
    assert_equal recorded, attempt.denials

    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD, ok: false, code: 1, denials: denials) }
    failed = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }
    assert failed.falhou?
    assert_empty failed.denials, "a run that did not exit cleanly teaches nothing, its output included (Harness::Session::Output)"
  end

  test "a run that timed out, exited badly, answered unreadably, or said falhou, leaves falhou with Brain's words" do
    approve(PAYLOAD)
    cases = {
      -> { answer_written(PAYLOAD, ok: false, timed_out: true) } => "O agente não respondeu a tempo: nada confirma o que o Drive guardou. Confira no Drive antes de enviar de novo.",
      -> { answer_written(PAYLOAD, ok: false, code: 2) } => "O agente saiu com o código 2 antes de confirmar a escrita: nada confirma o que o Drive guardou. Confira no Drive antes de enviar de novo.",
      -> { answer_text("Feito! O documento está no Drive.") } => "A resposta do agente não trouxe o resultado como um documento JSON: nada confirma o que o Drive guardou. Confira no Drive antes de enviar de novo.",
      -> { answer_document({ "status" => "falhou", "message" => "O conector recusou create_file: quota excedida." }) } => "O agente parou antes de confirmar a escrita. Envie de novo."
    }

    cases.each do |script, message|
      @machine.answer = ->(_call) { script.call }
      failed = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }

      assert failed.falhou?, message
      assert_equal message, failed.message
      assert_equal({}, failed.read_back, message)
    end
    assert_equal "O conector recusou create_file: quota excedida.", Doors::Attempt.last.report["message"], "the agent's own message is kept as data"
  end

  test "keeps the agent's message whole with U+2028, U+2029 and U+0085 as data, reads it back clean through AgentText, and drops one with a control character" do
    approve(PAYLOAD)
    odd = "Linha um\u2028linha dois\u2029linha três\u0085linha quatro <script>x</script>"
    @machine.answer = ->(_call) { answer_document({ "status" => "falhou", "message" => odd }) }

    failed = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }

    assert_equal odd, failed.report["message"], "stored whole, as data"
    assert_equal JSON.parse(failed.report.to_json), failed.report, "and answers as JSON whole"
    shown = AgentText.new(failed.report["message"]).sections.flat_map { it.blocks }.flat_map { it.lines.flatten.map(&:text) }
    assert_equal [ "Linha um", "linha dois", "linha três", "linha quatro <script>x</script>" ], shown, "the separators break lines; the markup stays text"

    @machine.answer = ->(_call) { answer_document({ "status" => "falhou", "message" => "parou\u0001aqui" }) }
    failed = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }
    assert_equal({ "status" => "falhou" }, failed.report, "a message with a control character is no message Brain keeps")

    @machine.answer = ->(_call) { answer_document({ "status" => "falhou", "message" => "x" * (Doors::Attempt::MESSAGE_MAX + 1) }) }
    failed = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }
    assert_equal({ "status" => "falhou" }, failed.report, "a message past the cap is no message Brain keeps")
  end

  test "reads the document inside the prose and fences the agent wraps it in" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_text("Claro! Aqui está:\n```json\n#{JSON.generate(written(PAYLOAD))}\n```\nQualquer coisa, é só falar.") }

    attempt = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }

    assert attempt.ok?
    assert_equal FILE_ID, attempt.file_id
  end

  test "two presses of one payload racing leave one run: the check and the run hold the payload's claim together" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }

    sent, refusals = [], []
    presses = 2.times.map do
      Thread.new do
        acting_as(:owner) do
          sent << Doors::AgentRun.call("docs", payload: PAYLOAD)
        rescue Brain::Error => refused
          refusals << refused
        end
      end
    end
    presses.each(&:join)

    assert_equal [ 1, 1 ], [ sent.size, refusals.size ]
    # The second press finds the first's run under way, or the approval spent when that has just ended.
    assert_includes [ I18n.t("doors.agent_run.refusals.under_way", door: "Docs"), I18n.t("approvals.refusals.spent", approvable: "Docs") ], refusals.sole.message
    assert_equal [ 1, 1 ], [ agent_calls.size, Doors::Attempt.count ], "one agent run: the second press wrote nothing"
  end

  test "the check under the claim asks the database again, never a request's own answer from before it" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    remembered = []
    listen = ->(*, sql) { remembered << sql[:sql] if sql[:cached] && sql[:sql].include?(%("approvals"."payload_digest")) }

    ActiveSupport::Notifications.subscribed(listen, "sql.active_record") do
      ActiveRecord::Base.cache { acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    end

    assert_empty remembered, "a whole run of another press fits between the two checks"
  end

  test "the owner approves and runs; an agent alone, a relay without the owner's words and an unattended run never approve" do
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Approval.grant(@docs, via: "mcp", payload: PAYLOAD) } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:relay) { Approval.grant(@docs, via: "mcp", payload: PAYLOAD) } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Approval.grant(@docs, via: "cli", payload: PAYLOAD) } }
    assert_empty Approval.where(approvable: @docs)
    assert_empty agent_calls

    acting_as(:relay) { Current.set(via: "mcp", quote: "aprovo") { @approval = Approval.grant(@docs, via: "mcp", payload: PAYLOAD) } }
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
      relay: [ Brain::Error::GateRequired, "attempt_run: exige a resposta literal do dono ('ok' ou 'aprovo') — recebido 'pode registrar'" ]
    }
    refused.each do |who, (code, message)|
      error = acting_as(who) { assert_raises(code, who.to_s) { Doors::AgentRun.call("docs", payload: PAYLOAD, **provenance_of(who)) } }
      assert_equal message, error.message, who.to_s
    end
    assert_not Doors::Attempt.exists?, "no row"
    assert_empty agent_calls, "nothing started"
    assert Approval.active.exists?(@approval.id), "a refused run spends nothing"

    # The owner's literal yes relayed (D-06) runs the door, as it approved it; the attempt and its event say the relay's.
    attempt = acting_as(:relay) { Current.set(via: "mcp", quote: "aprovo") { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    assert attempt.ok?
    assert_equal [ "agent", "claude-code", "aprovo", "mcp" ], [ attempt.presence, attempt.actor_name, attempt.events.sole.quote, attempt.events.sole.particulars["via"] ]

    # One yes is one send: the next run needs the owner's again (DoorApprovalTest).
    approve(PAYLOAD)
    attempt = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }
    assert attempt.ok?
    assert_equal "owner", attempt.presence
    assert_equal 2, agent_calls.size
  end

  test "refuses a door that is not declared, one whose extension is off, with no agent, and one whose probe lacks a tool" do
    error = assert_raises(Brain::Error::NotFound) { Doors::AgentRun.call("forno", payload: PAYLOAD) }
    assert_equal "Não há porta declarada com este nome.", error.message

    acting_as(:owner) { Extension.find_by!(name: "google").turn_off }
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    assert_equal "Docs está fechada: ligue-a em Portas, com a extensão dela ligada.", error.message
    assert @docs.reload.enabled, "the consent is kept while the extension is off"
    acting_as(:owner) { Extension.turn_on("google") }

    approve(PAYLOAD)
    probed(@docs.tools.first(1))
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    assert_equal "Docs: o conector não tem mais #{@docs.tools.drop(1).join(", ")}. Sonde de novo em Conexões › Google: nada foi iniciado.", error.message

    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    probed(@docs.tools)
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    assert_equal "Nenhum agente conectado: conecte o Claude Code em Configurações › Agentes. Nada foi iniciado.", error.message
    assert_empty agent_calls, "nothing started"
  end

  test "refuses a door that declares no tools for its agent" do
    acting_as(:owner) { @test_extension.turn_on(consent: %w[ batch_board ]) }
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("batch_board", payload: PAYLOAD) } }
    assert_equal "Quadro de fornadas não declarou as ferramentas do agente: nada foi iniciado.", error.message
  end

  test "declares the run in the egress register before the agent starts, and the attempt names the row" do
    approve(PAYLOAD)
    seen = nil
    @machine.answer = lambda do |_call|
      seen = EgressEntry.door_runs.pluck(:id)
      answer_written(PAYLOAD)
    end

    attempt = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }
    row = EgressEntry.door_runs.sole
    assert_equal [ row.id ], seen, "the row was there when the agent started"

    assert_equal [ "door.docs", "docs", "drive_doc", "remote" ], [ row.purpose, row.door, row.kind, row.classification ]
    assert_nil row.host, "Brain opened no connection: the connector's traffic belongs to the agent (ADR-0007)"
    assert_equal @approval.payload_digest, row.payload_digest
    assert_equal harnesses(:claude_code), row.harness
    assert_equal WRITES, row.tools
    assert_equal @approval, row.approval
    assert_equal "owner", row.presence
    assert_equal agent_calls.last.argv[2].bytesize, row.bytes_out, "the size of what was handed over"
    assert_not_includes row.attributes.values.compact.map(&:to_s), CONTENT, "the register keeps the digest, never the content"
    assert_equal row, attempt.reload.egress_entry, "the attempt names its register row"
  end

  test "lists a run the agent never finished, one that exited badly or timed out, and the attempt names its row" do
    approve(PAYLOAD)

    [ answer_text("", ok: false, code: 1), FakeHarnessMachine::SILENT ].each do |answer|
      @machine.answer = ->(_call) { answer }
      attempt = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }

      assert attempt.falhou?
      assert_equal EgressEntry.door_runs.last, attempt.reload.egress_entry, "a run that failed is listed too"
    end
    assert_equal 2, EgressEntry.door_runs.count
  end

  test "never starts inside a caller's transaction, which would take the register's row back with it" do
    approve(PAYLOAD)

    acting_as(:owner) do
      ActiveRecord::Base.transaction do
        assert_raises(ArgumentError) { Doors::AgentRun.call("docs", payload: PAYLOAD) }
      end
    end
    assert_empty agent_calls, "nothing started"
    assert_empty EgressEntry.door_runs
  end

  test "a run the session itself refuses writes no register row: a prompt too long, an agent gone from this machine, a session that is none" do
    long = PAYLOAD.merge("content" => "é" * Harness::Restriction::PROMPT_MAX)
    approve(long)
    approve(PAYLOAD)
    refused = { prompt_invalid: { payload: long }, session_invalid: { session: "--yolo" }, program_missing: {} }

    refused.each do |reason, given|
      @machine.path = "" if reason == :program_missing
      error = acting_as(:owner) { assert_raises(Brain::Error::Validation, reason.to_s) { Doors::AgentRun.call("docs", payload: PAYLOAD, **given) } }
      assert_equal reason, error.cause.reason, "refused by the session, and for this reason"
    end
    assert_empty agent_calls, "nothing started"
    assert_empty EgressEntry.door_runs, "a row with no attempt means an agent that started, never a refusal"
  end

  test "refuses a run whose declaration changed after the consent, and runs again once the owner authorizes again" do
    approve(PAYLOAD)
    old = swap_declaration("docs", tools: @docs.tools + [ "mcp__claude_ai_Google_Drive__share_file" ])

    assert @docs.consent_changed?
    assert_not @docs.open?
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    assert_equal "A declaração da porta Docs mudou desde o seu consentimento (as ferramentas ou a aprovação dela): autorize de novo em Portas para executar. Nada foi iniciado.", error.message
    assert_empty agent_calls, "nothing started"
    assert_empty EgressEntry.door_runs, "no register row"
    assert_not Doors::Attempt.exists?, "no attempt"

    # The owner authorizes again, in Portas: the same act records again, on the declaration as it stands now.
    acting_as(:owner) { @docs.reload.turn_on }
    assert @docs.reload.open?
    assert_equal 2, @docs.events.where(action: "door_setting_enabled").count, "the re-consent is recorded again"
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    assert acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }.ok?
  ensure
    restore_declaration(old) if old
  end

  test "takes a null fingerprint as no consent, until the owner consents again" do
    approve(PAYLOAD)
    @docs.update!(declaration_fingerprint: nil)

    assert_not @docs.consent_changed?, "a null fingerprint is no consent, not a change"
    assert @docs.consent_void?
    assert_not @docs.open?
    error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    assert_equal "A porta Docs não tem o seu consentimento registrado: autorize-a em Portas para executar. Nada foi iniciado.", error.message
    assert_empty agent_calls
    assert_empty EgressEntry.door_runs

    acting_as(:owner) { @docs.reload.turn_on }
    assert @docs.reload.open?
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    assert acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }.ok?
  end

  test "refuses a run whose declaration changed in where it runs or in its approval modes, as one whose tools changed" do
    approve(PAYLOAD)
    old = nil

    [ { via: "local" }, { approval: { "apply" => "standing" } }, { approval: { "apply" => "per_item_exact_payload", "send" => "per_item_exact_payload" } } ].each do |change|
      restore_declaration(old) if old
      old = swap_declaration("docs", **change)
      assert @docs.consent_changed?, change.inspect
      error = acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
      assert_match(/mudou desde o seu consentimento/, error.message, change.inspect)
    end
    assert_empty agent_calls, "nothing started"
    assert_empty EgressEntry.door_runs, "no register row"
  ensure
    restore_declaration(old) if old
  end

  test "the register row stands when Brain is stopped mid-run, and the claim is let go" do
    approve(PAYLOAD)
    @machine.answer = ->(_call) { raise Interrupt }

    # A run the agent never answered: the prompt left the machine all the same, and the row says so.
    assert_raises(Interrupt) { acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    dead = EgressEntry.door_runs.sole
    assert_equal agent_calls.last.argv[2].bytesize, dead.bytes_out, "the size of the prompt that left"
    assert_nil Doors::Attempt.find_by(egress_entry: dead), "no attempt: the agent never answered"
    assert_equal [ @approval, @approval.payload_digest, "docs" ], [ dead.approval, dead.payload_digest, dead.door ],
      "what a later run needs to see that this one may have written"

    # The claim (Run::Lock.hold_kind: a flock, never a transaction) went with the run: the owner's next press is not blocked, and runs under
    # its own row.
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    sent = acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }
    assert sent.ok?
    assert_equal 2, EgressEntry.door_runs.count
    assert_not_equal dead, sent.reload.egress_entry, "the dead run's row is no attempt's"
  end

  test "a refused run writes no register row and starts no agent" do
    other = PAYLOAD.merge("content" => "#{CONTENT}- mais uma linha\n")

    # Who runs, before anything: nobody but the owner's voice.
    acting_as(:agent) { assert_raises(Brain::Error::GateRequired) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    acting_as(:unattended) { assert_raises(Brain::Error::ForbiddenPresence) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }

    # The owner, refused in turn: a payload that is not the approved one; a closed door.
    acting_as(:owner) { assert_raises(Brain::Error::GateRequired) { Doors::AgentRun.call("docs", payload: other) } }
    acting_as(:owner) { Extension.find_by!(name: "google").turn_off }
    acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    acting_as(:owner) { Extension.turn_on("google") }

    # A void consent, each way it goes void.
    @docs.update!(declaration_fingerprint: nil)
    acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    @docs.update!(declaration_fingerprint: "0" * 64)
    acting_as(:owner) { assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }

    assert_empty agent_calls, "nothing started"
    assert_empty EgressEntry.door_runs, "no register row"
    assert_not Doors::Attempt.exists?, "no attempt"

    # And one under a yes that a run which ended well has spent.
    @docs.update!(declaration_fingerprint: @docs.fingerprint)
    approve(PAYLOAD)
    @machine.answer = ->(_call) { answer_written(PAYLOAD) }
    assert acting_as(:owner) { Doors::AgentRun.call("docs", payload: PAYLOAD) }.ok?
    acting_as(:owner) { assert_raises(Brain::Error::GateRequired) { Doors::AgentRun.call("docs", payload: PAYLOAD) } }
    assert_equal [ 1, 1 ], [ EgressEntry.door_runs.count, agent_calls.size ], "the refused run declared nothing and started nothing"
  end

  private
    # The declaration the tests change: the registry holds the loader's registrations, frozen — the test swaps the
    # door's entry the way the loader would after a manifest change, and puts the old one back.
    def swap_declaration(door, tools: nil, via: nil, approval: nil)
      registry = Brain::Extensions.registry
      old = registry.entries(:door).find { it.key == door }
      registry.entries(:door).reject! { it.equal?(old) }
      registry.register(:door, extension: old.extension, key: door, via: via || old.attributes[:via],
        tools: tools || old.attributes[:tools], approval: approval || old.attributes[:approval])
      old
    end

    def restore_declaration(old)
      registry = Brain::Extensions.registry
      registry.entries(:door).reject! { it.key == old.key }
      registry.entries(:door) << old
    end

    def approve(payload)
      acting_as(:owner) { @approval = Approval.grant(@docs, via: "ui", payload:) }
    end

    def agent_calls
      @machine.calls.select { it.argv.first.end_with?("/claude") }
    end

    # The document the agent answers for a write of `payload`, read back as the content (or as `text:` says).
    def written(payload, text: nil)
      { "status" => "ok", "file" => { "id" => FILE_ID, "revision" => REVISION, "text" => text || payload["content"] } }
    end

    def answer_written(payload, text: nil, ok: true, code: nil, timed_out: false, denials: [])
      answer_text(JSON.generate(written(payload, text:)), ok:, code:, timed_out:, denials:)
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
    def assert_allowed_only(call, tools = WRITES)
      allowed = call.argv[(call.argv.index("--allowedTools") + 1)...call.argv.index("--disallowedTools")]
      assert_equal tools, allowed
      assert_empty allowed.grep(/\A#{Regexp.escape("mcp__brain3__")}/), "no Brain tool rides with a door's tools"
      assert_empty allowed & harnesses(:claude_code).allow_rules, "no allow rule rides with a door's tools"
    end
end
