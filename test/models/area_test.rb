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
    # Perfil › Áreas refuses a name another area answers to, but an imported Brain 2 may hold two that share one.
    Area.create!(slug: "fornos", name: "fornos", aliases: [ "forno" ])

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

  test "takes the slug from the name when none is given, accents and every kind of space folded (Perfil › Áreas)" do
    area = acting_as(:owner) { Area.add(name: "\u2028Pós-venda\u0085 e  Encomendas\u2029", aliases: [ " encomenda\u2028grande ", "", "ENCOMENDA grande" ]) }

    assert_equal [ "pos-venda-e-encomendas", "Pós-venda e Encomendas", [ "encomenda grande" ] ], [ area.slug, area.name, area.aliases ]
  end

  test "refuses a name that gives no slug, a blank one, and a name or alias another area answers to" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Area.add(name: "🥖🥐") } }
    assert_equal [ "slug", true ], [ error.details[:field], error.message.include?("id curto") ]
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Area.add(name: "\u2028 \u0085") } }
    assert_equal "name", error.details[:field]

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Area.add(name: "Balcão") } }
    assert_equal [ "name", true ], [ error.details[:field], error.message.include?("atendimento") ]
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Area.add(name: "Confeitaria", aliases: [ "Forno" ]) } }
    assert_equal "aliases", error.details[:field]
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { areas(:financeiro).revise(aliases: [ "contas", "COZINHA" ]) } }
    assert_match "producao", error.message
    assert_equal [ "contas" ], areas(:financeiro).reload.aliases
  end

  test "renames an area to its own name in another case, and keeps its own aliases" do
    acting_as(:owner) { areas(:producao).revise(name: "PRODUÇÃO", aliases: [ "cozinha", "forno", "fornada" ]) }

    assert_equal [ "PRODUÇÃO", %w[ cozinha forno fornada ] ], [ areas(:producao).name, areas(:producao).aliases ]
  end

  test "undoes a revision back to the name and aliases it had" do
    acting_as(:owner) { areas(:atendimento).revise(name: "Balcão e encomendas") }
    acting_as(:owner) { areas(:atendimento).events.sole.undo }

    assert_equal "Atendimento", areas(:atendimento).reload.name
  end
end
