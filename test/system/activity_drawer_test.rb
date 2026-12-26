require "application_system_test_case"

# The activity drawer as the owner picked it (E-10, the owner's pick D of `atividade`, P3-15): a wide panel that rises from
# the bottom with the page still in view, one table row per entry (Hora, Quem, O quê, Registro, Desfazer), under the filter
# by who acted with each actor's count. A live entry is counted at once and takes the filter the owner picked.
class ActivityDrawerSystemTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    acting_as(:owner) { tasks(:forno).park }
    acting_as(:agent) { tasks(:centeio).close(evidence: evidences(:reuniao_obra), prov: "observado", source: "SRC-0901") }
    acting_as(:unattended) { tasks(:forno_novo).close(evidence: evidences(:reuniao_obra), prov: "observado", source: "SRC-0901") }
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "rises from the bottom as a table under the filter by who acted, with each actor's count" do
    click_button "Atividade"

    within("#activity") do
      assert_selector "thead th", text: "Hora"
      assert_equal [ "Hora", "Quem", "O quê", "Registro", "Desfazer" ], all("thead th", visible: :all).map { it.text(:all).squish }
      assert_selector "tbody tr", count: 3
      assert_equal [ "Todos 3", "Você 1", "Agente 1", "Auto-sync 1" ], filters
      assert_no_selector "[role=tab]", text: "Extensões"
      assert_selector "[role=tab][aria-selected=true]", text: "Todos"

      within("tbody tr", text: "Fechou TASK-0905") do
        assert_selector "[data-activity-who]", text: "Agente claude-code"
        assert_selector "td:nth-child(4) a.b-code", text: "TASK-0905"
        assert_selector "[data-activity-evidence]", text: "evidência: reunião que aconteceu"
        assert_button "Desfazer"
      end
    end

    panel = page.evaluate_script("(({ top, bottom, width }) => [top, bottom, width, innerHeight])(document.querySelector('#activity .modal-box').getBoundingClientRect())")
    assert_in_delta panel[3], panel[1], 1, "the panel sits on the bottom edge"
    assert_operator panel[0], :>, 200, "the page stays in view above it"
    assert_operator panel[2], :>, 1000, "the panel is wide"
  end

  test "shows only the picked actor's entries, counts a live one at once, and keeps the filter for it" do
    click_button "Atividade"

    within("#activity") do
      click_on "Agente 1"
      assert_selector "[role=tab][aria-selected=true]", text: "Agente"
      assert_selector "tbody tr", count: 1
      assert_selector "tbody tr [data-activity-who]", text: "Agente claude-code"
    end

    acting_as(:owner) { tasks(:cardapio).park }

    within("#activity") do
      assert_selector "[role=tab]", text: /Todos\s+4/
      assert_equal [ "Todos 4", "Você 2", "Agente 1", "Auto-sync 1" ], filters
      assert_selector "tbody tr", count: 1
      assert_selector "tbody tr", text: "Adiou TASK-0908", visible: :hidden

      click_on "Todos 4"
      assert_selector "tbody tr", count: 4
      assert_selector "tbody tr:first-child", text: "Adiou TASK-0908"
    end
  end

  test "walks the filter with ← and → from the tab the drawer opens on, and Esc closes it" do
    click_button "Atividade"
    within("#activity") { assert_selector "tbody tr", count: 3 }
    send_keys :escape
    assert_no_selector "#activity h2", visible: true
    press "`"
    assert_selector "#activity h2", visible: true
    assert_equal "Todos", page.evaluate_script("document.activeElement.textContent").squish.split.first

    send_keys :arrow_right
    within("#activity") do
      assert_selector "[role=tab][aria-selected=true]", text: "Você"
      assert_selector "tbody tr", count: 1
    end
    send_keys :arrow_right, :arrow_right
    within("#activity") { assert_selector "[role=tab][aria-selected=true]", text: "Auto-sync" }
    send_keys :arrow_right
    within("#activity") { assert_selector "[role=tab][aria-selected=true]", text: "Auto-sync" }
    send_keys :arrow_left
    within("#activity") { assert_selector "[role=tab][aria-selected=true]", text: "Agente" }

    send_keys :escape
    assert_no_selector "#activity h2", visible: true
    assert_current_path "/"
  end

  test "keeps open after a Desfazer from its row, with the toast above it" do
    click_button "Atividade"
    within("#activity tbody tr", text: "Adiou TASK-0901") { click_button "Desfazer" }

    assert_selector "#toasts .alert", text: "Desfeito: adiou TASK-0901."
    within("#activity") do
      assert_selector "tbody tr:first-child [data-activity-what]", text: "Desfez: adiou TASK-0901"
      assert_selector "[role=tab]", text: /Você\s+2/
    end
    on_top = page.evaluate_script(<<~JS)
      (() => {
        const { x, y, width, height } = document.querySelector("#toasts .alert").getBoundingClientRect()
        return !!document.elementFromPoint(x + width / 2, y + height / 2)?.closest("#toasts")
      })()
    JS
    assert on_top, "the toast shows above the drawer"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA filtered, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      visit current_path
      click_button "Atividade"
      within("#activity") { click_on "Auto-sync 1" }

      within("#activity") { assert_selector "tbody tr", count: 1 }
      assert_no_axe_violations
    end
  end

  private
    def filters
      all("[role=tab]").map { it.text.squish }
    end

    def press(key)
      page.driver.browser.action.send_keys(key).perform
    end
end

# On a phone the drawer is the same panel across the screen's width, each entry's columns one under the other (#389), and the
# filter is a tap.
class ActivityDrawerMobileSystemTest < MobileSystemTestCase
  setup do
    reduce_motion
    acting_as(:owner) { tasks(:forno).park }
    acting_as(:agent) { tasks(:centeio).close(evidence: evidences(:reuniao_obra), prov: "observado", source: "SRC-0901") }
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "rises from the bottom across the screen, and filters by a tap" do
    click_button "Atividade"

    within("#activity") do
      assert_selector "tbody tr", count: 2
      click_on "Você 1"
      assert_selector "tbody tr", count: 1
      assert_selector "tbody tr", text: "Adiou TASK-0901"
    end
    left, right, bottom = page.evaluate_script("(({ left, right, bottom }) => [left, right, bottom])(document.querySelector('#activity .modal-box').getBoundingClientRect())")
    assert_equal [ 0, 390, 844 ], [ left, right, bottom ].map(&:round)
    assert_no_axe_violations
  end

  test "shows each entry whole, with its code and its Desfazer or why it has none, on the page and in the drawer" do
    acting_as(:owner) { AccessToken.issue(name: "Codex no notebook da padaria da esquina", scopes: %w[ read ]).revoke }
    Current.set(presence: "agent", actor_name: "claude-code-do-notebook-da-cozinha") { tasks(:cardapio).add_note("Conferir a tabela de preços", prov: "observado", source: "SRC-0901") }

    visit activity_path
    assert_selector "main tbody tr", count: 5
    assert_entries_fit "main"
    assert_no_axe_violations
    within("main tbody tr", text: "Adiou TASK-0901") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito: adiou TASK-0901."

    visit root_path
    click_button "Atividade"
    within("#activity") { assert_selector "tbody tr", count: 6 }
    until_refreshed { acting_as(:owner) { tasks(:forno).reload.park } }
    within("#activity") { assert_selector "tbody tr:first-child", text: "Adiou TASK-0901" }
    all("#activity details summary").each(&:click)
    assert_entries_fit "#activity"
  end

  private
    def assert_entries_fit(scope)
      assert_rows_fit scope
      within(scope) do
        assert_selector "tbody tr", text: "Anotou em TASK-0908" do |entry| entry.has_button?("Desfazer") && entry.has_link?("TASK-0908") end
        assert_selector "tbody tr [data-irreversible]", text: "Não se desfaz"
      end
    end
end
