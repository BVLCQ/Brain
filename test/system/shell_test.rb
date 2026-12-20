require "application_system_test_case"

# The shell in a real browser at the desktop viewport (spec/04 §3, P2-03): the sidebar from lib/nav.rb always open, the
# page header, the activity drawer and the theme switch, in both themes.
class ShellTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "drives the browser at 1440×900" do
    assert_equal [ 1440, 900 ], page.evaluate_script("[window.outerWidth, window.outerHeight]")
    assert_equal 1440, page.evaluate_script("window.innerWidth")
  end

  test "keeps the sidebar open beside the page, with every area of the nav registry" do
    within "aside" do
      assert_selector "nav[aria-label='Áreas'] a", count: Nav.entries.size
      Nav.entries.each { assert_link I18n.t(it.label), href: it.path }
      assert_selector "a[aria-current=page]", text: "Início"
      assert_selector "[data-nav-number]", count: Nav.entries.count(&:number), visible: true
      assert_text Person.owner.name
      assert_link "#{Brain::Constants::VERSION} · Novidades", href: Nav::NEWS_PATH
    end
    assert_no_button "Abrir o menu"

    sidebar, main = page.evaluate_script(
      "[document.querySelector('aside').getBoundingClientRect().right, document.querySelector('main').getBoundingClientRect().left]")
    assert_operator main, :>=, sidebar, "the page starts beside the sidebar, not under it"
  end

  test "badges Revisão with the review count" do
    within "aside" do
      assert_selector "a[href='/revisao'] .badge", text: ReviewQueue.new.total.to_s
    end
  end

  test "opens the activity drawer from the page header and closes it" do
    Current.set(presence: "owner") { tasks(:forno).park }

    click_button "Atividade"

    within "#activity" do
      assert_selector "h2", text: "Atividade"
      assert_selector "tbody tr", text: /Adiou.*TASK-0901/
      click_button "Fechar a atividade"
    end
    assert_no_selector "#activity h2", visible: true
    assert_equal "false", find("button[aria-controls=activity]")["aria-expanded"]
  end

  test "switches between the light and the dark theme" do
    emulate_color_scheme("light")
    visit current_path

    click_button "Tema escuro"
    assert_equal "brain-dark", page.evaluate_script("document.documentElement.dataset.theme")

    visit current_path
    assert_equal "brain-dark", page.evaluate_script("document.documentElement.dataset.theme")

    click_button "Tema claro"
    assert_equal "brain", page.evaluate_script("document.documentElement.dataset.theme")
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      visit current_path

      assert_no_axe_violations
      click_button "Atividade"
      within("#activity") { assert_selector "h2", text: "Atividade" }
      assert_no_axe_violations
    end
  end
end

# The shell at the phone viewport (E-21, the owner's pick A of `mobile`): below 900 px the sidebar leaves the screen; a
# top bar with ☰ and the page title opens the same nav as a drawer from the left, with its own close button.
class ShellMobileTest < MobileSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "drives the browser at 390 px wide" do
    assert_equal 390, page.evaluate_script("window.innerWidth")
  end

  test "hides the sidebar behind the menu button of the top bar" do
    assert_no_selector "aside nav", visible: true
    within("[data-shell-top-bar]") { assert_text "Início" }

    click_button "Abrir o menu"

    within "aside" do
      assert_selector "nav[aria-label='Áreas'] a", count: Nav.entries.size, visible: true
      Nav.entries.each { assert_link I18n.t(it.label), href: it.path }
      assert_no_selector "[data-nav-number]", visible: true
    end
    assert_equal "true", find_button("Abrir o menu", visible: :all)["aria-expanded"]
  end

  test "closes the drawer with its close button" do
    click_button "Abrir o menu"
    within("aside") { click_button "Fechar o menu" }

    assert_no_selector "aside nav", visible: true
    assert_equal "false", find_button("Abrir o menu")["aria-expanded"]
  end

  test "closes the drawer when Ir para opens, so the jump menu is the one surface" do
    click_button "Abrir o menu"
    within("aside") { click_button "Ir para…" }

    assert_selector "dialog#jump[open]"
    assert_no_selector "aside nav", visible: true
    assert_equal "false", find_button("Abrir o menu")["aria-expanded"]
  end

  test "closes the drawer with a tap outside it" do
    click_button "Abrir o menu"
    assert_selector "aside nav", visible: true

    page.driver.browser.action.move_to_location(370, 400).click.perform

    assert_no_selector "aside nav", visible: true
  end

  test "passes axe-core WCAG 2.2 AA with the drawer closed and open" do
    assert_no_axe_violations
    click_button "Abrir o menu"
    within("aside") { assert_selector "nav", visible: true }
    assert_no_axe_violations
  end
end

# The shell's tests again with the test-only extension on (P2-12): its page joins the sidebar under Mais with its
# number key, and the Core's areas keep theirs.
class ShellWithExtensionTest < ShellTest
  include TestExtension

  setup do
    turn_on_test_extension
    visit "/"
    assert_selector "h1", text: "Início"
  end

  test "lists the extension's page under Mais with the key 8" do
    within "aside nav" do
      assert_selector "a[href='/fornadas'] [data-nav-number]", text: "8"
      Nav::CORE.select(&:number).each { assert_selector "a[href='#{it.path}'] [data-nav-number]", text: it.number }
    end
  end
end

class ShellMobileWithExtensionTest < ShellMobileTest
  include TestExtension

  setup do
    turn_on_test_extension
    visit "/"
    assert_selector "h1", text: "Início"
  end

  test "lists the extension's page in the drawer with its key 8, which the phone does not show" do
    click_button "Abrir o menu"

    within "aside nav" do
      assert_link "Fornadas", href: "/fornadas"
      assert_selector "a[href='/fornadas'] [data-nav-number]", text: "8", visible: :hidden
    end
  end
end
