require "test_helper"

# `person add` and the form's "nova pessoa" (E-forms-map 39, P3-03): the slug comes from the name, a name or a slug that
# someone has is refused with who has it, and the event is recorded in the same transaction.
class PersonAddTest < ActiveSupport::TestCase
  test "adds a person with a slug from the name, without accents, spaces or punctuation, and records it" do
    person = acting_as(:owner) { Person.add(name: "  Ana  Lúcia d'Ávila ", aliases: [ "Aninha", "", "aninha" ], role: "contadora", email: "ana@exemplo.test") }

    assert_equal [ "ana-lucia-d-avila", "Ana Lúcia d'Ávila", "contadora", "ana@exemplo.test", [ "Aninha" ] ],
      [ person.slug, person.name, person.role, person.email, person.aliases.map(&:name) ]
    event = person.events.sole
    assert_equal [ "person_added", "declarado", "owner" ], [ event.action, event.prov, event.presence ]
    assert_equal "ana-lucia-d-avila", event.particulars.dig("after", "slug")
    assert_equal [ "Aninha" ], event.particulars.dig("after", "aliases")
    assert_equal person, Person.resolve("aninha")
  end

  test "takes the slug it is given, and refuses one that is not a slug, is too long, is the owner's word or has a page of its own" do
    assert_equal "ana", acting_as(:owner) { Person.add(name: "Ana Souza", slug: "ana") }.slug

    [ "Ana", "ana souza", "-ana", "ana-", "eu", "nova", "a" * 49, "ana\u2028", "ânâ" ].each do |slug|
      assert_raises(Brain::Error::Validation, slug.inspect) { acting_as(:owner) { Person.add(name: "Outra Pessoa", slug:) } }
    end
  end

  test "refuses a slug or a name someone has, naming who has it, and adds nothing" do
    assert_no_difference [ -> { Person.count }, -> { Event.count } ] do
      error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Person.add(name: "Nova Pessoa", slug: "marina-demo") } }
      assert_equal "slug", error.details[:field]
      assert_match "marina-demo", error.message

      error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Person.add(name: " MARINA-demo ") } }
      assert_equal "name", error.details[:field]
      assert_match "já é marina-demo", error.message

      assert_raises(Brain::Error::Validation) { acting_as(:owner) { Person.add(name: "Sônia-demo") } }
    end
  end

  test "adds a true homonym, the same name, when it is given a slug of its own, as the refusal says" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Person.add(name: "Marina-demo") } }
    assert_equal [ "person_added: 'Marina-demo' já é marina-demo; se for outra pessoa, adicione-a com um id curto próprio, diferente de marina-demo", "name" ],
      [ error.message, error.details[:field] ]

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Person.add(name: "Marina-demo", slug: "marina-demo") } }
    assert_equal [ "person_added: já existe uma pessoa com o id curto 'marina-demo'", "slug" ], [ error.message, error.details[:field] ]

    person = acting_as(:owner) { Person.add(name: "Marina-demo", slug: "marina-outra") }

    assert_equal [ "marina-outra", "Marina-demo" ], [ person.slug, person.name ]
    assert_equal "Marina-demo", person.events.sole.particulars.dig("after", "name")
    assert_equal "Marina-demo", people(:marina_demo).reload.name
  end

  test "refuses a name with no letters, or none at all" do
    [ nil, "", "   ", "\u2028", "!!!", "---" ].each do |name|
      assert_raises(Brain::Error::Validation, name.inspect) { acting_as(:owner) { Person.add(name:) } }
    end
  end

  test "answers to the presence: the owner, an agent that states its source, a relay, and never an unattended run without one" do
    assert_equal "ana", acting_as(:owner) { Person.add(name: "Ana") }.slug
    assert_equal "bia", acting_as(:relay) { Person.add(name: "Bia", prov: "declarado", source: "chat") }.slug
    assert_equal "cris", acting_as(:system) { Person.add(name: "Cris") }.slug

    assert_raises(Brain::Error::Validation) { acting_as(:agent) { Person.add(name: "Duda") } }
    assert_equal "duda", acting_as(:agent) { Person.add(name: "Duda", prov: "observado", source: "SRC-0901") }.slug
    assert_raises(Brain::Error::Validation) { acting_as(:unattended) { Person.add(name: "Eva") } }
    assert_equal "eva", acting_as(:unattended) { Person.add(name: "Eva", prov: "observado", source: "SRC-0901") }.slug
  end

  test "keeps the person and the event together: a refusal after the person is saved leaves neither" do
    assert_no_difference [ -> { Person.count }, -> { PersonAlias.count }, -> { Event.count } ] do
      assert_raises(Brain::Error::Validation) { acting_as(:agent) { Person.add(name: "Duda", aliases: [ "Du" ]) } }
    end
  end
end
