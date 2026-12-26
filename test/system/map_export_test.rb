require "application_system_test_case"

# The map and its Exportar panel in a real browser (P6-03e): by the mouse and by the keys, on a desktop and on a phone.
module MapExportSteps
  extend ActiveSupport::Concern
  include DiskFixtures, MapExportFixtures

  PAGE = "/portfolio?aba=mapa"

  included do
    setup do
      turn_on_the_portfolio
      open_the_drive
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
      visit PAGE
      assert_selector "[data-export-panel]"
    end
  end
end

class MapExportSystemTest < ApplicationSystemTestCase
  include MapExportSteps

  test "exports with e, shows the last one, and takes it back with u" do
    map, panel = find("[data-map]").rect, find("[data-export-panel]").rect
    assert_operator map.x + map.width, :<=, panel.x, "the panel is beside the map"

    find("body").send_keys("e")
    assert_text "Mapa de oportunidades na pasta de exportação"
    within("[data-export-last]") { assert_text "brain-map.md e brain-map.html" }
    assert map_place("html").exist?

    find("body").send_keys("u")
    assert_no_selector "[data-export-last]"
    assert_not map_place("html").exist?
  end

  test "asks for the link only while Drive is on, through a live refresh, and will not go without it" do
    assert_no_field "Link da pasta no Drive"
    check "Google Drive (pelo agente)"
    fill_in "Link da pasta no Drive", with: FakeDocs::LINK
    page.execute_script("Turbo.session.refresh(location.href)")
    acting_as(:owner) { opportunities_opportunities(:encomendas).rename("Encomendas de Páscoa") }
    page.execute_script("Turbo.session.refresh(location.href)")
    assert_text "Encomendas de Páscoa"
    assert_field "Link da pasta no Drive", with: FakeDocs::LINK

    fill_in "Link da pasta no Drive", with: ""
    click_on "Exportar mapa"
    assert_equal false, page.evaluate_script("document.querySelector('#export_panel').checkValidity()")
    assert_empty Export.all

    fill_in "Link da pasta no Drive", with: FakeDocs::LINK
    click_on "Exportar mapa"
    assert_selector "[data-export-last]", text: "esperando o seu sim"
    assert_equal FakeDocs::FOLDER_ID, Export.sole.drive.folder

    uncheck "Google Drive (pelo agente)"
    assert_no_field "Link da pasta no Drive"
    click_on "Exportar mapa"
    assert_no_selector "[data-export-last]", text: "esperando o seu sim"
    assert_not Export.last.drive.asked?
  end

  test "keeps a link the server refused, with the reason, through a live refresh, and takes the right one next" do
    check "Google Drive (pelo agente)"
    fill_in "Link da pasta no Drive", with: "https://drive.google.com/file/d/1Mapa_demo"
    click_on "Exportar mapa"
    within("[data-export-panel]") { assert_text "Isso não é o link de uma pasta do Google Drive" }
    acting_as(:owner) { opportunities_opportunities(:encomendas).rename("Encomendas de Páscoa") }
    page.execute_script("Turbo.session.refresh(location.href)")
    assert_text "Encomendas de Páscoa"
    assert_field "Link da pasta no Drive", with: "https://drive.google.com/file/d/1Mapa_demo"
    within("[data-export-panel]") { assert_text "Isso não é o link de uma pasta do Google Drive" }
    assert_no_axe_violations

    fill_in "Link da pasta no Drive", with: FakeDocs::LINK
    click_on "Exportar mapa"
    assert_selector "[data-export-last]", text: "esperando o seu sim"
    within("[data-export-panel]") { assert_no_text "Isso não é o link" }
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core in the #{scheme} theme with every part in sight" do
      emulate_color_scheme(scheme)
      export_map(drive: FakeDocs::LINK)
      visit MapExportSteps::PAGE
      assert_field "Link da pasta no Drive"
      assert_no_axe_violations
    end
  end
end

class MapExportMobileTest < MobileSystemTestCase
  include MapExportSteps

  test "fits a phone with every part in sight, with wide letters and a very long name, and exports by touch" do
    opportunities_opportunities(:encomendas).update_columns(title: "Encomenda#{"semespaço" * 20}")
    export_map(drive: FakeDocs::LINK)
    visit MapExportSteps::PAGE
    assert_field "Link da pasta no Drive"
    assert_page_settled
    %w[ normal 0.12em ].each do |spacing|
      past = page.evaluate_script(<<~JS, spacing)
        ((spacing) => {
          const letters = new CSSStyleSheet()
          letters.replaceSync(`* { letter-spacing: ${spacing} !important; transition: none !important }`)
          document.adoptedStyleSheets.push(letters)
          const past = [ ...document.querySelectorAll("[data-map] *, [data-export-panel] *") ]
            .filter((part) => part.checkVisibility() && part.getBoundingClientRect().right > innerWidth).map((part) => part.outerHTML.slice(0, 100))
          document.adoptedStyleSheets.pop()
          return past
        })(arguments[0])
      JS
      assert_empty past, spacing
    end
    assert_no_axe_violations

    click_on "Exportar mapa"
    assert_text "espera o seu sim em Revisão"
    assert_equal 2, Export.count
  end
end
