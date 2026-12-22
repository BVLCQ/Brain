require "test_helper"

# One process as Brain 2's model.process (`Processes::Row`, P4-04b): the ficha the read tool `process` answers, with the
# hours a month computed, the documents linked to it (mapped by the caller: DocLink is the Core's), the opportunities
# that would improve it (another extension's records, handed in), and its registration gaps.
class Processes::RowTest < ActiveSupport::TestCase
  test "answers Brain 2's ficha: the people by name, the hours computed, the opportunities handed in" do
    row = Processes::Row.new(processes_processes(:levain), opportunities: [ "OPP-0092" ]).to_h

    assert_equal %i[ added area docs duration_min executor_names executors gaps hours_month id io last_activity maturity notes
      opportunities owner owner_name pains per_month playbook prov recurrence retired_reason source status title tools ],
      row.keys.sort
    assert_equal({ id: "PROC-0091", title: "Alimentar o levain", area: "producao", status: "ativo", owner: "heitor-demo",
      owner_name: "Heitor-demo", executors: [ "heitor-demo", "marina-demo" ], executor_names: [ "Heitor-demo", "Marina-demo" ],
      recurrence: "diaria", per_month: nil, duration_min: 30, hours_month: 21.0, tools: [], io: nil, pains: [], maturity: nil,
      notes: [], docs: [], playbook: nil, gaps: [ "sem playbook" ], retired_reason: nil, source: "painel", prov: "declarado",
      opportunities: [ "OPP-0092" ] },
      row.except(:added, :last_activity))
  end

  test "answers the linked playbook and no playbook gap while the rest of the registration is there" do
    acting_as(:owner) do
      extensions(:processes).turn_on
      DocLink.link(target: "PROC-0091", kind: "playbook", ref: "https://example.com/playbooks/levain", title: "Caderno do levain",
        prov: "declarado", source: "painel")
    end
    docs = [ { "ref" => "https://example.com/playbooks/levain", "kind" => "playbook", "title" => "Caderno do levain",
      "date" => Current.today, "watch" => false, "read" => nil } ]

    row = Processes::Row.new(processes_processes(:levain), docs:).to_h
    assert_equal docs, row[:docs]
    assert_equal docs.first, row[:playbook]
    assert_equal [], row[:gaps], "owner, recurrence and duration are there, and the playbook is linked"

    assert_equal [ "sem playbook" ], Processes::Row.new(processes_processes(:caixa)).to_h[:gaps],
      "the caixa's registration is whole but its playbook is not linked"
  end

  test "answers none of the gaps for a retired process, whatever its registration lacks" do
    acting_as(:owner) do
      @process = Processes::Process.add(title: "Fornada da noite", area: "producao", prov: "declarado", source: "painel")
      @process.retire(reason: "o forno novo não precisa", occurred_on: Current.today)
    end

    row = Processes::Row.new(@process, events: @process.events.order(:id).to_a).to_h
    assert_equal [], row[:gaps], "Brain 2 reads a process's gaps only while it is active"
    assert_equal "o forno novo não precisa", row[:retired_reason]
  end

  test "reads the dates from the process's own events, in the order they were kept" do
    acting_as(:owner) do
      @process = Processes::Process.add(title: "Fornada da noite", area: "producao", recurrence: "semanal", duration: "1h",
        prov: "declarado", source: "painel", occurred_on: Date.new(2026, 11, 20))
      @process.revise(recurrence: "diaria", prov: "declarado", source: "painel", occurred_on: Date.new(2026, 11, 25))
    end

    row = Processes::Row.new(@process, events: @process.events.order(:id).to_a).to_h
    assert_equal "2026-11-20", row[:added]
    assert_equal "2026-11-25", row[:last_activity], "the day of its last kept event"
    assert_equal 21.0, row[:hours_month], "twenty-one runs a month, one hour each, one executor"
  end

  test "reads the same ficha for every presence" do
    reads = PRESENCE_CASES.keys.map { |who| acting_as(who) { Processes::Row.new(processes_processes(:levain)).to_h } }

    assert_equal 1, reads.uniq.size
  end
end
