require "test_helper"

# "O que o agente fez sozinho" (D-03): the day's autonomous changes, those an agent or an Auto-sync run made alone on a
# hard signal, each with its evidence and whether it was undone.
class Event::DoneAloneTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "lists what an agent and an Auto-sync run did alone today, in order, with the evidence" do
    acting_as(:agent) { tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    acting_as(:unattended) { tasks(:orcamento_forno).close(evidence: evidences(:dono_disse), prov: "declarado", source: "chat") }

    done = Event.done_alone.to_a

    assert_equal [ [ "TASK-0901", "agent" ], [ "TASK-0903", "unattended" ] ], done.map { [ it.code, it.presence ] }
    assert_equal [ evidences(:forno_conferido), evidences(:dono_disse) ], done.map(&:evidence)
  end

  test "leaves out what the owner did, in person or relayed, and the agent's facts" do
    acting_as(:owner) { tasks(:forno).close(evidence: evidences(:forno_conferido)) }
    acting_as(:relay) { tasks(:forno_novo).close(evidence: evidences(:forno_conferido)) }
    acting_as(:agent) { tasks(:cardapio).add_note("A Marina-demo mandou a lista.", prov: "observado") }
    acting_as(:system) { tasks(:das).close(evidence: evidences(:forno_conferido)) }

    assert_empty Event.done_alone
  end

  test "keeps an undone change on the list, marked undone" do
    acting_as(:agent) { tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    acting_as(:owner) { Event.done_alone.sole.undo }

    assert Event.done_alone.sole.undone?
    assert tasks(:forno).reload.open?
  end

  test "reads the day in the machine's zone" do
    travel_to Time.utc(2026, 12, 15, 2, 30) do
      acting_as(:agent) { tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    end

    assert_equal %w[ TASK-0901 ], Event.done_alone(on: Date.new(2026, 12, 14)).map(&:code)
    assert_empty Event.done_alone(on: Date.new(2026, 12, 15))
    assert_equal Date.new(2026, 12, 14), Current.today
    assert_equal %w[ TASK-0901 ], Event.done_alone.map(&:code)
  end
end
