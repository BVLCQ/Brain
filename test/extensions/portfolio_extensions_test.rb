require "test_helper"

# The portfolio as two official extensions on the public API (N-02, N-07, spec/11): `processes` and `opportunities`,
# each registering its record type and commands, `opportunities` enhancing `processes` and exporting its record, its
# events, `opportunities.update` and the record-tab slot.
class PortfolioExtensionsTest < ActiveSupport::TestCase
  include TaskTestHelper

  setup do
    @registry = Brain::Extensions.registry
  end

  test "loads both official extensions with their record types and code prefixes" do
    assert_equal [ [ "opportunity", "opportunities", "OPP", "Opportunities::Opportunity" ], [ "process", "processes", "PROC", "Processes::Process" ] ],
      @registry.entries(:record_type).select { it.extension.in?(%w[ opportunities processes ]) }.map { [ it.key, it.extension, it.attributes[:prefix], it.attributes[:model] ] }
    assert_equal "processes", @registry.prefix_owner("PROC")
    assert_equal "opportunities", @registry.prefix_owner("OPP")
    assert_not Codes::WIDTHS.key?("PROC"), "the Core no longer holds the extensions' prefixes (R13)"
    assert_equal [ "PROC-0003", "OPP-0012" ], [ Codes.parse("proc-3"), Codes.parse(" opp-12 ") ]
  end

  test "registers every command with its undo or the reason it has none" do
    commands = @registry.entries(:command).to_h { [ it.key, it.attributes.slice(:kind, :gate, :inverse) ] }

    assert_equal({ kind: "fact", gate: "none", inverse: "opportunities.update" }, commands["opportunities.update"])
    assert_equal({ kind: "owner_act", gate: "structural", inverse: nil }, commands["opportunities.promote"])
    assert_equal({ kind: "owner_act", gate: "reason", inverse: "processes.reinstate" }, commands["processes.retire"])
    assert @registry.entries(:command).reject { it.attributes[:kind] == "read" }.all? { it.attributes[:inverse] || it.attributes[:irreversible] }
    assert @registry.entries(:command).all? { I18n.exists?(it.attributes[:summary]) }, "every summary is a PT-BR string"
    assert @registry.entries(:command).all? { it.attributes[:irreversible].nil? || I18n.exists?(it.attributes[:irreversible]) }
  end

  test "makes opportunities enhance processes, never require it" do
    opportunities = @registry.manifest("opportunities")

    assert_equal({ "processes" => ">=1.0 <2" }, opportunities.enhances)
    assert_empty opportunities.requires
    assert_empty @registry.manifest("processes").enhances
    assert_equal %w[ opportunities opportunity_drive ], Extension.resolver.contract_users("processes")
    assert_equal %w[ google opportunities ], @registry.manifest("opportunity_drive").requires.keys.sort, "a one-pager names the process when there is one, and needs none"
  end

  test "exports the opportunity record, its events, opportunities.update and the record-tab slot" do
    exports = @registry.manifest("opportunities").exports

    assert_equal %w[ code title status kind area_slug process_code goal_code project_code deliverable_code problem suggestion gain hours_saved score impact confidence ease ice_suggested evidence ], exports.dig("records", "opportunity")
    assert_equal %w[ opportunity_added opportunity_revised opportunity_renamed opportunity_status_changed opportunity_scored
      opportunity_evidenced opportunity_promoted ], exports["events"]
    assert_equal [ "opportunities.update" ], exports["commands"]
    assert_equal({ "record_tab" => [ "opportunity" ] }, exports["slots"])
    assert_equal %w[ code title area_slug status hours_per_month ], @registry.manifest("processes").exports.dig("records", "process")
  end

  test "turns opportunities on without processes, and keeps it on when processes goes off" do
    assert_equal [ "opportunities" ], acting_as(:owner) { extensions(:opportunities).turn_on }
    assert_not extensions(:processes).reload.enabled

    acting_as(:owner) { extensions(:processes).turn_on }
    assert_equal [ "processes" ], acting_as(:owner) { extensions(:processes).turn_off }
    assert extensions(:opportunities).reload.enabled
  end

  test "records the events the manifests export, so the snapshots tell the truth" do
    acting_as(:owner) { extensions(:processes).turn_on }
    process = acting_as(:owner) { Processes::Process.add(title: "Pesar a farinha", area: "producao", recurrence: "diaria", duration: "10m") }
    acting_as(:owner) { process.revise(duration: "15m") }
    acting_as(:owner) { process.retire(reason: "balança automática") }
    acting_as(:owner) { process.reinstate }

    opportunity = acting_as(:owner) { Opportunities::Opportunity.add(title: "Balança ligada ao caderno", area: "producao", process: process.code) }
    acting_as(:owner) { opportunity.revise(gain: "menos desperdício") }
    acting_as(:owner) { opportunity.rename("Balança que anota sozinha") }
    acting_as(:owner) { opportunity.change_status("triagem") }
    acting_as(:owner) { opportunity.rate(impact: 2, confidence: 2, ease: 4) }
    acting_as(:owner) { opportunity.add_evidence(source: "SRC-0001") }
    acting_as(:owner) { opportunity.promote(level: "goal") }

    assert_equal @registry.manifest("processes").exports["events"], process.events.order(:id).pluck(:action)
    assert_equal @registry.manifest("opportunities").exports["events"], opportunity.events.order(:id).pluck(:action)
  end
end
