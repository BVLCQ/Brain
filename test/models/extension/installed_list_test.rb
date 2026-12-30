require "test_helper"
require "support/package_fixtures"

# Configurações › Extensões' list (spec/11 §9; pick B of `ext-instaladas`): every extension the release brings and every
# one installed, the officials by category, each with its state, chain, doors' consent, waiting items and errors.
class Extension::InstalledListTest < ActiveSupport::TestCase
  include TestExtension, PackageFixtures

  test "files the officials by category, in the categories' order, and the others after them" do
    list = Extension::InstalledList.new

    assert_equal [ [ "memory", %w[ hindsight ] ], [ "sources", %w[ google granola jira git_repos slack ] ], [ "portfolio", %w[ opportunities opportunity_drive processes ] ], [ "calendar", %w[ focus ] ], [ "reports", %w[ reports ] ], [ "operations", %w[ tailscale encomendas batches ] ],
      [ "install", %w[ brain2_import ] ], [ "other", %w[ caderno intruder ] ] ],
      list.officials_by_category.map { |category, cards| [ category, cards.map(&:name) ] }
    assert_equal %w[ recall_lite ], list.others.map(&:name)
  end

  test "shows an extension's summary, its door's consent, and what waits for it while it is on" do
    card = card("batches")
    assert_equal [ "Fornadas", "Registra cada fornada e mostra o forno do dia.", false, 0 ], [ card.title, card.summary, card.on, card.waiting ]
    assert_equal [ [ "batch_board", false ] ], card.doors.map { [ it.door, it.enabled ] }
    assert_not card.immediate, "a door never consented is asked in the dialog"

    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    card = card("batches")
    assert_equal [ true, 1 ], [ card.on, card.waiting ]
    assert_equal [ [ "batch_board", true ] ], card.doors.map { [ it.door, it.enabled ] }
  end

  test "says which dependency an extension went off with" do
    acting_as(:owner) { Extension.turn_on("batches") }
    acting_as(:owner) { @test_extension.reload.send(:switch_off, dependency: "processes", prov: nil, source: nil) }

    assert_equal "Processos", card("batches").turned_off_with
  end

  test "gives every error the control that fixes it" do
    Extension.create!(name: "kiln", version: "1.0.0")
    @test_extension.update!(last_error: "não religou depois da atualização")
    assert_equal [ [ "não religou depois da atualização", :turn_on ] ], card("batches").errors.map { [ it.message, it.fix ] }
    assert_equal [ [ "Não carregou: esta versão do Brain não traz o código dela.", :update ] ], card("kiln").errors.map { [ it.message, it.fix ] }
    assert_not card("kiln").switchable?

    turn_on_test_extension
    assert_empty card("batches").errors, "turning it on again clears the error"

    with_cold_oven do
      assert_equal [ [ "Forno: O forno esfriou.", :health ] ], card("batches").errors.map { [ it.message, it.fix ] }
    end
  end

  test "shows a package as declarative, off until he turns it on, and marks nothing of it as Brain's" do
    write_package
    with_packages do
      assert_equal [ "declarative", false, false, [] ], card("pedidos_demo").then { [ it.kind, it.official?, it.on, it.errors ] }
      assert_includes Extension::InstalledList.new.others.map(&:name), "pedidos_demo"
    end
  end

  test "shows a package that was left out off, with its reason and no switch, whatever his switch says" do
    write_package(files: { "app.js" => "x" })
    Extension.create!(name: "pedidos_demo", kind: "declarative", version: "1.0.0", enabled: true)
    with_packages do
      card = card("pedidos_demo")
      assert_equal [ "declarative", false, false ], [ card.kind, card.on, card.switchable? ]
      assert_equal [ [ "O pacote tem algo que não pode ter: “app.js”. Tire-o. Um pacote só tem o manifesto (extension.yml), records.yml, commands.yml, screens.yml, os textos (pt-BR.yml, na pasta locales), as skills (.md, na pasta prompts de mcp) e os modelos (.liquid, na pasta templates).", :package ] ], card.errors.map { [ it.message, it.fix ] }
    end
  end

  test "says a package's folder is gone, never that Brain needs an update" do
    assert_equal [ [ I18n.t("extensions.errors.package_missing"), :package ] ], card("recall_lite").errors.map { [ it.message, it.fix ] }
  end

  private
    def card(name)
      Extension::InstalledList.new.cards.find { it.name == name }
    end

    def with_cold_oven
      Batches::OvenCheck.singleton_class.alias_method :hot, :call
      Batches::OvenCheck.define_singleton_method(:call) { Brain::Extensions::HealthFinding.new(level: "erro", cause: "O forno esfriou.") }
      yield
    ensure
      Batches::OvenCheck.singleton_class.alias_method :call, :hot
    end
end
