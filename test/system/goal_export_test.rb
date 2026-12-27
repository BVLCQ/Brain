require "application_system_test_case"

# Exportar on a goal's page in a real browser (P6-04, the owner's pick b of `goal`): by the keys, on a desktop and on a phone.
module GoalExportSteps
  extend ActiveSupport::Concern
  include DiskFixtures, GoalFolderFixtures

  PAGE = "/planejamento/GOAL-91?aba=exportar"
  # An export flushes its files to the disk before it answers, and a busy machine takes seconds.
  ANSWER = 15
  FIELD = "Outra pasta, só para este objetivo"

  included do
    setup do
      open_the_drive
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
      visit PAGE
      assert_selector "[data-goal-export]"
    end
  end
end

class GoalExportSystemTest < ApplicationSystemTestCase
  include GoalExportSteps

  test "chooses a folder, exports, undoes, and goes back to the general one, by the keys" do
    fill_in FIELD, with: his.to_s
    page.execute_script("document.activeElement.blur()")
    find("body").send_keys("t")
    assert_selector "[data-export-folder]", text: "contadora", wait: ANSWER

    find("body").send_keys("r")
    assert_selector "[data-export-last]", text: "brain-goal.md e brain-goal.html", wait: ANSWER
    assert_equal %w[ brain-goal.html brain-goal.md ], names(his)

    find("body").send_keys("u")
    assert_no_selector "[data-export-last]", wait: ANSWER
    assert_empty names(his)

    find("body").send_keys("b")
    assert_selector "[data-export-folder]", text: "a pasta geral das exportações", wait: ANSWER
  end

  test "keeps a refused folder in its field, with the reason, through a live refresh" do
    fill_in FIELD, with: "#{chosen_folder}/nada"
    click_on "Trocar"
    assert_text "não está neste computador agora", wait: ANSWER
    acting_as(:owner) { goal.revise(title: "Título novo") }
    page.execute_script("Turbo.session.refresh(location.href)")
    assert_selector "h1", text: "Título novo", wait: ANSWER
    assert_field FIELD, with: "#{chosen_folder}/nada"
    assert_text "não está neste computador agora"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core in the #{scheme} theme with every part in sight" do
      emulate_color_scheme(scheme)
      choose(his("Google Drive"))
      write(drive: FakeDocs::LINK)
      visit GoalExportSteps::PAGE
      assert_field "Link da pasta no Drive"
      assert_selector "[data-export-synced]"
      fill_in FIELD, with: "notas"
      click_on "Trocar"
      assert_text "Escreva o endereço inteiro da pasta", wait: ANSWER
      assert_no_axe_violations
    end
  end
end

class GoalExportMobileTest < MobileSystemTestCase
  include GoalExportSteps

  test "fits a phone with every part in sight, with wide letters and a very long name, and exports by touch" do
    choose(his("Contadora#{"semespaço" * 18}"))
    write(drive: FakeDocs::LINK)
    visit GoalExportSteps::PAGE
    assert_field "Link da pasta no Drive"
    assert_page_settled
    %w[ normal 0.12em ].each do |spacing|
      past = page.evaluate_script(<<~JS, spacing)
        ((spacing) => {
          const letters = new CSSStyleSheet()
          letters.replaceSync(`* { letter-spacing: ${spacing} !important; transition: none !important }`)
          document.adoptedStyleSheets.push(letters)
          const past = [ ...document.querySelectorAll("[data-goal-export] *") ]
            .filter((part) => part.checkVisibility() && part.getBoundingClientRect().right > innerWidth).map((part) => part.outerHTML.slice(0, 100))
          document.adoptedStyleSheets.pop()
          return past
        })(arguments[0])
      JS
      assert_empty past, spacing
    end
    assert_no_axe_violations

    click_on "Exportar agora"
    assert_text "espera o seu sim em Revisão", wait: ANSWER
    assert_equal 2, Export.count
  end
end
