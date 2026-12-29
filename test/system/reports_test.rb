require "application_system_test_case"

# Relatórios in a real browser (P7-02, O-03; the owner's pick E of `relatorios`), at each size: make one, open one, export it.
module ReportsCases
  extend ActiveSupport::Concern
  include DiskFixtures

  # An export flushes its files to the disk before it answers, and a busy machine takes seconds.
  ANSWER = 15

  included do
    setup do
      turn_on "reports"
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end

    test "makes a report, opens it in its place, and exports the one that is open" do
      visit "/relatorios"
      assert_selector "h1", text: "Relatórios"
      select "Projeto", from: "Tipo"
      select "PROJ-91 · Reforma da loja", from: "Qual projeto"
      click_button "Gerar"
      assert_selector "[data-record=REL-0001] h4", text: "Entregáveis", wait: ANSWER
      assert_current_path "/relatorios/REL-0001"

      within("[data-package-form]") { select "Retrato do painel", from: "Tipo" }
      within("[data-package-form]") { click_button "Gerar" }
      assert_selector "[data-record=REL-0002] h4", text: "Objetivos", wait: ANSWER
      within(item("REL-0002")) { click_link "Fechar" }
      assert_no_selector "[data-record]"

      within(item("REL-0001")) { click_link "Abrir" }
      within("[data-record=REL-0001] [data-export-panel]") { click_button "Exportar relatório" }
      assert_selector "[data-export-last]", text: ".html", wait: ANSWER
      export = Export.sole
      assert_equal [ "reports_report", "REL-0001" ], [ export.kind, export.subject_code ]
      assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, evaluate_script("innerWidth")
    end

    test "makes the report of a person and of a project from their pages, with one press" do
      visit "/pessoas/caio-demo"
      within("[data-person-actions]") { click_button "Gerar relatório" }
      assert_selector "[data-record=REL-0001] h4", text: "O que me deve", wait: ANSWER
      assert_current_path "/relatorios/REL-0001"
      page.go_back
      assert_selector "[data-person-actions]"
      assert_operator evaluate_script("document.documentElement.scrollWidth - innerWidth"), :<=, 0

      visit "/planejamento/PROJ-91"
      assert_selector "[data-project-actions=PROJ-91]"
      assert_operator evaluate_script("document.documentElement.scrollWidth - innerWidth"), :<=, 0
      assert_operator evaluate_script("(bar => bar.scrollWidth - bar.clientWidth)(document.querySelector('[data-project-actions]'))"), :<=, 0
      within("[data-project-actions]") { click_button "Gerar relatório" }
      assert_selector "[data-record=REL-0002] h4", text: "Entregáveis", wait: ANSWER
    end

    test "asks only for what the kind needs, through a live refresh and an emptied form, and finds a person by typing" do
      visit "/relatorios"
      assert_asked "semana"
      { "Recap do mês" => "mes", "Período" => %w[ de ate ], "Projeto" => "projeto", "Retrato do painel" => nil, "Pessoa" => "pessoa" }.each do |kind, field|
        select kind, from: "Tipo"
        assert_asked field
      end
      person = find("[data-field=pessoa] input[role=combobox]")
      person.click
      page.execute_script("addEventListener('turbo:morph', () => { document.body.dataset.refreshed = true }, { once: true })")
      acting_as(:owner) { Task.open(title: "Outra tarefa", owner: "voce") }
      assert_selector "body[data-refreshed]", wait: ANSWER
      assert_asked "pessoa"
      assert_equal person, page.active_element, "he is still in the field"

      person.send_keys("caio-demo")
      find("[role=option]", match: :first).click
      click_button "Gerar"
      assert_selector "[data-record=REL-0001] h4", text: "O que me deve", wait: ANSWER

      select "Projeto", from: "Tipo"
      assert_asked "projeto"
      page.execute_script("document.querySelector('[data-package-form] form').reset()")
      assert_asked "semana"
      select "Pessoa", from: "Tipo"
      page.refresh
      assert_selector "h1", text: "Relatórios"
      assert_asked({ "semana" => "semana", "pessoa" => "pessoa" }.fetch(find_field("Tipo").value))
    end

    test "makes a period of two days he types, and says beside the field that they are the wrong way round" do
      visit "/relatorios"
      select "Período", from: "Tipo"
      fill_in "Do dia", with: Date.new(2026, 12, 10)
      fill_in "Até o dia", with: Date.new(2026, 12, 1)
      click_button "Gerar"
      within("dialog[open]") do
        assert_selector "[data-field=ate]", text: "não pode vir antes do primeiro", wait: ANSWER
        fill_in "Até o dia", with: Date.new(2026, 12, 11)
        click_button "Gerar"
      end
      assert_selector "[data-record=REL-0001] h4", text: "Conquistas", wait: ANSWER
      assert_selector "#row-REL-0001", text: "Período de 10/12/2026 a 11/12/2026"
    end

    test "shows what an agent wrote of the week as the agent's, inside the page's width" do
      acting_as(:agent) { Narrative.write(kind: "week", prov: "observado", body: "## O radar\n- PROJ-91 espera a planta\n\n#{"semfim" * 60}") }
      visit "/relatorios"
      click_button "Gerar"
      within("[data-record=REL-0001] [data-snapshot-text]") do
        assert_selector "h4", text: "Resumo", wait: ANSWER
        assert_text "Não foi calculado pelo Brain."
        assert_selector "a[data-agent-tag=PROJ-91]"
      end
      assert_operator evaluate_script("document.documentElement.scrollWidth - innerWidth"), :<=, 0
    end

    test "says the area is off while the extension is" do
      turn_off "reports"
      visit "/tarefas"
      assert_no_selector "nav a[href='/relatorios']", visible: :all
      { "/pessoas/caio-demo" => "[data-person-actions]", "/planejamento/PROJ-91" => "[data-project-actions]" }.each do |path, actions|
        visit path
        assert_selector actions
        assert_no_button "Gerar relatório"
      end
      visit "/relatorios"
      assert_button "Ligar"
      assert_no_selector "[data-package-form]"
    end
  end

  private
    def item(code) = "[data-card=#{code}]"

    def assert_asked(*asked)
      asked = asked.flatten.compact
      asked.each { assert_selector "[data-package-form] [data-field=#{it}]" }
      (%w[ semana mes de ate projeto pessoa ] - asked).each { assert_no_selector "[data-package-form] [data-field=#{it}]" }
    end
end

class ReportsSystemTest < ApplicationSystemTestCase
  include ReportsCases

  test "is worked by the keys alone, and each presses a control on the page" do
    %w[ PROJ-91 PROJ-92 ].each { report_on it }
    visit "/relatorios"
    press "j", :enter
    assert_selector "[data-record]", count: 1
    press "i"
    assert_selector "dialog[open] textarea"
    find("dialog[open] textarea").set("Ficou bom")
    within("dialog[open]") { find("button[type=submit]").click }
    assert_no_selector "dialog[open]"
    assert_selector "[data-record]", text: "“Ficou bom”"
  end

  test "makes the report of a person and of a project by the key on their pages" do
    { "/pessoas/caio-demo" => "Pessoa · Caio-demo", "/planejamento/PROJ-91" => "Projeto · Reforma da loja" }.each do |path, title|
      visit path
      assert_button "Gerar relatório"
      assert_page_settled
      press "t"
      assert_selector "h1", text: "Relatórios", wait: ANSWER
      assert_selector "[data-card]", text: title
    end
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core in the #{scheme} theme with a report open" do
      emulate_color_scheme(scheme)
      report_on "PROJ-91"
      visit "/relatorios/REL-0001"
      assert_selector "[data-snapshot]"
      assert_no_axe_violations
    end
  end

  private
    def report_on(code)
      type = Brain::Extensions.registry.package("reports").types.sole
      acting_as(:owner) { Brain::Extensions.run("reports.generate") { ExtensionRecord.generate(type, { "tipo" => "projeto", "projeto" => code }) } }
    end

    def press(*keys) = keys.each { page.driver.browser.action.send_keys(it).perform }
end

class ReportsMobileTest < MobileSystemTestCase
  include ReportsCases

  test "shows that a table goes on beyond the phone" do
    acting_as(:owner) do
      type = Brain::Extensions.registry.package("reports").types.sole
      Brain::Extensions.run("reports.generate") { ExtensionRecord.generate(type, { "tipo" => "projeto", "projeto" => "PROJ-91" }) }
    end
    visit "/relatorios/REL-0001"
    assert_selector "[data-snapshot-section] [role=group][data-more='right']", minimum: 1
  end
end
