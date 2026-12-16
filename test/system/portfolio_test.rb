require "application_system_test_case"

# Portfólio in a real browser on the bakery (spec/04 §4, K-02, U15, O-01; the owner's picks A of `portfolio`, A of
# `oportunidades`, A of `oportunidade`, D of `matriz`, C of `processos`, A of `mapa` and B of `areas`): key 5 opens it,
# the funnel lands on the board with its stage marked, an opportunity opens its page, the matrix reads the chosen point
# against the rubric, a suggested ICE is pink, and Áreas opens its one editor; axe in both themes on every tab.
class PortfolioTest < ApplicationSystemTestCase
  include TaskTestHelper

  PAGES = %w[ /portfolio /portfolio?aba=oportunidades /portfolio/processos /portfolio?aba=matriz /portfolio?aba=mapa /portfolio?aba=areas
    /portfolio/OPP-0092 /portfolio/processos/PROC-0091 ].freeze

  setup do
    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
      opportunities_opportunities(:encomendas).change_status("em-espera", reason: "depois do Natal")
    end
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "opens Portfólio with key 5, lands on the board from the funnel and opens an opportunity" do
    find("body").send_keys("5")
    assert_selector "h1", text: "Portfólio"
    assert_current_path "/portfolio"
    within("[data-portfolio-tabs]") { assert_selector "a[aria-current=page]", text: "Visão geral" }

    funnel, cuts = find("section[aria-labelledby=portfolio-funnel-title]").rect, find("[data-by-area]").rect
    assert_operator funnel.x + funnel.width, :<=, cuts.x, "the funnel sits left of the cuts"

    find("[data-funnel] a[data-funnel-stage=priorizada]").click
    assert_current_path "/portfolio?aba=oportunidades&etapa=priorizada"
    assert_selector "#etapa-priorizada[data-marked]"
    within("#fora-do-fluxo") { assert_text "motivo: depois do Natal" }

    within("#etapa-priorizada") { click_link "Lembrete automático do levain" }
    assert_current_path "/portfolio/OPP-0092"
    assert_selector "h2", text: "OPP-0092 · Lembrete automático do levain"
    within("nav[aria-label='Áreas']") { assert_selector "a[aria-current=page]", text: "Portfólio" }
  end

  test "shows a suggested ICE in pink on the board, the matrix and the opportunity's page (U15)" do
    color = ->(selector) { first(selector).native.css_value("color") }

    visit "/portfolio?aba=oportunidades"
    suggested = color.("[data-opportunity=OPP-0092] [data-ice=suggested]")
    assert_not_equal color.("[data-opportunity=OPP-0091] [data-ice=none]"), suggested

    visit "/portfolio?aba=matriz"
    find("a[data-point=OPP-0092]").click
    assert_current_path "/portfolio?aba=matriz&sel=OPP-0092"
    assert_equal suggested, color.("a[data-point=OPP-0092]")
    within("[data-matrix-notes=OPP-0092]") do
      assert_selector "[data-rubric-axis=impact] li[data-chosen=true]", text: "3 · Melhora relevante"
      assert_text "Sugerido pelo agente"
    end

    visit "/portfolio/OPP-0092"
    assert_equal suggested, color.("[data-ice-block=suggested] .text-2xl")
  end

  test "opens a process from the bars and Áreas' editor in Configurações › Perfil › Áreas" do
    visit "/portfolio"
    within("[data-portfolio-tabs]") { click_link "Processos" }
    assert_current_path "/portfolio/processos"
    bars, detail = find("section[aria-labelledby=processes-bars-title]").rect, find("[data-process-detail]").rect
    assert_operator bars.x + bars.width, :<=, detail.x

    find("[data-process-bar=PROC-0092]").click
    assert_selector "[data-process-detail=PROC-0092]"
    click_link "Abrir a ficha de PROC-0092"
    assert_current_path "/portfolio/processos/PROC-0092"

    visit "/portfolio?aba=areas"
    click_link "Editar em Perfil › Áreas"
    assert_current_path "/configuracoes/perfil?aba=areas"
    assert_selector "[data-profile-tab=areas] [data-area=producao]"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on every Portfólio page in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      PAGES.each do |path|
        visit path
        assert_selector "h1", text: "Portfólio"
        assert_no_axe_violations
      end
    end
  end
end

# Portfólio at a phone's width (E-21): the tabs and the board scroll inside themselves, nothing runs off the page.
class PortfolioMobileTest < MobileSystemTestCase
  include TaskTestHelper

  setup do
    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
    end
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "keeps every page on the screen, the columns stacked" do
    PortfolioTest::PAGES.each do |path|
      visit path
      assert_selector "h1", text: "Portfólio"
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "#{path}: nothing runs off the side"
    end

    visit "/portfolio/OPP-0092"
    sheet, promotion = find("[data-sheet]").rect, find("[data-promotion]").rect
    assert_operator sheet.y + sheet.height, :<=, promotion.y
    assert_no_axe_violations

    visit "/portfolio?aba=oportunidades"
    assert_no_axe_violations
  end
end
