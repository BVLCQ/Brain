require "test_helper"

# The egress register (P1-16, H-06, spec/01 §7): when, purpose, host, bytes out and payload class, never the content;
# a row is never changed once written.
class EgressEntryTest < ActiveSupport::TestCase
  test "keeps when, purpose, host, classification, the decision, bytes out and payload class, and a door run's columns, and nothing else" do
    assert_equal %w[ id purpose host classification allowed bytes_out payload_class created_at
      door kind payload_digest presence tools harness_id approval_id ].sort, EgressEntry.column_names.sort
  end

  test "takes a purpose from the closed list only" do
    (Outbound::PURPOSES + %w[ extension.caderno extension.forno_2 ]).each do |purpose|
      assert entry(purpose:).valid?, purpose
    end

    [ nil, "", "memory", "door.google", "door.google.calendar", "Memory.llm", "memory.llm ", "extension.", "extension.X",
      "extension.a", "extension.#{"a" * 41}", "extension.caderno\n", "update.check\u2028" ].each do |purpose|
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

  private
    def entry(**attributes)
      EgressEntry.new(purpose: "memory.embeddings", host: "api.forno-demo.com", classification: "remote", allowed: true,
        bytes_out: 12, payload_class: "owner_text", **attributes)
    end
end
