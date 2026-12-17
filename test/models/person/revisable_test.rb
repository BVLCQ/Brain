require "test_helper"

# Editing someone and the names they answer to (Brain 2's `person update` and `person alias`, fold.rb `person.updated`),
# a fact any presence records, with its undo.
class Person::RevisableTest < ActiveSupport::TestCase
  test "changes only what it is given, records before and after, and nothing when nothing changed" do
    partner = people(:marina_demo)

    assert_difference -> { partner.events.count }, +1 do
      acting_as(:owner) { partner.revise(role: "sócia, confeitaria e compras", relation: "sócia") }
    end
    event = partner.events.sole
    assert_equal({ "role" => "sócia, chef de confeitaria" }, event.particulars["before"])
    assert_equal({ "role" => "sócia, confeitaria e compras" }, event.particulars["after"])

    assert_no_difference -> { Event.count } do
      acting_as(:owner) { partner.revise(role: "sócia, confeitaria e compras", aliases: [ "Chef-demo", "Mari-demo" ]) }
    end
  end

  test "undoes an edit back to what it was, a blank field included" do
    contractor = people(:caio_demo)
    acting_as(:owner) { contractor.revise(email: "caio-demo@example.com", name: "Caio-demo Obras") }

    acting_as(:owner) { contractor.events.sole.undo }

    assert_equal [ "Caio-demo", nil ], [ contractor.reload.name, contractor.email.presence ]
  end

  test "replaces the aliases: drops what is gone, adds what is new, keeps the rest as rows, and takes a new writing" do
    partner = people(:marina_demo)
    kept, gone = person_aliases(:mari).id, person_aliases(:marina_chef).id

    acting_as(:owner) { partner.revise(aliases: [ "MARI-DEMO", "Confeiteira-demo" ]) }

    assert_equal [ "Confeiteira-demo", "MARI-DEMO" ], partner.reload.aliases.map(&:name).sort
    assert_equal kept, partner.aliases.find_by(folded_name: "mari-demo").id
    assert_not PersonAlias.exists?(gone)
  end

  test "folds every kind of space, U+0085, U+2028 and U+2029 included, and keeps one alias per folded form" do
    contractor = people(:caio_demo)

    acting_as(:owner) { contractor.revise(aliases: [ "Empreiteiro\u2028Obras", "empreiteiro obras", " Empreiteiro\u0085Obras ", "Émpreiteiro\u2029Obras", "", "   ", "Caio-demo" ]) }

    assert_equal [ "Empreiteiro Obras" ], contractor.reload.aliases.map(&:name), "one per fold, blanks and the person's own name dropped"
    assert_equal contractor, Person.resolve("empreiteiro\u00a0obras")
  end

  test "refuses an alias over the name's length, and the owner's word" do
    contractor = people(:caio_demo)

    acting_as(:owner) do
      assert_raises(Brain::Error::Validation) { contractor.revise(aliases: [ "a" * 201 ]) }
      assert_raises(Brain::Error::Validation) { contractor.revise(aliases: [ "EU" ]) }
      assert_raises(Brain::Error::Validation) { contractor.revise(aliases: [ "\u2028Eu\u0085" ]) }
      contractor.revise(aliases: [ "a" * 200 ])
    end
    assert_equal [ 200 ], contractor.reload.aliases.map { it.name.length }
  end

  test "keeps an alias another person answers to, and names who shares it" do
    contractor = people(:caio_demo)

    acting_as(:owner) { contractor.revise(aliases: [ "Chef-demo", "Mari-demo" ]) }

    assert_equal({ "Chef-demo" => %w[ marina-demo heitor-demo ], "Mari-demo" => %w[ marina-demo ] }, contractor.shared_aliases)
    assert_raises(Brain::Error::Ambiguous) { Person.resolve("Mari-demo") }
  end

  test "refuses a blank or too long name, and keeps the slug" do
    acting_as(:owner) do
      [ "", " ", "\u2028", "x" * 201 ].each { |name| assert_raises(Brain::Error::Validation, name.inspect) { people(:caio_demo).revise(name:) } }
      people(:caio_demo).revise(name: "Caio-demo Reformas")
    end
    assert_equal "caio-demo", people(:caio_demo).reload.slug
  end

  test "leaves the owner's name, role and e-mail to his profile, but takes his aliases" do
    acting_as(:owner) do
      assert_raises(Brain::Error::Validation) { people(:voce).revise(role: "padeiro") }
      people(:voce).revise(aliases: [ "Padeiro-demo" ])
    end
    assert_equal [ "Padeiro-demo" ], people(:voce).reload.aliases.map(&:name)
  end

  test "refuses to edit a merged person" do
    acting_as(:owner) do
      people(:caio_demo).merge(into: people(:heitor_demo))
      error = assert_raises(Brain::Error::Validation) { people(:caio_demo).reload.revise(role: "x") }
      assert_match(/heitor-demo/, error.message)
    end
  end

  test "is recorded by every presence, an agent's and an unattended run's with their provenance" do
    %i[ owner relay agent unattended system ].each do |who|
      acting_as(who) { people(:caio_demo).revise(role: "empreiteiro #{who}", prov: ("observado" if who.in?(%i[ agent unattended ]))) }
      assert_equal "empreiteiro #{who}", people(:caio_demo).reload.role, who
    end
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { people(:caio_demo).revise(role: "sem fonte") } }
  end

  test "refuses an alias the owner's word, and drops the person's own names, when a person is added too" do
    acting_as(:owner) do
      assert_raises(Brain::Error::Validation) { Person.add(name: "Lia-demo", aliases: [ "eu" ]) }
      lia = Person.add(name: "Lia-demo", aliases: [ "Lia-demo", "LIA-DEMO", "Lili-demo" ])
      assert_equal [ "Lili-demo" ], lia.aliases.map(&:name)
    end
  end
end
