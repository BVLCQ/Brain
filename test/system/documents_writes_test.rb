require "application_system_test_case"

# The drop zone in a real browser (P3-12, E-16; the owner's pick B of `documentos`): the synthetic drop, which is a file, a
# nested folder, a symlink and a duplicate of bytes Brain already has; Desfazer taking it back; the caixa page with axe in
# both themes and at a phone's width.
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

  # The page never offers what it does not do yet: a move is P3-12c's.
  test "offers one thing, to copy, with no choice to make" do
    visit documents_path

    within "[data-drop]" do
      assert_text "cada arquivo fica onde está"
      assert_no_field type: "radio"
      assert_button count: 1
    end
    assert_no_text(/mover/i)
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
  end
end
