require "test_helper"

# The egress register (P1-16, H-06, spec/01 §7; P6-01c, ADR-0007): when, purpose, host, bytes out and payload class,
# never the content; a row is never changed once written. A door run's row keeps what left — the payload's digest and
# kind, the door, the agent, the tools, the approval and whose yes — with no host of Brain's own: Brain opened no
# connection, the connector's traffic belongs to the agent.
class EgressEntryTest < ActiveSupport::TestCase
  setup do
    acting_as(:owner) { @approval = Approval.grant(tasks(:forno), via: "ui", payload: "# Relatório da semana") }
  end

  test "keeps when, purpose, host, classification, the decision, bytes out and payload class, and a door run's columns, and nothing else" do
    assert_equal %w[ id purpose host classification allowed bytes_out payload_class created_at
      door kind payload_digest presence tools harness_id approval_id ].sort, EgressEntry.column_names.sort
  end

  test "takes a purpose from the closed list only" do
    (Outbound::PURPOSES + %w[ extension.caderno extension.forno_2 ]).each do |purpose|
      assert entry(purpose:).valid?, purpose
    end

    [ nil, "", "memory", "door.docs", "door.google", "door.google.calendar", "door.Google", "door.0", "Memory.llm", "memory.llm ", "extension.",
      "extension.X", "extension.a", "extension.#{ "a" * 41 }", "extension.caderno\n", "update.check\u2028" ].each do |purpose|
      assert_not entry(purpose:).valid?, purpose.inspect
    end
  end

  test "refuses a blank host, an unknown classification or payload class, and negative or fractional bytes" do
    assert_not entry(host: "").valid?
    assert_not entry(classification: "lan").valid?
    assert_not entry(payload_class: "vault").valid?
    assert_not entry(allowed: nil).valid?
    assert_not entry(bytes_out: -1).valid?
    assert_not entry(bytes_out: 1.5).valid?
    assert entry(bytes_out: 0).valid?
  end

  test "is never changed nor removed once written" do
    written = entry.tap(&:save!)

    assert_raises(ActiveRecord::ReadOnlyRecord) { written.update!(host: "outro.forno-demo.com") }
    assert_raises(ActiveRecord::ReadOnlyRecord) { written.destroy! }
    assert_equal "api.forno-demo.com", written.reload.host
  end

  test "lists local and remote, allowed and refused calls apart" do
    local = entry(host: "127.0.0.1", classification: "local").tap(&:save!)
    refused = entry(allowed: false, bytes_out: 0).tap(&:save!)

    assert_equal [ local ], EgressEntry.local.to_a
    assert_equal [ refused ], EgressEntry.remote.to_a
    assert_equal [ local ], EgressEntry.allowed.to_a
    assert_equal [ refused ], EgressEntry.refused.to_a
  end

  test "a door run's row keeps what left, with no host of Brain's own, and reads apart from the calls" do
    run = door_run.tap(&:save!)
    call = entry.tap(&:save!)

    assert run.door_run?
    assert_not call.door_run?
    assert_equal [ run ], EgressEntry.door_runs.to_a
    assert_equal [ call ], EgressEntry.calls.to_a
    assert_nil run.host, "Brain opened no connection: the connector's traffic belongs to the agent (ADR-0007)"
    assert_equal "drive_doc", run.kind
    assert_equal "remote", run.classification, "the payload was bound out of the machine"
    assert_equal true, run.allowed
    assert_equal "owner_text", run.payload_class
  end

  test "a door run's row carries the door, the kind, the digest, the agent, the tools, the approval and whose yes" do
    run = door_run.tap(&:save!)

    assert_equal "docs", run.door
    assert_equal Approval.digest("# Relatório da semana"), run.payload_digest
    assert_equal "owner", run.presence
    assert_equal harnesses(:claude_code), run.harness
    assert_equal @approval, run.approval
    assert_equal %w[ mcp__claude_ai_Google_Drive__create_file mcp__claude_ai_Google_Drive__get_file_metadata ], run.tools
    assert_not_includes run.attributes.values.compact.map(&:to_s), "# Relatório da semana", "the content is never stored"
  end

  test "a door run's row refuses without what left, and a call's row refuses the door columns" do
    assert_not door_run(door: nil).valid?
    assert_not door_run(purpose: "door.focus").valid?, "the purpose is its own door's"
    assert_not door_run(purpose: "memory.llm").valid?
    assert_not door_run(kind: nil).valid?
    assert_not door_run(kind: "calendar_event").valid?, "a kind the runner does not know"
    assert_not door_run(kind: "drive_file").valid?, "one that is no more (P6-10)"
    assert_not door_run(payload_digest: nil).valid?
    assert_not door_run(presence: nil).valid?
    assert_not door_run(harness: nil).valid?
    assert_not door_run(approval: nil).valid?
    assert_not door_run(tools: "create_file").valid?
    assert_not door_run(tools: [ nil ]).valid?
    assert_not door_run(presence: "ninguém").valid?
    assert_not door_run(host: "www.googleapis.com").valid?, "a door run names no host"
    assert_not entry(door: "docs").valid?, "an Outbound call's row carries no door columns"
    assert_not entry(tools: %w[ create_file ]).valid?
    assert_not entry(harness: harnesses(:claude_code)).valid?
    assert_not entry(approval: @approval).valid?
  end

  test "record_door_run writes the row the runner declares, before the agent starts" do
    written = nil
    acting_as(:owner) do
      ActiveRecord::Base.while_preventing_writes do
        written = record_door_run(bytes_out: 512)
      end
    end

    assert written.persisted?
    assert_equal "door.docs", written.purpose
    assert_equal 512, written.bytes_out
    assert_equal "owner_text", written.payload_class
    assert_equal true, written.allowed
    assert_equal "owner", written.presence
  end

  test "record_door_run reads whose hands from Current, and takes no word of the caller's for it" do
    acting_as(:relay) do
      # A relay runs on the agent's hands; the yes is the owner's, on the approval the row names.
      assert_equal "agent", record_door_run.presence
      assert_raises(ArgumentError) { record_door_run(presence: "owner") }
    end
  end

  private
    def entry(**attributes)
      EgressEntry.new(purpose: "memory.embeddings", host: "api.forno-demo.com", classification: "remote", allowed: true,
        bytes_out: 12, payload_class: "owner_text", **attributes)
    end

    def door_run(**attributes)
      EgressEntry.new(purpose: "door.docs", host: nil, classification: "remote", allowed: true, bytes_out: 64,
        payload_class: "owner_text", door: "docs", kind: "drive_doc", payload_digest: Approval.digest("# Relatório da semana"),
        presence: "owner", harness: harnesses(:claude_code), approval: @approval,
        tools: %w[ mcp__claude_ai_Google_Drive__create_file mcp__claude_ai_Google_Drive__get_file_metadata ], **attributes)
    end

    def record_door_run(**attributes)
      EgressEntry.record_door_run(door: "docs", kind: "drive_doc", payload_digest: Approval.digest("# Relatório da semana"),
        harness: harnesses(:claude_code), tools: %w[ mcp__claude_ai_Google_Drive__create_file ], approval: @approval, **attributes)
    end
end
