require "application_system_test_case"
require_relative "../support/brain2_folder"
require_relative "../support/brain2_program"
require_relative "../support/empty_brain"

# Importar do Brain 2 in a real browser (P9-01b): from Boas-vindas to the report by the keyboard, and the same pages on a phone.
module ImportSteps
  extend ActiveSupport::Concern
  include Brain2Folder, Brain2Program, EmptyBrain

  included do
    setup do
      empty_the_brain
      @folders = Pathname(Dir.mktmpdir("brain2-folder-"))
      @folder = write_bakery(@folders.join("padaria"))
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end
    teardown { FileUtils.rm_rf(@folders) }
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end

    def open_the_gate
      fill_in "Pasta do Brain 2", with: @folder.to_s
      press :control, :enter
      assert_selector "dialog[open] [data-gate-preview]", text: "9 eventos no histórico.", wait: AxeAssertions::SETTLE_WAIT
    end

    # A report whose goals differ from Brain 2's own, one of them on its side alone (P9-01d).
    def import_with_other_goals
      acting_as(:owner) { Extension.turn_on("brain2_import") }
      write_program(@folder, goals: { "GOAL-1" => [ 100, "em-risco" ], "GOAL-7" => [ nil, "concluido" ] })
      hand_python
      looked = acting_as(:owner) { Brain2::Import.look(@folder.to_s).symbolize_keys }
      acting_as(:owner) { Brain2::Import.start(**looked) }.then { Run.find(it.id).execute_now }
      visit "/configuracoes/instancia/importar/relatorio"
      assert_selector "[data-import-verdict=differs]", text: "2 objetivos têm números diferentes"
      assert_selector "[data-import-part=goals][open]", text: "100% · em risco"
    end

    # Each part has a summary to press; what is looked at here is what they hold, whatever toast is over the last of them.
    def unfold
      page.execute_script("document.querySelectorAll('[data-import-part]').forEach((part) => { part.open = true })")
      assert_selector "[data-import-part=codes] table"
    end

    def import_it
      run = Run.where(kind: Brain2::Import::KIND).sole
      until_refreshed { run.execute_now }
      assert_selector "[data-import-verdict=left]", text: "Os registros batem; 3 coisas"
    end
end

class ImportSystemTest < ApplicationSystemTestCase
  include ImportSteps

  test "goes from Boas-vindas to the report by the keyboard" do
    visit "/configuracao/inicio"
    assert_selector "h1", text: "Bem-vindo ao Brain"
    find("main h1").click
    press "b"
    assert_selector "[data-beginning=brain2] a[aria-current=true]", text: "Escolhido"
    assert_page_settled
    press :control, :enter
    assert_selector "[data-import-begin]"
    find("main h1").click
    press "i"
    assert_selector "h1", text: "Importar do Brain 2"
    assert_no_axe_violations

    open_the_gate
    assert_text "Fica de fora 1 atalho"
    assert_no_axe_violations
    press :escape
    assert_no_selector "dialog[open]"
    assert_equal [ 0, @folder.to_s ], [ Run.where(kind: Brain2::Import::KIND).count, find_field("Pasta do Brain 2").value ]

    open_the_gate
    until_read
    until_answered { press "a" }
    assert_selector "h1", text: "Relatório de conferência"
    assert_text "Pode sair desta tela"
    import_it
    assert_no_axe_violations
    unfold
    assert_selector "[data-import-part=files]", text: "copia-da-ata.md"
    assert_no_axe_violations
    find("main h1").click
    press "o"
    assert_selector "[data-import-done]"
    find("main h1").click
    press "i"
    assert_selector "h1", text: "Instância"
    find("main h1").click
    press "i"
    assert_selector "[data-import-done]"
  end
end

class ImportGoalsSystemTest < ApplicationSystemTestCase
  include ImportSteps

  test "shows the goals that differ from Brain 2's own, and deletes the copy by the keyboard" do
    import_with_other_goals
    assert_no_axe_violations
    path = Brain2::Import::Copy.kept.path
    assert_selector "[data-import-copy]", text: path.to_s

    find("main h1").click
    until_answered { press "x" }
    assert_text "Cópia temporária apagada."
    assert_no_selector "[data-import-copy]"
    assert_not_predicate path, :exist?
    assert_no_axe_violations
  end
end

class ImportKeysSystemTest < ApplicationSystemTestCase
  include ImportSteps

  test "brings the keys of Brain 2 by the keyboard, and then says why none comes" do
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    Area.create!(slug: "producao", name: "Produção")
    MemorySetup.delete_all
    add_keys(@folder)

    visit "/configuracoes/instancia/importar"
    assert_no_axe_violations
    fill_in "Pasta do Brain 2", with: @folder.to_s
    press :control, :enter
    assert_selector "dialog[open] [data-gate-preview]", text: "passa a ser o provedor escolhido", wait: AxeAssertions::SETTLE_WAIT
    assert_no_axe_violations
    until_read
    until_answered { press "a" }
    assert_text "Chave do modelo de IA guardada"
    assert_equal "segredo-demo", Credential.sole.value

    fill_in "Pasta do Brain 2", with: @folder.to_s
    press :control, :enter
    assert_selector "[data-import-keys-none]", text: "Nenhuma chave entra"
    assert_no_axe_violations
  end
end

class ImportOnAPhoneTest < MobileSystemTestCase
  include ImportSteps

  test "fits a phone with the keys of Brain 2, asked and told that none comes" do
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    Area.create!(slug: "producao", name: "Produção")
    MemorySetup.delete_all
    add_keys(@folder)

    visit "/configuracoes/instancia/importar"
    assert_fits
    fill_in "Pasta do Brain 2", with: @folder.to_s
    click_button "Ver as chaves"
    assert_selector "dialog[open] [data-gate-preview]", text: "Não tem Desfazer", wait: AxeAssertions::SETTLE_WAIT
    assert_fits
    until_answered { click_button "Guardar as chaves" }
    fill_in "Pasta do Brain 2", with: @folder.to_s
    click_button "Ver as chaves"
    assert_selector "[data-import-keys-none]"
    assert_fits
  end

  test "fits a phone with goals that differ, and deletes the copy there" do
    import_with_other_goals
    assert_fits
    unfold
    assert_fits
    at_phone_widths { assert_fits }
    until_answered { click_button "Apagar a cópia" }
    assert_no_selector "[data-import-copy]"
    assert_fits
  end

  test "fits a phone at every step, in both themes" do
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    @folder.join("vault/RAW/2026/11/meetings/#{"orcamento-da-reforma-do-segundo-ponto-" * 4}.md").write("# Reforma\n")

    visit "/configuracoes/instancia/importar"
    assert_fits
    emulate_color_scheme "dark"
    open_the_gate
    assert_fits
    until_answered { click_button "Importar" }
    assert_selector "h1", text: "Relatório de conferência"
    assert_fits
    import_it
    unfold
    assert_fits
    emulate_color_scheme "light"
    assert_fits
  end

  private
    # Also with wider letters, as other systems' fonts have, and with more room between them (test/system/setup_test.rb).
    def assert_fits
      assert_page_settled
      wide, window = with_wide_letters { page.evaluate_script(<<~JS) }
        (() => {
          const letters = new CSSStyleSheet(), page = document.documentElement
          letters.replaceSync("* { letter-spacing: 0.12em !important; transition: none !important }")
          document.adoptedStyleSheets.push(letters)
          const widths = [ page.scrollWidth, page.clientWidth ]
          document.adoptedStyleSheets.pop()
          return widths
        })()
      JS
      assert_operator wide, :<=, window, current_path
      assert_no_axe_violations
    end
end
