require "test_helper"

# A gate's rules apart from any request (P3-04, Gate): what its ticket binds, who may answer it and how, and what a
# command that declares one must declare with it. Its requests, for every presence, are test/integration/gates_test.rb.
class GateTest < ActiveSupport::TestCase
  DOOR = Brain::Commands::Declaration.build("fixtures.door_sync", controller_path: "x", action: :create, kind: :door, gate: :exact_payload,
    irreversible: true, ui: false, example: {})

  test "binds the command, the destination and the payload in one digest, whatever the order of the payload's keys" do
    gate = Gate.new(DOOR, payload: { "b" => 1, "a" => [ 2, { "d" => 3, "c" => 4 } ] }, destination: "Google Agenda")
    same = Gate.new(DOOR, payload: { "a" => [ 2, { "c" => 4, "d" => 3 } ], "b" => 1 }, destination: "Google Agenda")

    assert_equal gate.digest, same.digest
    assert_equal Approval.digest(command: "fixtures.door_sync", destination: "Google Agenda", payload: { "a" => [ 2, { "c" => 4, "d" => 3 } ], "b" => 1 }), gate.digest
    assert_not_equal gate.digest, Gate.new(DOOR, payload: gate.payload, destination: "Google Drive").digest
    assert_not_equal gate.digest, Gate.new(DOOR, payload: gate.payload.merge("b" => 2), destination: "Google Agenda").digest
    assert_equal gate.digest.first(8), gate.short_digest
  end

  test "lets the owner through with a ticket for what would run now, and answers its nonce" do
    gate = Gate.new(DOOR, payload: { "title" => "x" }, destination: "y")

    nonce = acting_as(:owner) { gate.admit(ticket: gate.ticket) }

    assert_match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/, nonce)
    assert_not_equal nonce, acting_as(:owner) { gate.admit(ticket: gate.ticket) }, "each ticket has its own nonce"
  end

  test "refuses the owner a missing, expired, foreign or stale ticket" do
    gate = Gate.new(DOOR, payload: { "title" => "x" }, destination: "y")
    ticket = gate.ticket

    acting_as(:owner) do
      assert_gate_refused(/precisa da aprovação/) { gate.admit(ticket: nil) }
      assert_gate_refused(/o conteúdo mudou/) { Gate.new(DOOR, payload: { "title" => "z" }, destination: "y").admit(ticket:) }
      assert_gate_refused(/expirou/) { gate.admit(ticket: ticket.reverse) }
      assert_gate_refused(/expirou/) { gate.admit(ticket: 12) }
      travel(Gate::TICKET_TTL + 1.second) { assert_gate_refused(/expirou/) { gate.admit(ticket:) } }
    end
  end

  test "never takes a ticket as the answer of anyone but the owner in his session, and approves nothing for them" do
    gate = Gate.new(DOOR, payload: {}, destination: "y")
    ticket = gate.ticket

    # Who else may act at all is the command's class (the layer's policy, the model's checks), never the gate's.
    %i[ agent unattended system ].each { |who| assert_nil acting_as(who) { gate.admit(ticket:) }, who }
    assert_nil Current.set(presence: "agent", actor_name: "claude-code", quote: "ok") { gate.admit }
    error = assert_raises(Brain::Error::GateRequired) { Current.set(presence: "agent", actor_name: "claude-code", quote: "pode") { gate.admit } }
    assert_equal "fixtures.door_sync: exige a resposta literal do dono ('ok' ou 'aprovo') — recebido 'pode'", error.message,
      "the relay refusal names the command the gate guards, never another act"
  end

  test "asks a reason gate's reason of every voice, and approves nothing for an agent alone" do
    reason = Brain::Commands::Declaration.build("fixtures.drop", controller_path: "x", action: :create, kind: :fact, gate: :reason,
      irreversible: true, ui: false, example: {}, params: { reason: { type: :string } })
    gate = Gate.new(reason, payload: {}, destination: "y")

    assert_nil acting_as(:agent) { gate.admit(reason: "o fornecedor desistiu") }
    assert_nil acting_as(:unattended) { gate.admit(reason: "o fornecedor desistiu") }
    error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { gate.admit(reason: "  \u0085") } }
    assert_equal "reason", error.details[:field]
  end

  test "makes a command with a structural or reason gate declare a reason the gate, not the schema, requires" do
    build = ->(gate, params) { Brain::Commands::Declaration.build("fixtures.x", controller_path: "x", action: :x, kind: :owner_act, gate:, inverse: "fixtures.x", ui: false, example: {}, params:) }

    %i[ structural reason ].each do |gate|
      assert_raises(ArgumentError) { build.(gate, {}) }
      assert_raises(ArgumentError) { build.(gate, { reason: { type: :string, required: true } }) }
      assert_raises(ArgumentError) { build.(gate, { reason: :integer }) }
      assert_equal "reason", build.(gate, { reason: { type: :string, max: 500 } }).params.keys.sole
      assert_not_includes build.(gate, { reason: :string }).schema["required"], "reason"
    end
  end

  test "keeps a ticket's nonce once: a second approval with it is refused by the unique index, as a PT-BR refusal" do
    event = acting_as(:owner) { tasks(:forno).park; tasks(:forno).events.last }
    acting_as(:owner) { Approval.grant(event, via: "ui", command: "x.y", nonce: "n-1") }

    error = assert_raises(Brain::Error::GateRequired) { acting_as(:owner) { Approval.grant(event, via: "ui", command: "x.y", nonce: "n-1") } }
    assert_equal "x.y: esta aprovação já foi usada — cada aprovação vale uma vez", error.message
    acting_as(:owner) { Approval.grant(event, via: "ui", command: "x.y") }
    acting_as(:owner) { Approval.grant(event, via: "ui", command: "x.y") }
    assert_equal 2, Approval.where(nonce: nil).count, "relayed approvals and approvals outside a command keep no nonce, as many as there are"
  end

  private
    def assert_gate_refused(message, &block)
      error = assert_raises(Brain::Error::GateRequired, &block)
      assert_match message, error.message
    end
end
