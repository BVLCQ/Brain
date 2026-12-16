require "test_helper"

# A person's page (K-03; the owner's pick D of `pessoa`): what they owe the owner and what he owes them, each with its
# due date, the decisions made together, their projects and the documents that cite them, over a constant number of
# queries.
class Person::PageTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "gives each task line its due date and how late it is" do
    owed = Person::Page.new("caio-demo").owes_me.sole
    owing = Person::Page.new("marina-demo").i_owe.sole

    assert_equal [ "TASK-0903", Date.new(2026, 12, 16), 0 ], owed.to_h.values_at(:id, :due_on, :days_late)
    assert_equal [ "TASK-0908", Date.new(2026, 12, 12), 2, "PROJ-92" ], owing.to_h.values_at(:id, :due_on, :days_late, :project)
  end

  test "marks a decision made together that was superseded, with its provenance" do
    decision = Person::Page.new("marina-demo").decisions.sole

    assert_equal [ "DEC-0901", "substituida", "declarado" ], decision.to_h.values_at(:id, :status, :prov)
  end

  test "names the person's projects and the latest documents that cite them" do
    page = Person::Page.new("marina-demo")

    assert_equal [ [ "PROJ-91", "Reforma da loja" ], [ "PROJ-92", "Cardápio de Natal" ] ], page.projects.map { [ it.id, it.title ] }
    assert_equal [ [ "SRC-0901", "Reunião da obra", "reuniao", Date.new(2026, 12, 10) ], [ "SRC-0903", "Receitas de Natal", "documento", Date.new(2026, 12, 9) ] ],
      page.documents.map { it.to_h.values_at(:id, :title, :kind, :date) }
  end

  test "has nothing to list beyond what someone owes when the records name them nowhere else" do
    page = Person::Page.new("sonia-demo")

    assert_equal %w[ TASK-0904 ], page.owes_me.map(&:id)
    assert_equal [ [], [], [], [] ], [ page.i_owe, page.decisions, page.projects, page.documents ]
  end

  test "reads a person's page in the same number of queries however much there is" do
    record = ->(mine, theirs, decided) do
      acting_as(:owner) do
        Task.open(title: mine, people: [ "marina-demo" ], project: "PROJ-92")
        Task.open(title: theirs, owner: "marina-demo", list: "waiting", due_on: "2026-12-20")
        Decision.make(title: decided, decided_by: [ "eu", "marina-demo" ], project: "PROJ-92")
      end
    end
    read = -> { queries_in { Person::Page.new("marina-demo").then { [ it.owes_me, it.i_owe, it.decisions, it.projects, it.documents ] } } }

    record.call("Provar o panetone", "Mandar as fotos do bolo", "Panetone só por encomenda")
    before = read.call
    record.call("Lavar as formas de pudim", "Trazer o laudo da balança", "Rabanada todo sábado")

    assert_equal before, read.call
  end
end
