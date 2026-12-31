require "test_helper"

# The interface's extension points (spec/11 §3, P2-12) with the test-only `batches` extension on and off: its nav entry
# and number key (O-09), its page and records, its goal tab, Início block, ⌘K action, Revisão kind, settings panel and
# health check appear while it is on and leave with it, and the Core's own pages render the same either way. The route
# sweep: every page the nav registry and Configurações list renders with one h1 and no raw key, in both states.
module Batches
  # A Revisão kind that answers what each test sets, for the Core's guard (P2-12).
  module WrongItems
    mattr_accessor :item

    def self.call
      [ item.call ]
    end
  end
end

class ExtensionPointsTest < ActionDispatch::IntegrationTest
  include TestExtension, QueryCounting

  setup { get dev_session_path }

  test "sweeps every page of the nav registry and of Configurações with the extension off, then on" do
    off = sweep
    assert_not_includes off, "/fornadas"

    turn_on_test_extension
    on = sweep

    assert_equal (off + [ "/fornadas", "/configuracoes/fornadas" ]).sort, on.sort
  end

  test "lists its page under Mais with the first free extension key, and the Core's keys unchanged" do
    turn_on_test_extension
    get root_path

    assert_select "nav[aria-label=?]", "Áreas" do
      assert_select "a[href=?] [data-nav-number]", "/fornadas", text: "8"
      Nav::CORE.select(&:number).each { |entry| assert_select "a[href=?] [data-nav-number]", entry.path, text: entry.number }
      assert_select "[data-nav-number]", count: Nav::CORE.count(&:number) + 1
    end
    more = %w[ /decisoes /conquistas /linha-do-tempo /fornadas ]
    assert_equal more, css_select("nav[aria-label='Áreas'] li a[href]").map { it["href"] }.select { more.include?(it) }
  end

  test "serves its page and a record of it inside the shell, and no record its page does not hold" do
    turn_on_test_extension

    get "/fornadas"
    assert_response :success
    assert_select "h1", count: 1, text: "Fornadas"
    assert_select "nav a[aria-current=page][href=?]", "/fornadas"
    assert_select "[data-extension-page=batches] [data-batches] li", count: 2

    get "/fornadas/BATCH-0002"
    assert_response :success
    assert_select "h1", count: 1, text: "Fornadas"
    assert_select "[data-batch=BATCH-0002]", text: "Broa de milho, no forno 2."

    get "/fornadas/BATCH-0404"
    assert_response :not_found
  end

  test "refuses an agent's token on its page, its records and its panel, with no query, on or off" do
    token = "agente-#{SecureRandom.hex(8)}"
    json = { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }

    [ false, true ].each do |on|
      turn_on_test_extension if on
      reset!

      Brain::BearerAuth.with_tokens(token => { scopes: %w[ read write ] }) do
        [ "/fornadas", "/fornadas/BATCH-0001", "/configuracoes/fornadas" ].each do |path|
          queries = queries_in { get path, headers: json }

          assert_response :forbidden, path
          assert_equal 0, queries, "#{path} queried before refusing"
          assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
        end
      end
    end
  end

  test "leaves out a Revisão kind whose items are of the wrong kind, and Início and Revisão still render" do
    turn_on_test_extension
    points = Brain::Extensions::Points.new(Brain::Extensions.registry, Brain::Extensions.registry.manifest("batches"))
    points.review_item_kind :wrong, label: "batches.review.label", filter: "erradas", items: "Batches::WrongItems"

    [ -> { Brain::Extensions::ReviewItem.new(code: "BATCH-0009", title: "Ontem", occurred_on: Time.current) },
      -> { Brain::Extensions::ReviewItem.new(code: "BATCH-0009", title: "Ontem", occurred_on: "2026-12-15") },
      -> { Brain::Extensions::ReviewItem.new(code: "BATCH-0009", title: :ontem) },
      -> { Brain::Extensions::ReviewItem.new(code: "TASK-0901", title: "Uma tarefa do Core") },
      -> { "BATCH-0009" } ].each do |item|
      Batches::WrongItems.item = item

      assert_error_reported(ArgumentError) { get root_path }
      assert_response :success
      assert_select "[data-needs-total]", text: (ReviewQueue::KINDS.sum { ReviewQueue.new(kind: it).items.size } + 1).to_s

      assert_error_reported(ArgumentError) { get reviews_path }
      assert_response :success
      assert_select "[data-review=BATCH-0003]", count: 1
      assert_select "[data-review-filter=wrong]", text: /não lido/
      assert_select "[data-review-unread=wrong]", count: 1
      assert_select "[data-review=BATCH-0009], [data-review=TASK-0901]", count: 0
    end
  end

  test "leaves out an Início block whose template fails, and reports it" do
    turn_on_test_extension
    points = Brain::Extensions::Points.new(Brain::Extensions.registry, Brain::Extensions.registry.manifest("batches"))
    points.home_block :empty_oven, label: "batches.home.label", template: "batches/home/oven"

    assert_error_reported(NoMethodError) { get root_path }

    assert_response :success
    assert_select "[data-home-block='batches.oven']", count: 1
    assert_select "[data-home-block='batches.empty_oven']", count: 0
  end

  test "has no page, block, tab, action, item, panel or check while it is off" do
    get "/fornadas"
    assert_response :not_found
    get "/configuracoes/fornadas"
    assert_response :not_found

    turn_on_test_extension
    turn_off_test_extension

    get "/fornadas"
    assert_response :not_found
    get "/configuracoes/fornadas"
    assert_response :not_found
    assert_select "[data-settings-panel], [data-oven-settings]", count: 0
    get root_path
    assert_select "a[href='/fornadas']", count: 0
    assert_select "[data-home-block]", count: 0
    get goal_path("GOAL-91")
    assert_select "[data-goal-tabs] a", count: GoalsController::TABS.size
    get jump_path
    assert_no_match "Ver a fornada de hoje", response.body
    get reviews_path
    assert_select "[data-review=BATCH-0003]", count: 0
    get "/revisao?tipo=fornadas"
    assert_response :not_found
    get settings_health_path
    assert_select "[data-check='batches.oven']", count: 0
  end

  test "adds its block to Início after the goals, in the Core's card" do
    turn_on_test_extension
    get root_path

    assert_select "[data-home-block='batches.oven']", count: 1 do
      assert_select "h2", text: "Forno"
      assert_select "[data-oven]", text: "O forno está a 220 °C. Próxima fornada: Broa de milho."
    end
    assert_select "[data-goals] ~ [data-home-block]", count: 1
  end

  test "adds its tab to a goal's page after the Core's own" do
    turn_on_test_extension
    get goal_path("GOAL-91")

    assert_equal [ *GoalsController::TABS.map { I18n.t(it, scope: "planning.goal.tabs") }, "Fornadas" ],
      css_select("[data-goal-tabs] a").map { it.text.squish }

    get goal_path("GOAL-91", aba: "fornadas")
    assert_response :success
    assert_select "[data-record-tab='batches.fornadas'] [data-goal-batches=GOAL-91]", text: "2 fornadas ligadas a este objetivo."
  end

  test "puts its action last in the jump menu" do
    turn_on_test_extension

    get jump_path
    last = css_select("ul[aria-label=Resultados] li a").last
    assert_equal "/fornadas/BATCH-0002", last["href"]
    assert_equal "ação Ver a fornada de hoje", last.text.squish

    assert_equal [ *Nav.section(:main).map(&:path), "/decisoes", "/conquistas", "/linha-do-tempo", "/fornadas", "/configuracoes",
      "/perguntas/nova", "/fornadas/BATCH-0002" ], css_select("ul[aria-label=Resultados] li a").map { it["href"] }

    get jump_path(q: "fornada de hoje")
    assert_select "ul[aria-label=Resultados] a[href='/fornadas/BATCH-0002']", count: 1
    get jump_path(q: "TASK-0901")
    assert_select "ul[aria-label=Resultados] a[href='/fornadas/BATCH-0002']", count: 0
  end

  test "puts its items in Revisão with their own kind and filter, never batch-accepted, and counts them in the badge" do
    total = ReviewQueue.new.total
    turn_on_test_extension

    get reviews_path
    assert_select "nav a[href=?] .badge", "/revisao", text: (total + 1).to_s
    assert_select "[data-review-filter=batch]", text: /Fornada\s+1/
    assert_select "[data-review=BATCH-0003]", text: /fornada.*Conferir a fornada de broa/m

    get reviews_path(tipo: "fornadas")
    assert_response :success
    assert_select "[data-review]", count: 1
    assert_select "[data-review-item=BATCH-0003][data-gate=confirm]" do
      assert_select "[data-why]", text: /A broa saiu mais escura/
    end
    assert_not ReviewQueue.new(kind: "batch").items.sole.batch_acceptable
  end

  test "adds its panel after Configurações' own sections, before Extensões, and its check to Saúde" do
    turn_on_test_extension

    get "/configuracoes/fornadas"
    assert_response :success
    assert_select "h1", count: 1, text: "Fornadas"
    assert_select "ul.menu a[aria-current=page][href='/configuracoes/fornadas']"
    assert_equal [ "/configuracoes/instancia", "/configuracoes/fornadas", "/configuracoes/extensoes" ],
      css_select("nav[aria-label='Seções de Configurações'] ul.menu a[href]").to_a.last(3).map { it["href"] }
    assert_select "[data-settings-panel=batches] [data-oven-settings]", text: /220 °C/

    get settings_health_path
    assert_select "[data-health-in-order] [data-check='batches.oven']" do
      assert_select "span.font-medium", text: "Forno"
      assert_select "span", text: "O forno está quente."
      assert_select ".badge", text: "extensão batches"
    end
  end

  private
    # Every page of the nav registry and every section of Configurações, each rendered with one h1, its entry marked
    # and no raw key, NaN or undefined. Returns the paths swept.
    def sweep
      paths = Nav.entries.map(&:path) + Nav.settings.map(&:path)

      paths.each do |path|
        get path

        assert_response :success, path
        assert_select "h1", { count: 1 }, path
        assert_select ".translation_missing", { count: 0 }, path
        assert_no_match(/translation missing|\bundefined\b|\bNaN\b/, css_select("body").text, path)
      end
    end
end
