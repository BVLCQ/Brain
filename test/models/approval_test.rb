require "test_helper"

# Brain 2's approval gates (gates.py; test_sec_approval_gates.py and test_open_gates.py), with presence read from the
# token instead of BRAIN_AGENT and BRAIN_NIGHTLY (D-10, L-02). The owner's session is the UI's attestation, so a
# surface word (`tui`, `painel`) relayed by an agent is no longer an approval: that was Brain 2's defect #1.
class ApprovalTest < ActiveSupport::TestCase
  include TaskTestHelper

  setup { @task = tasks(:forno) }

  # test_without_agent_or_nightly_literal_and_surface_pass: the owner's own approval, typed or clicked.
  test "takes the owner's approval from his session, where confirming the form is the approval" do
    approval = acting_as(:owner) { Approval.grant(@task, via: "ui") }

    assert_equal [ @task, "owner", "ui", nil, nil ], [ approval.approvable, approval.presence, approval.via, approval.quote, approval.payload_digest ]
    assert_equal [ "approval_granted", "owner", { "approvable" => "TASK-0901", "via" => "ui" } ],
      [ approval.events.sole.action, approval.events.sole.presence, approval.events.sole.particulars ]
  end

  # test_verify_approval_words_surfaces_and_echo_limit, test_cli_gates_accept_only_ok_or_aprovo_or_surface.
  test "takes the owner's literal answer relayed by the CLI or an agent over MCP, as he wrote it" do
    [ "ok", "OK", "  ok ", "aprovo", "Aprovo", "ok\u2028", "\u0085aprovo" ].each_with_index do |words, index|
      via = index.even? ? "cli" : "mcp"
      approval = relaying(words) { Approval.grant(@task, via:) }

      assert_equal [ "agent", via, words ], [ approval.presence, approval.via, approval.quote ], words.inspect
      assert_equal [ "agent", words, "declarado" ], [ approval.events.sole.presence, approval.events.sole.quote, approval.events.sole.prov ]
    end
  end

  test "refuses any other relayed answer, the surfaces' words included" do
    [ "x", "sim", "pode fazer", "enviar 1", "2a", "tui", "TUI", "painel", "Painel", "ok, pode", "o.k." ].each do |words|
      error = assert_raises(Brain::Error::GateRequired, words) { relaying(words) { Approval.grant(@task, via: "cli") } }

      assert_equal "approval_granted: exige a resposta literal do dono ('ok' ou 'aprovo') — recebido '#{words.squish.downcase}'", error.message
      assert_equal 4, error.exit_code
    end
    assert_nothing_approved
  end

  test "echoes a refused answer only up to 40 characters, so a pasted secret never lands in the message" do
    the_pasted_secret = "segredo-" + "z" * 50
    error = assert_raises(Brain::Error::GateRequired) { relaying(the_pasted_secret) { Approval.grant(@task, via: "mcp") } }

    assert_not_includes error.message, the_pasted_secret
    assert_not_includes error.message, "segredo"
    assert_includes error.message, "recebido outra coisa"
    assert_includes relaying("z" * 40) { assert_raises(Brain::Error::GateRequired) { Approval.grant(@task, via: "mcp") } }.message, "z" * 40
  end

  # test_brain_agent_refuses_literal_and_surface_with_code_4: an agent with no words of the owner's is an agent alone.
  test "refuses an agent alone, with no words of the owner's or empty ones" do
    [ nil, "", "   ", "\u2028\u2029" ].each do |quote|
      error = assert_raises(Brain::Error::GateRequired) { Current.set(presence: "agent", actor_name: "claude-code", quote:) { Approval.grant(@task, via: "mcp") } }

      assert_equal "approval_granted: o agente não pode aprovar no lugar do dono", error.message
      assert_equal 4, error.exit_code
    end
    assert_nothing_approved
  end

  # test_brain_nightly_refuses_…, test_both_agent_and_nightly_refuse_with_code_4: Auto-sync never approves (D-10).
  test "refuses an unattended run, whatever words it carries" do
    [ nil, "ok", "aprovo", "tui", "painel" ].each do |quote|
      error = assert_raises(Brain::Error::ForbiddenPresence) do
        Current.set(presence: "unattended", actor_name: "auto-sync", quote:) { Approval.grant(@task, via: "cli") }
      end

      assert_includes error.message, "agente"
      assert_includes error.message, "noturno"
      assert_includes error.message, "não pode aprovar no lugar do dono"
      assert_equal 4, error.exit_code
    end
    assert_nothing_approved
  end

  test "refuses the system's own steps" do
    error = assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:system) { Approval.grant(@task, via: "ui") } }

    assert_equal "approval_granted: o sistema não pode aprovar no lugar do dono", error.message
    assert_nothing_approved
  end

  test "records how the approval came in, and only the way each voice comes in (D-06)" do
    %w[ cli mcp api painel ].each do |via|
      error = assert_raises(Brain::Error::Validation, via) { acting_as(:owner) { Approval.grant(@task, via:) } }
      assert_equal "via", error.details[:field]
    end
    %w[ ui api ].each do |via|
      assert_raises(Brain::Error::Validation, via) { relaying("ok") { Approval.grant(@task, via:) } }
    end
    assert_nothing_approved
  end

  # focus.py's plan sha: the same plan, whatever the order of its keys, is the payload the owner approved.
  test "binds a door's approval to the digest of the exact payload the owner saw" do
    plan = { "week" => "2026-W51", "blocks" => [ { "task" => "TASK-0901", "start" => "09:00", "minutes" => 90 } ] }
    approval = acting_as(:owner) { Approval.grant(@task, via: "ui", payload: plan) }

    assert_equal Digest::SHA256.hexdigest(JSON.generate({ "blocks" => [ { "minutes" => 90, "start" => "09:00", "task" => "TASK-0901" } ], "week" => "2026-W51" })),
      approval.payload_digest
    assert_equal approval, Approval.verify(@task, payload: { blocks: [ { minutes: 90, task: "TASK-0901", start: "09:00" } ], week: "2026-W51" })
    assert approval.binds?(plan)
  end

  # share.py's content hash and feedback.py's text sha: a payload changed after the approval needs a new one.
  test "refuses a payload that changed after it was approved" do
    acting_as(:owner) { Approval.grant(@task, via: "ui", payload: "<h1>Cardápio de Natal</h1>") }

    error = assert_raises(Brain::Error::GateRequired) { Approval.verify(@task, payload: "<h1>Cardápio de Natal</h1>\n") }
    assert_equal "TASK-0901: a aprovação vale para outro conteúdo — mostre o novo ao dono e aprove de novo", error.message
    assert_equal Approval.sole, Approval.verify(@task, payload: "<h1>Cardápio de Natal</h1>")
  end

  # test_feedback_add_agent_never_auto_pushes_and_push_requires_owner_approval: nothing approved, nothing goes out.
  test "refuses what was never approved, and what was approved for another item (D-08)" do
    acting_as(:owner) { Approval.grant(tasks(:forno_novo), via: "ui", payload: "corpo") }

    error = assert_raises(Brain::Error::GateRequired) { Approval.verify(@task, payload: "corpo") }
    assert_equal "TASK-0901: precisa da aprovação do dono", error.message
  end

  test "withdraws an approval, which then no longer counts; the withdrawal is the owner's and final" do
    approval = relaying("ok") { Approval.grant(@task, via: "cli", payload: "corpo") }

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { approval.withdraw(prov: "observado") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { approval.reload.withdraw(prov: "observado") } }
    acting_as(:owner) { approval.reload.withdraw }

    assert approval.withdrawn?
    assert_raises(Brain::Error::GateRequired) { Approval.verify(@task, payload: "corpo") }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { approval.withdraw } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { approval.events.order(:id).last.undo } }
  end

  test "undoes an approval by withdrawing it" do
    approval = acting_as(:owner) { Approval.grant(@task, via: "ui") }
    granted = approval.events.sole

    withdrawal = acting_as(:owner) { granted.undo }

    assert approval.reload.withdrawn?
    assert_equal [ [ "approval_withdrawn", granted.id ] ], withdrawal.map { [ it.action, it.undoes_event_id ] }
  end

  test "never changes what was approved, by whom or how" do
    approval = acting_as(:owner) { Approval.grant(@task, via: "ui", payload: "corpo") }

    assert_raises(ActiveRecord::ReadonlyAttributeError) { approval.payload_digest = Approval.digest("outro corpo") }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { approval.presence = "agent" }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { approval.via = "mcp" }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { approval.command = "runs.cancel" }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { approval.nonce = SecureRandom.uuid }
  end

  private
    def relaying(quote, &)
      Current.set(presence: "agent", actor_name: "claude-code", quote:, &)
    end

    def assert_nothing_approved
      assert_empty Approval.all
      assert_empty Event.all
    end
end
