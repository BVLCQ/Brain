require "test_helper"

# Each extension acts with its own scoped identity (P1-17, spec/11 §5.4, R5, R7, D-10): its writes record
# `actor_kind: extension` and its name, under the presence that drove it; it writes only through commands, and another
# extension's data only through that one's exported commands; it never lowers a Core gate and never approves. One
# refusal test per rule, then the presence table for the extension actor.
class Brain::Extensions::IdentityTest < ActiveSupport::TestCase
  include TaskTestHelper

  PRESENCES = %i[ owner agent relay unattended system ].freeze
  SOURCED = { prov: "observado", source: "SRC-0001" }.freeze

  # What a subscriber sees of Current while the Core hands it an event.
  class Probe
    def self.seen
      @seen ||= []
    end

    def self.call(_event)
      seen << [ Current.actor_kind, Current.actor_name, Current.quote, Current.presence ]
    end
  end

  setup do
    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
    end
    Probe.seen.clear
  end

  # Identity

  PRESENCES.each do |who|
    test "records the extension's own identity on its writes, under the #{who} presence that drove it" do
      process = as_extension(:processes, who) do
        Brain::Extensions.run("processes.add") { Processes::Process.add(title: "Limpar o forno", area: "producao", **SOURCED) }
      end

      event = process.events.sole
      assert_equal [ "extension", "processes", PRESENCE_CASES[who][:presence], nil ],
        [ event.actor_kind, event.actor_name, event.presence, event.quote ]
    end
  end

  test "hands each subscriber the event as its own extension, never as the caller" do
    registry = Brain::Extensions::Registry.new
    registry.register(:subscription, extension: "processes", key: "task_closed probe", action: "task_closed", to: Probe.name)
    event = Event.new(action: "task_closed", code: "TASK-0901", particulars: {}, occurred_on: Current.today, presence: "agent", actor_kind: "agent")

    acting_as(:relay) do
      registry.deliver(event)
      assert_equal [ "agent", "claude-code", "pode registrar" ], [ Current.actor_kind, Current.actor_name, Current.quote ]
    end

    assert_equal [ [ "extension", "processes", nil, "agent" ] ], Probe.seen
  end

  test "refuses an extension taking another extension's identity, running nothing" do
    ran = false

    as_extension(:processes) do
      assert_refused(:identity_taken) do
        Brain::Extensions.acting_as(:opportunities) { Brain::Extensions.run("opportunities.status") { ran = true } }
      end
      assert_equal "processes", Current.acting_extension
      Brain::Extensions.acting_as(:processes) { assert_equal "processes", Current.acting_extension }
    end
    assert_not ran
  end

  test "hands a subscriber the event as its own extension while another extension acts" do
    registry = Brain::Extensions::Registry.new
    registry.register(:subscription, extension: "opportunities", key: "task_closed probe", action: "task_closed", to: Probe.name)
    event = Event.new(action: "task_closed", code: "TASK-0901", particulars: {}, occurred_on: Current.today, presence: "owner", actor_kind: "extension")

    as_extension(:processes) do
      registry.deliver(event)
      assert_equal [ "extension", "processes" ], [ Current.actor_kind, Current.actor_name ]
    end

    assert_equal [ [ "extension", "opportunities", nil, "owner" ] ], Probe.seen
  end

  test "refuses an identity that names no extension" do
    [ nil, "", "Processes", "um nome" ].each do |name|
      assert_raises(ArgumentError, name.inspect) { Brain::Extensions.acting_as(name) { } }
    end
  end

  # R5: writes only through commands

  test "refuses an extension's write outside a command, recording nothing" do
    assert_no_difference [ -> { Event.count }, -> { Processes::Process.count }, -> { Question.count } ] do
      as_extension(:processes) do
        assert_refused(:write_outside_command) { Processes::Process.add(title: "Limpar o forno", area: "producao", **SOURCED) }
        assert_refused(:write_outside_command) { Processes::Process.create!(title: "Limpar o forno", area_slug: "producao", status: "ativo") }
        assert_refused(:write_outside_command) { processes_processes(:levain).revise(title: "Alimentar o levain cedo", **SOURCED) }
        assert_refused(:write_outside_command) { Question.ask(text: "Quem limpa o forno?", **SOURCED) }
      end
    end
    assert_equal "Alimentar o levain", processes_processes(:levain).reload.title
  end

  # Another extension's data only through its exported commands

  test "changes another extension's record through the command that extension exports, naming the caller" do
    as_extension(:processes) do
      Brain::Extensions.run("opportunities.update") { opportunities_opportunities(:encomendas).revise(problem: "as encomendas se perdem", **SOURCED) }
    end

    event = opportunities_opportunities(:encomendas).events.sole
    assert_equal [ "opportunity_revised", "extension", "processes" ], [ event.action.to_s, event.actor_kind, event.actor_name ]
  end

  test "refuses another extension's command that it does not export, running nothing" do
    ran = false

    as_extension(:processes) { assert_refused(:command_not_exported) { Brain::Extensions.run("opportunities.status") { ran = true } } }
    as_extension(:opportunities) { assert_refused(:command_not_exported) { Brain::Extensions.run("processes.update") { ran = true } } }
    assert_not ran
  end

  test "refuses a write to another extension's records inside its own command, recording nothing" do
    assert_no_difference -> { Event.count } do
      as_extension(:opportunities) do
        Brain::Extensions.run("opportunities.update") do
          assert_refused(:record_not_owned) { processes_processes(:levain).revise(title: "Alimentar o levain cedo", **SOURCED) }
          assert_refused(:record_not_owned) { Processes::Process.create!(title: "Limpar o forno", area_slug: "producao", status: "ativo") }
        end
      end
    end
    assert_equal "Alimentar o levain", processes_processes(:levain).reload.title
  end

  test "refuses a command that is unknown, or whose extension or caller is off" do
    as_extension(:processes) { assert_refused(:command_unknown) { Brain::Extensions.run("loaves.bake") { } } }

    acting_as(:owner) { extensions(:opportunities).turn_off }
    as_extension(:processes) { assert_refused(:extension_off) { Brain::Extensions.run("opportunities.update") { } } }

    acting_as(:owner) { extensions(:processes).turn_off }
    as_extension(:processes) { assert_refused(:extension_off) { Brain::Extensions.run("processes.add") { } } }
  end

  test "reads another extension's record only as its manifest exports it" do
    record = as_extension(:processes) { Brain::Extensions.find_record("OPP-0091") }

    assert_equal Brain::Extensions.registry.manifest("opportunities").exports.dig("records", "opportunity"), record.keys
    assert record.frozen?
  end

  # R7: never lowers a Core gate

  test "never lowers a gate: the extension does not borrow the owner's, a relay's or the system's voice" do
    PRESENCES.each do |who|
      expected = who == :unattended ? Brain::Error::ForbiddenPresence : Brain::Error::GateRequired

      assert_no_difference -> { Event.count } do
        as_extension(:opportunities, who) do
          assert_raises(expected, "status × #{who}") do
            Brain::Extensions.run("opportunities.status") { opportunities_opportunities(:encomendas).change_status("priorizada") }
          end
          assert_raises(expected, "plan × #{who}") do
            Brain::Extensions.run("opportunities.promote") { Brain::Extensions::Planning.add("goal", title: "Abrir a segunda loja") }
          end
        end
        as_extension(:processes, who) do
          assert_raises(expected, "retire × #{who}") { Brain::Extensions.run("processes.retire") { processes_processes(:levain).retire(reason: "parou") } }
        end
      end
    end
    assert_equal [ "triagem", "ativo" ], [ opportunities_opportunities(:encomendas).reload.status, processes_processes(:levain).reload.status ]
  end

  test "refuses, in the catalog, a door without the exact payload and a command named outside the extension" do
    registry = Brain::Extensions::Registry.new
    points = Brain::Extensions::Points.new(registry, Brain::Extensions::Manifest.parse("name" => "batches", "version" => "1.0.0", "requires_brain" => ">=3.0 <4"))

    %w[ none confirm reason structural typed_consent ].each do |gate|
      assert_refused(:door_gate) { points.command "batches.share", summary: "batches.commands.share", kind: "door", gate:, irreversible: "saiu" }
    end
    assert_refused(:command_foreign) { points.command "tasks.close", summary: "batches.commands.close", kind: "fact", inverse: "tasks.reopen" }
    assert_refused(:command_foreign) { points.command "batchesx.bake", summary: "batches.commands.bake", kind: "read" }

    points.command "batches.share", summary: "batches.commands.share", kind: "door", gate: "exact_payload", irreversible: "saiu"
    assert_equal [ "batches.share" ], registry.entries(:command).map(&:key)

    # What a ruling lets go at one press (J-08) has no gate, and no other of the same door does without one.
    door = { "tools" => [ "update_file" ], "approval" => { "close" => "per_item_exact_payload" }, "interactive_only" => [ "rename" ] }
    points = Brain::Extensions::Points.new(registry, Brain::Extensions::Manifest.parse({ "name" => "opportunity_drive", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "doors" => { "opportunity_drive" => door } }, true))
    [ [ "close", "none" ], [ "rename_over", "none" ], [ "rename", "confirm" ] ].each do |action, gate|
      assert_refused(:door_gate) { points.command "opportunity_drive.#{action}", summary: "opportunity_drive.commands.rename", kind: "door", gate:, irreversible: "saiu" }
    end
    points.command "opportunity_drive.rename", summary: "opportunity_drive.commands.rename", kind: "door", irreversible: "saiu"
  end

  # R7, D-10: never approves

  test "never approves, nor withdraws an approval, whatever presence drove it" do
    approval = acting_as(:owner) { Approval.grant(tasks(:forno), via: "ui") }

    PRESENCES.each do |who|
      expected = who == :unattended ? Brain::Error::ForbiddenPresence : Brain::Error::GateRequired

      assert_no_difference [ -> { Approval.count }, -> { Event.count } ] do
        as_extension(:opportunities, who) do
          assert_raises(expected, "grant × #{who}") { Approval.grant(tasks(:forno), via: "ui") }
          assert_raises(expected, "grant in a command × #{who}") do
            Brain::Extensions.run("opportunities.update") { Approval.grant(tasks(:forno), via: "mcp") }
          end
          assert_raises(expected, "withdraw × #{who}") do
            Brain::Extensions.run("opportunities.update") { approval.reload.withdraw(**SOURCED) }
          end
        end
      end
    end
    assert_not approval.reload.withdrawn?
  end

  # The presence table for the extension actor (spec/03 §7, ADR-0003): each class × the presence that drove it.

  # nil is allowed; :hard_signal is allowed on a hard signal and `gate_required` on anything else (D-01).
  EXPECTED = {
    #             fact autonomous    owner_act             door                  approval
    owner: [ nil, :hard_signal, "gate_required", "gate_required", "gate_required" ],
    agent: [ nil, :hard_signal, "gate_required", "gate_required", "gate_required" ],
    relay: [ nil, :hard_signal, "gate_required", "gate_required", "gate_required" ],
    unattended: [ nil, :hard_signal, "forbidden_presence", "forbidden_presence", "forbidden_presence" ],
    system: [ nil, :hard_signal, "gate_required", "gate_required", "gate_required" ]
  }.freeze

  EXPECTED.each do |who, row|
    test "answers every class for an extension driven by #{who}" do
      as_extension(:processes, who) do
        assert_equal [ who == :unattended ? "unattended" : "extension", false, true, false ],
          [ Current.voice, Current.owner_voice?, Current.agent_voice?, Current.relaying? ]

        (Autonomy::Policy::KINDS + [ "approval" ]).zip(row).each do |kind, cell|
          [ nil, "pr_merged" ].each do |evidence|
            expected = cell == :hard_signal ? ("gate_required" unless evidence) : cell

            if expected
              error = assert_raises(Brain::Error.for(expected), "#{kind} × #{who} × #{evidence.inspect}") do
                Autonomy::Policy.authorize(kind, action: "batch_#{kind}", evidence:)
              end
              assert_no_match(/translation missing/i, error.message)
            else
              assert_nil Autonomy::Policy.authorize(kind, action: "batch_#{kind}", evidence:), "#{kind} × #{who} × #{evidence.inspect}"
            end
          end
        end
      end
    end
  end

  private
    def as_extension(name, who = :owner, &)
      acting_as(who) { Brain::Extensions.acting_as(name, &) }
    end

    def assert_refused(reason, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_equal reason, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end
end
