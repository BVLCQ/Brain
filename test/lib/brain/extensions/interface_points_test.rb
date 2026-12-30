require "test_helper"

# The points of the interface (spec/11 §3, P2-12) and the rules each inherits: labels from the extension's locale,
# templates and classes of its own, addresses the Core does not hold, and no Core name taken (a nav key, a Revisão
# kind, a settings section). The registry gives number keys; an extension never declares one (O-09).
class Brain::Extensions::InterfacePointsTest < ActiveSupport::TestCase
  setup do
    @registry = Brain::Extensions::Registry.new
    @points = points_for("batches")
  end

  test "registers every point of the interface under its extension" do
    @points.nav_item :batches, label: "batches.nav.label", path: "/fornadas", section: "main"
    @points.page :batches, path: "/fornadas", title: "batches.nav.label", template: "batches/pages/shelf", with: "Batches::Shelf"
    @points.record_tab :fornadas, on: "GOAL", label: "batches.tab.label", template: "batches/tabs/goal"
    @points.home_block :oven, label: "batches.home.label", template: "batches/home/oven", with: "Batches::Oven"
    @points.jump_action :today, label: "batches.jump.today", path: "/fornadas/BATCH-0002"
    @points.review_item_kind :batch, label: "batches.review.label", filter: "fornadas", items: "Batches::Waiting"
    @points.settings_panel :batches, label: "batches.settings.label", path: "/configuracoes/fornadas", template: "batches/settings/panel"
    @points.health_check :oven, label: "batches.health.label", with: "Batches::OvenCheck"
    @points.wizard_step :batches, label: "batches.wizard.label", template: "batches/wizard/step"
    @points.wizard_step :mudanca, label: "batches.wizard.label", template: "batches/wizard/step", at: :inicio

    assert_equal [ [ "batches", { label: "batches.nav.label", path: "/fornadas", section: :main } ] ], listed(:nav_item)
    assert_equal [ [ "batches", { path: "/fornadas", title: "batches.nav.label", template: "batches/pages/shelf", with: "Batches::Shelf" } ] ],
      listed(:page)
    assert_equal [ [ "fornadas", { on: "GOAL", label: "batches.tab.label", template: "batches/tabs/goal", with: nil } ] ], listed(:record_tab)
    assert_equal [ [ "oven", { label: "batches.home.label", template: "batches/home/oven", with: "Batches::Oven" } ] ], listed(:home_block)
    assert_equal [ [ "today", { label: "batches.jump.today", path: "/fornadas/BATCH-0002" } ] ], listed(:jump_action)
    assert_equal [ [ "batch", { label: "batches.review.label", filter: "fornadas", items: "Batches::Waiting" } ] ], listed(:review_item_kind)
    assert_equal [ [ "batches", { label: "batches.settings.label", path: "/configuracoes/fornadas", template: "batches/settings/panel", with: nil } ] ],
      listed(:settings_panel)
    assert_equal [ [ "oven", { label: "batches.health.label", with: "Batches::OvenCheck" } ] ], listed(:health_check)
    step = { label: "batches.wizard.label", template: "batches/wizard/step" }
    assert_equal [ [ "batches", step.merge(at: :extensoes) ], [ "mudanca", step.merge(at: :inicio) ] ], listed(:wizard_step)
  end

  test "puts a nav item under Mais unless it asks for the numbered areas, and never takes a Core page's key or address" do
    @points.nav_item :batches, label: "batches.nav.label", path: "/fornadas"
    assert_equal :more, @registry.entries(:nav_item).sole.attributes[:section]

    assert_refused(:nav_item_invalid) { @points.nav_item :rolls, label: "batches.nav.label", path: "/paes", section: "settings" }
    assert_refused(:nav_item_invalid) { @points.nav_item :tarefas, label: "batches.nav.label", path: "/paes" }
    [ "/tarefas", "/revisao/fornadas", "/atividade/fornadas", "/configuracoes/fornadas" ].each do |path|
      assert_refused(:path_taken) { @points.nav_item :rolls, label: "batches.nav.label", path: }
    end
    assert_raises(ArgumentError) { @points.nav_item :rolls, label: "batches.nav.label", path: "/paes", number: "8" }
  end

  test "refuses a page at a Core address or another extension's, or with a template or class not its own" do
    @points.page :batches, path: "/fornadas", title: "batches.nav.label", template: "batches/pages/shelf"

    [ "/tarefas", "/pessoas/fornadas", "/ir-para", "/dev/session" ].each do |path|
      assert_refused(:path_taken) { @points.page :core, path:, title: "batches.nav.label", template: "batches/pages/shelf" }
    end
    assert_refused(:path_taken) do
      points_for("rolls").page :rolls, path: "/fornadas", title: "rolls.nav.label", template: "rolls/pages/shelf"
    end
    [ { template: "home/show" }, { template: "rolls/pages/shelf" }, { template: "batches/../home/show" }, { with: "Task" },
      { with: "Rolls::Shelf" }, { title: "Fornadas" }, { path: "fornadas" }, { path: "/" } ].each do |wrong|
      attributes = { path: "/paes", title: "batches.nav.label", template: "batches/pages/paes" }.merge(wrong)
      assert_raises(Brain::Extensions::Refused, wrong.inspect) { @points.page :paes, **attributes }
    end
  end

  test "puts record tabs only on the Core's record pages that have tabs" do
    %w[ TASK DEC OPP goal ].each do |on|
      assert_refused(:point_invalid) { @points.record_tab :fornadas, on:, label: "batches.tab.label", template: "batches/tabs/goal" }
    end
    assert_refused(:point_invalid) { @points.record_tab :fornadas, on: "GOAL", label: "batches.tab.label", template: "tabs/goal" }
  end

  test "refuses a Revisão kind that takes a Core kind, a Core filter or another extension's filter" do
    @points.review_item_kind :batch, label: "batches.review.label", filter: "fornadas", items: "Batches::Waiting"

    [ { key: :ask }, { filter: "perguntas" }, { filter: "Fornadas" }, { items: "ReviewQueue" } ].each do |wrong|
      attributes = { key: :loaf, label: "batches.review.label", filter: "paes", items: "Batches::Waiting" }.merge(wrong)
      assert_refused(:point_invalid) { @points.review_item_kind attributes.delete(:key), **attributes }
    end
    assert_refused(:point_invalid) do
      points_for("rolls").review_item_kind :roll, label: "rolls.review.label", filter: "fornadas", items: "Rolls::Waiting"
    end
  end

  test "puts a settings panel right under Configurações, never at a Core section's address or one still to come" do
    [ "/fornadas", "/configuracoes", "/configuracoes/fornadas/forno", "/configuracoes/saude", "/configuracoesx/fornadas",
      "/configuracoes/atalhos", "/configuracoes/extensoes", Nav::NEWS_PATH ].each do |path|
      assert_refused(:point_invalid) do
        @points.settings_panel :batches, label: "batches.settings.label", path:, template: "batches/settings/panel"
      end
    end
  end

  test "takes a health check, a block, an action and a wizard step only in the extension's own terms" do
    assert_refused(:point_invalid) { @points.health_check :oven, label: "batches.health.label", with: "Health::Checks" }
    assert_refused(:point_invalid) { @points.home_block :oven, label: "Forno", template: "batches/home/oven" }
    assert_refused(:point_invalid) { @points.home_block :oven, label: "batches.home.label", template: "batches/home/oven", with: "Cockpit" }
    assert_refused(:point_invalid) { @points.jump_action :today, label: "batches.jump.today", path: "https://example.com" }
    assert_refused(:point_invalid) { @points.wizard_step :batches, label: "batches.wizard.label", template: "wizard/step" }
    assert_refused(:point_invalid) { @points.wizard_step :batches, label: "batches.wizard.label", template: "batches/wizard/step", at: :pronto }
    # The Core's own steps, the ones still to be built included: an extension never takes the address of one.
    Brain::Extensions::Points::CORE_SETUP_STEPS.each do |core|
      assert_refused(:point_invalid) { @points.wizard_step core, label: "batches.wizard.label", template: "batches/wizard/step" }
    end
  end

  test "refuses a label whose key would print its value unescaped" do
    %w[ batches.nav.label_html batches.nav.html ].each do |label|
      assert_refused(:nav_item_invalid) { @points.nav_item :batches, label:, path: "/fornadas" }
      assert_refused(:point_invalid) { @points.home_block :oven, label:, template: "batches/home/oven" }
    end
    @points.home_block :oven, label: "batches.home.html_note", template: "batches/home/oven"
  end

  test "takes each key once per point" do
    @points.home_block :oven, label: "batches.home.label", template: "batches/home/oven"

    assert_refused(:point_taken) { points_for("rolls").home_block :oven, label: "rolls.home.label", template: "rolls/home/oven" }
  end

  private
    def points_for(name)
      manifest = Brain::Extensions::Manifest.parse("name" => name, "version" => "1.0.0", "requires_brain" => ">=3.0 <4")
      Brain::Extensions::Points.new(@registry, @registry.add(manifest))
    end

    def listed(point)
      @registry.entries(point).map { [ it.key, it.attributes ] }
    end

    def assert_refused(reason, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_equal reason, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end
end
