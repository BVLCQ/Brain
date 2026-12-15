require "test_helper"

# Areas (K-02, Brain 2's `area` commands and cli_portfolio._area): a slug, a name and the aliases people use. Processes
# and opportunities name an area by any of them; the Core keeps areas because both extensions use them (N-01).
class AreaTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "adds an area by its slug, named after it unless a name is given, and records it" do
    area = acting_as(:owner) { Area.add(slug: "confeitaria", aliases: [ " doces ", "", "doces" ], note: "a vitrine de doces") }

    assert_equal [ "confeitaria", "confeitaria", [ "doces" ], "a vitrine de doces" ], [ area.slug, area.name, area.aliases, area.note ]
    event = area.events.sole
    assert_equal [ "area_added", "declarado" ], [ event.action, event.prov ]
    assert_equal({ "slug" => "confeitaria", "name" => "confeitaria", "aliases" => [ "doces" ], "note" => "a vitrine de doces" }, event.particulars["after"])
  end

  test "refuses a slug that is not lowercase with hyphens, or that is taken" do
    [ "Confeitaria", "doce salgado", "-doces", "doces-", "", "confeitária", "a\u2028b" ].each do |slug|
      assert_raises(Brain::Error::Validation, slug.inspect) { acting_as(:owner) { Area.add(slug:) } }
    end
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Area.add(slug: "producao") } }
    assert_empty Event.all
  end

  test "makes an agent state the provenance of an area it adds" do
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { Area.add(slug: "entregas") } }
    assert_equal "observado", acting_as(:agent) { Area.add(slug: "entregas", prov: "observado") }.events.sole.prov
  end

  test "resolves an area by its slug, its name or an alias, in any case and without accents" do
    assert_equal areas(:producao), Area.resolve("producao")
    assert_equal areas(:producao), Area.resolve("PRODUÇÃO")
    assert_equal areas(:atendimento), Area.resolve(" Balcao ")
    assert_equal areas(:financeiro), Area.resolve(areas(:financeiro))
  end

  test "never guesses an area: several matches are ambiguous, none is not found" do
    acting_as(:owner) { Area.add(slug: "fornos", aliases: [ "forno" ]) }

    error = assert_raises(Brain::Error::Ambiguous) { Area.resolve("Forno") }
    assert_equal %w[ fornos producao ], error.details[:candidates]
    error = assert_raises(Brain::Error::NotFound) { Area.resolve("confeitaria") }
    assert_match "confeitaria", error.message
    assert_raises(Brain::Error::NotFound) { Area.resolve(" ") }
  end

  test "revises an area's name, aliases and note, before and after, and records nothing when nothing changed" do
    area = areas(:atendimento)

    acting_as(:owner) { area.revise(name: "Atendimento e encomendas", aliases: [ "balcão", "encomendas" ]) }

    assert_equal [ "Atendimento e encomendas", [ "balcão", "encomendas" ] ], [ area.name, area.aliases ]
    event = area.events.sole
    assert_equal "area_revised", event.action
    assert_equal({ "name" => "Atendimento", "aliases" => [ "balcão" ] }, event.particulars["before"])
    assert_equal({ "name" => "Atendimento e encomendas", "aliases" => [ "balcão", "encomendas" ] }, event.particulars["after"])

    assert_no_difference(-> { Event.count }) { acting_as(:owner) { area.revise(name: "Atendimento e encomendas") } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { area.revise(name: " ") } }
    assert_raises(ArgumentError) { acting_as(:owner) { area.revise(slug: "outro") } }
  end
end
