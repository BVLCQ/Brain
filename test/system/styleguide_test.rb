require "application_system_test_case"

# The styleguide in a real browser, once per theme (P2-01, pick C): the page follows the system's colour scheme, so
# each test sets Chrome's prefers-color-scheme before the visit.
class StyleguideTest < ApplicationSystemTestCase
  SCALE_PX = [ 10.5, 11.5, 12.5, 14, 16, 20, 26 ].freeze
  BASE_200 = { "light" => "rgb(244, 245, 247)", "dark" => "rgb(13, 15, 19)" }.freeze

  # Every element with its own visible text (or a form value), and its computed font size in px.
  TEXT_SIZES = <<~JS
    return Array.from(document.querySelectorAll("body *")).filter((element) => {
      const ownText = Array.from(element.childNodes).some((node) => node.nodeType === Node.TEXT_NODE && node.textContent.trim())
      const formValue = element.matches("input:not([type=checkbox]):not([type=radio]), select, textarea, input.tab")
      return (ownText || formValue) && element.getClientRects().length > 0
    }).map((element) => [element.tagName.toLowerCase() + "." + Array.from(element.classList).join("."), (element.innerText || element.value || element.getAttribute("aria-label") || "").trim().slice(0, 30), parseFloat(getComputedStyle(element).fontSize)])
  JS

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA in the #{scheme} theme" do
      visit_styleguide(scheme)

      assert_no_axe_violations
    end

    test "sets every visible text in the closed type scale in the #{scheme} theme" do
      visit_styleguide(scheme)

      off_scale = page.execute_script(TEXT_SIZES).reject { |_, _, size| SCALE_PX.any? { (it - size).abs < 0.01 } }
      assert_empty off_scale, "texts outside the scale (ui-style.md §3)"
    end
  end

  test "follows the system's colour scheme" do
    BASE_200.each do |scheme, colour|
      visit_styleguide(scheme)

      assert_equal colour, page.evaluate_script("getComputedStyle(document.body).backgroundColor")
    end
  end

  test "renders the type scale's samples at their sizes" do
    visit_styleguide("light")

    sizes = all("#tipografia p").map { it.evaluate_script("parseFloat(getComputedStyle(this).fontSize)") }
    assert_equal [ 26, 20, 16, 14, 12.5, 11.5, 10.5, 12.5 ], sizes
    assert_equal 14, page.evaluate_script("parseFloat(getComputedStyle(document.body).fontSize)")
  end

  test "draws the plain button's border on a dark card" do
    visit_styleguide("dark")

    button = find("#botoes button", exact_text: "Neutro")
    border, background, width = button.evaluate_script(
      "[getComputedStyle(this).borderTopColor, getComputedStyle(this).backgroundColor, getComputedStyle(this).borderTopWidth]")
    card = find("#botoes").evaluate_script("getComputedStyle(this.closest('.card')).backgroundColor")

    assert_equal "1px", width
    assert_equal "rgb(37, 43, 56)", border
    assert_not_equal background, border
    assert_not_equal card, border
  end

  test "goes to a section from the index" do
    visit_styleguide("light")

    within("nav[aria-label='Índice dos componentes']") { click_on "Vazio" }

    page.document.synchronize do
      at_section = page.evaluate_script(
        "location.hash === '#vazio' && document.getElementById('vazio').getBoundingClientRect().top < window.innerHeight")
      raise Capybara::ExpectationNotMet, "the index did not go to #vazio" unless at_section
    end
  end

  test "opens and closes the dialog without script" do
    visit_styleguide("light")

    click_on "Abrir diálogo"
    within("dialog[open]") do
      assert_text "Fechar a tarefa?"
      click_on "Cancelar"
    end

    assert_no_selector "dialog[open]"
  end

  test "shows the success and error toasts" do
    visit_styleguide("dark")

    click_on "Mostrar aviso de sucesso"
    assert_selector "[popover]:popover-open .alert-success", text: "TASK-0146 feita"
    click_on "Desfazer"
    assert_no_selector "[popover]:popover-open"

    click_on "Mostrar aviso de erro"
    assert_selector "[popover]:popover-open .alert-error", text: "Não foi possível salvar"
  end

  test "switches the tabs" do
    visit_styleguide("light")

    within("#abas") do
      assert_text "Reunião de segunda"
      find("input.tab[aria-label='Resumo']").click
      assert_text "Trocar o fornecedor de farinha"
      assert_no_text "Reunião de segunda"
    end
  end

  private
    def visit_styleguide(scheme)
      emulate_color_scheme(scheme)
      visit dev_session_path
      visit styleguide_path
      assert_selector "h1", text: "Estilos"
    end
end
