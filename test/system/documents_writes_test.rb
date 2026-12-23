require "application_system_test_case"

# The drop zone in a real browser (P3-12, P3-12c, E-16; the owner's pick B of `documentos`): the synthetic drop, which is a
# file, a nested folder, a symlink and a duplicate of bytes Brain already has, copied and moved; the move confirmed on the
# very files, and Desfazer taking either back; the caixa page with axe in both themes and at a phone's width.
class DocumentsWritesSystemTest < ApplicationSystemTestCase
  include DropFixtures

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    acting_as(:owner) do
      @already = Original.capture(io: StringIO.new("os bytes que o Brain já tem"), filename: "ja-esta.md")
    end
    @tree = drop_folder
    Dir.mkdir(@tree.join("anotações"))
    File.write(@tree.join("contrato.txt"), "Contrato da reforma da padaria")
    File.write(@tree.join("anotações", "nota.txt"), "A reformar a coifa primeiro")
    File.write(@tree.join("duplicata.txt"), "os bytes que o Brain já tem")
    File.symlink(@tree.join("contrato.txt"), @tree.join("atalho"))
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "drops a file and a folder as copies, names the duplicate and the link, and leaves every file where it was" do
    visit documents_path
    assert_selector "[data-drop]"

    within "[data-drop]" do
      fill_in "drop-paths", with: [ @tree.join("contrato.txt").to_s, @tree.to_s ].join("\n")
      click_button "Enviar"
    end

    assert_selector "#toasts", text: "2 originais na caixa de entrada."
    assert_selector "[data-drop-report]"
    assert_selector "[data-duplicates]", text: "tem o mesmo conteúdo de"
    assert_selector "[data-duplicates]", text: @already.code
    assert_selector "[data-skipped]", text: @tree.join("atalho").to_s
    assert_selector "[data-inbox] [data-document]", count: 5
    assert File.exist?(@tree.join("contrato.txt").to_s), "a copy leaves the original where it was"
    assert File.exist?(@tree.join("anotações/nota.txt").to_s)
    assert File.symlink?(@tree.join("atalho").to_s), "the link stays, named in the answer"

    click_link "Ligar ao existente"
    assert_no_selector "[data-drop-report]"
    assert_selector "[data-inbox] [data-document]", count: 5
  end

  test "sends what the field says then, by its key too, a space at a name's end included, and Desfazer takes the copies back" do
    visit documents_path
    within "[data-drop]" do
      fill_in "drop-paths", with: @tree.join("ausente.txt").to_s
      click_button "Enviar"
    end
    assert_selector "[data-missing]", text: @tree.join("ausente.txt").to_s
    assert_field "drop-paths", with: @tree.join("ausente.txt").to_s

    File.write("#{@tree}/com espaço.txt ", "o nome termina num espaço")
    within "[data-drop]" do
      fill_in "drop-paths", with: "\n#{@tree}/com espaço.txt \n   \n"
      find_field("drop-paths").send_keys([ :control, :enter ])
    end
    assert_selector "#toasts", text: "1 original na caixa de entrada."
    assert_no_selector "[data-drop-report]"
    assert_selector "[data-inbox] [data-document]", count: 4

    click_button "Desfazer"
    assert_selector "#toasts", text: /Desfeito/, wait: 10
    assert File.exist?("#{@tree}/com espaço.txt ")
  end

  test "moves behind the confirm gate on the exact paths, and Desfazer takes the file back" do
    visit documents_path

    within "[data-drop]" do
      fill_in "drop-paths", with: @tree.join("contrato.txt").to_s
      choose "Mover para o Brain"
      click_button "Enviar"
    end

    assert_selector "dialog#gate-dialog[open][data-gate=confirm]"
    within "dialog#gate-dialog" do
      assert_text "leva “#{@tree.join("contrato.txt")}” do lugar dele"
      assert_no_text "nota.txt" # the dialog names exactly what it takes
      assert_button "Aceitar"
      click_button "Aceitar"
    end

    assert_selector "#toasts", text: "1 original movido para o Brain."
    assert_not File.exist?(@tree.join("contrato.txt").to_s), "the confirmed source is taken away"
    assert_selector "[data-inbox] [data-document]", count: 4

    click_button "Desfazer"
    assert_selector "#toasts", text: /Desfeito/, wait: 10
    assert File.exist?(@tree.join("contrato.txt").to_s), "Desfazer moves the file back"
  end

  test "posts where the choice says, copying by default, and each choice has its key" do
    visit documents_path
    assert_checked_field "Copiar (o original fica onde está)"
    find("main h1").click
    page.driver.browser.action.send_keys("m").perform
    assert_checked_field "Mover para o Brain"
    page.driver.browser.action.send_keys("o").perform
    assert_checked_field "Copiar (o original fica onde está)"
    page.driver.browser.action.send_keys("m").perform

    within "[data-drop]" do
      fill_in "drop-paths", with: @tree.join("contrato.txt").to_s
      click_button "Enviar"
    end
    assert_selector "dialog#gate-dialog[open][data-gate=confirm]"
    within "dialog#gate-dialog" do
      click_link "Cancelar"
    end
    assert_no_selector "dialog#gate-dialog[open]"
    assert File.exist?(@tree.join("contrato.txt").to_s), "Cancelar writes nothing"
    assert_kept_in_the_zone

    within("[data-drop]") { click_button "Enviar" }
    assert_selector "dialog#gate-dialog[open]"
    send_keys :escape
    assert_no_selector "dialog#gate-dialog[open]"
    assert_kept_in_the_zone

    # What he sends next is what the field says then, never the paths of the move he cancelled; a space in a name stays.
    File.write("#{@tree}/com espaço.txt ", "o nome termina num espaço")
    within "[data-drop]" do
      choose "Mover para o Brain"
      fill_in "drop-paths", with: "\n#{@tree}/com espaço.txt \n   \n"
      click_button "Enviar"
    end
    within "dialog#gate-dialog[open]" do
      assert_text "leva “#{@tree}/com espaço.txt ” do lugar dele", normalize_ws: true
      assert_no_text "contrato.txt"
      click_button "Aceitar"
    end
    assert_selector "#toasts", text: "1 original movido para o Brain."
    assert_not File.exist?("#{@tree}/com espaço.txt ")
  end

  test "tells the owner in the dialog that the files leave their place, names all fifty, and passes axe-core" do
    50.times { File.write(@tree.join("anotações", "#{it}-#{"arquivo de nome comprido " * 4}.txt"), "texto #{it}") }
    @tree.join("anotações/nota.txt").delete
    visit documents_path

    within "[data-drop]" do
      choose "Mover para o Brain"
      fill_in "drop-paths", with: @tree.join("anotações").to_s
      click_button "Enviar"
    end

    within "dialog#gate-dialog[open]" do
      assert_selector "[data-gate-when]", text: "Os arquivos abaixo saem do lugar deles neste computador"
      assert_no_text "O efeito fica dentro do Brain"
      assert_equal 50, find("[data-gate-preview]").text.scan("do lugar dele").size
      assert_button "Aceitar"
    end
    assert_no_axe_violations
  end

  # A drop in another tab refreshes this page, and the report was read once: it stays until he acts here.
  test "keeps the report on the page through a live refresh, until he closes it" do
    visit documents_path
    within "[data-drop]" do
      fill_in "drop-paths", with: @tree.join("atalho").to_s
      click_button "Enviar"
    end
    assert_selector "[data-drop-report]", text: @tree.join("atalho").to_s

    2.times do |turn|
      name = "de-outra-aba-#{turn}.md"
      acting_as(:owner) { Original.capture(io: StringIO.new("outra aba #{turn}"), filename: name) }
      page.execute_script("Turbo.session.refresh(document.baseURI)")
      assert_selector "[data-inbox] [data-document]", text: name
      assert_selector "[data-drop-report]", text: @tree.join("atalho").to_s
    end

    click_link "Fechar o aviso"
    assert_no_selector "[data-drop-report]"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the caixa with the drop zone in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit documents_path
      assert_selector "[data-drop]"
      assert_no_axe_violations

      within "[data-drop]" do
        fill_in "drop-paths", with: [ @tree.join("contrato.txt").to_s, @tree.to_s ].join("\n")
        click_button "Enviar"
      end
      assert_selector "[data-drop-report]"
      assert_no_axe_violations
    end
  end

  private
    def assert_kept_in_the_zone
      within "[data-drop]" do
        assert_field "drop-paths", with: @tree.join("contrato.txt").to_s
        assert_checked_field "Mover para o Brain"
      end
    end
end

# The drop zone at a phone's width (E-21): the zone, the report and the inbox stay on the screen.
class DocumentsWritesMobileSystemTest < MobileSystemTestCase
  include DropFixtures

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    @tree = drop_folder
    File.write(@tree.join("contrato.txt"), "Contrato da reforma da padaria")
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "keeps the drop zone and its answer on the screen" do
    visit documents_path
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390

    within "[data-drop]" do
      fill_in "drop-paths", with: @tree.join("contrato.txt").to_s
      click_button "Enviar"
    end
    assert_selector "[data-inbox] [data-document]", count: 3
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    assert_no_axe_violations

    # The move's dialog, its fifty lines and its button too; from a stick, with what Desfazer cannot take back.
    50.times { File.write(@tree.join("#{it}-#{"comprido" * 12}.txt"), "texto #{it}") }
    @tree.join("contrato.txt").delete
    on_a_stick do
      within "[data-drop]" do
        choose "Mover para o Brain"
        fill_in "drop-paths", with: @tree.to_s
        click_button "Enviar"
      end
      within "dialog#gate-dialog[open]" do
        assert_selector "[data-gate-warning]", text: "O Desfazer não devolve 50 destes arquivos. Eles estão no disco “PENDRIVE”"
        assert_equal 50, find("[data-gate-preview]").text.scan("do lugar dele, sem volta").size
      end
      assert_operator page.evaluate_script("document.querySelector('#gate-dialog .modal-box').getBoundingClientRect().right"), :<=, 390
      assert_no_axe_violations

      within("dialog#gate-dialog[open]") { click_button "Aceitar" }
      assert_selector "#toasts", text: "50 originais movidos para o Brain.", wait: 60
    end
    assert_empty @tree.children
  end

  test "breaks a disk's long name in the dialog, so none of the warning is cut" do
    visit documents_path

    on_a_stick("PENDRIVE" * 20) do
      within "[data-drop]" do
        choose "Mover para o Brain"
        fill_in "drop-paths", with: @tree.join("contrato.txt").to_s
        click_button "Enviar"
      end
      assert_selector "[data-gate-warning]", text: "PENDRIVE" * 20
      cut = page.evaluate_script("(() => { const box = document.querySelector('[data-gate-warning]'); return box.firstElementChild.getBoundingClientRect().right > box.getBoundingClientRect().right || box.scrollWidth > box.clientWidth })()")
      assert_not cut, "the warning runs past its box"
    end
  end
end
