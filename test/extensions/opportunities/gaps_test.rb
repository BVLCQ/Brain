require "test_helper"

# The portfolio's gaps (`Opportunities::Gaps`, P4-04b): what the read tool `portfolio_overview` answers under `gaps` —
# the areas no active process covers, the active processes with an incomplete registration (handed in by the caller),
# the live opportunities with no ICE or only a suggested one, and the ones standing still. While `processes` is off its
# two gaps are not answers, and the total sums what is here.
class Opportunities::GapsTest < ActiveSupport::TestCase
  test "counts the live opportunities with no ICE and with only a suggested one" do
    gaps = Opportunities::Gaps.new(processes: nil, today: Current.today).to_h

    assert_equal({ no_ice: [ "OPP-0091" ], ice_suggested: [ "OPP-0092" ], stale: [], total: 2 }, gaps)
  end

  test "places each area no active process covers, and each process handed in with an incomplete registration" do
    processes = [
      Opportunities::Gaps::Process.new(id: "PROC-0091", area: "producao", gaps: []),
      Opportunities::Gaps::Process.new(id: "PROC-0092", area: "financeiro", gaps: [ "sem playbook" ])
    ]

    gaps = Opportunities::Gaps.new(processes:, today: Current.today).to_h

    assert_equal({ areas_without_process: [ "atendimento" ], processes: [ { id: "PROC-0092", gaps: [ "sem playbook" ] } ],
      no_ice: [ "OPP-0091" ], ice_suggested: [ "OPP-0092" ], stale: [], total: 4 }, gaps)
  end

  test "marks a live opportunity standing still for over a month, the stillest first, and none whose last day is recent" do
    acting_as(:owner) do
      @old = Opportunities::Opportunity.add(title: "Forno que esfria", area: "producao", kind: "melhoria-de-processo",
        prov: "declarado", source: "painel", occurred_on: Date.new(2026, 10, 1))
      @new = Opportunities::Opportunity.add(title: "Etiquetas por encomenda", area: "atendimento", kind: "novo-processo",
        prov: "declarado", source: "painel", occurred_on: Date.new(2026, 11, 20))
    end

    gaps = Opportunities::Gaps.new(processes: nil, today: Date.new(2026, 12, 14)).to_h

    assert_equal [ { id: @old.code, days: 74 } ], gaps[:stale], "added seventy-four days ago and never touched again"
    assert_not_includes gaps[:stale].map { it[:id] }, @new.code
  end

  test "reads a stale day from the opportunity's own events, not the documents'" do
    acting_as(:owner) do
      @opportunity = Opportunities::Opportunity.add(title: "Compra conjunta", area: "financeiro", kind: "estruturante",
        prov: "declarado", source: "painel", occurred_on: Date.new(2026, 10, 5))
    end
    doc = DocLink.create!(target_code: @opportunity.code, kind: "outro", ref: "https://example.com/notas", linked_on: Date.new(2026, 12, 10))
    acting_as(:owner) { doc.track_event :linked, prov: "declarado", source: "painel", occurred_on: Date.new(2026, 12, 10) }

    gaps = Opportunities::Gaps.new(processes: nil, today: Date.new(2026, 12, 14)).to_h

    assert_equal [ { id: @opportunity.code, days: 70 } ], gaps[:stale], "the document's day stays on the link"
  end

  test "reads the same gaps for every presence" do
    reads = PRESENCE_CASES.keys.map { |who| acting_as(who) { Opportunities::Gaps.new(processes: nil, today: Current.today).to_h } }

    assert_equal 1, reads.uniq.size
  end
end
