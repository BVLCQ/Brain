require "application_system_test_case"

# The document links in a real browser (P3-11c, K-02): Arquivos › Ligar (l) opens the Core command's form over the
# record's page, with the picker over the originals; a refused save comes back with the refusal beside the field; a
# link row's Desligar takes it off, named for the document; the toast's Desfazer undoes. Every key presses a visible
# control; axe in both themes.
class DocsWritesSystemTest < ApplicationSystemTestCase
  include TaskTestHelper

  setup do
    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
      DocLink.link(target: "OPP-0091", kind: "playbook", ref: "https://example.com/playbooks/fornada-da-manha", title: "Playbook da fornada")
    end
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "ligs a document with l, picking an original from the picker, and Desfazer takes the link off" do
    visit "/portfolio/OPP-0091"
    assert_selector "[data-docs] h3", text: "Arquivos"

    focus_page
    press "l"
    assert_selector "dialog[open] h2", text: "Ligar documento a OPP-0091"
    pick "Documento", "reuniao", /reuniao-da-obra/
    select "planilha", from: "Tipo"
    fill_in "Título", with: "Reunião da obra"
    click_button "Ligar"

    assert_current_path "/portfolio/OPP-0091"
    assert_selector "[data-doc='SRC-0901']", text: "Reunião da obra"
    link = DocLink.find_by(ref: "SRC-0901")
    assert_equal [ "OPP-0091", "planilha", "Reunião da obra", "owner" ], [ link.target_code, link.kind, link.title, link.events.sole.presence ]
    within("#toasts") { assert_text "OPP-0091 · documento ligado." }

    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito"
    assert_nil DocLink.find_by(ref: "SRC-0901"), "the undo of a link unlinks it"
  end

  test "links a pasted Drive address, watched, and Desfazer takes the link and its source off together" do
    address = "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOpQrStUvWxYz0123456789/edit"
    visit "/documentos/ligar/OPP-0091"
    pick "Documento", address, /ligar este endereço/
    assert_selector "[data-field=ref] [data-chip-label]", text: address
    select "sim — reler quando o documento mudar", from: "Vigiar"
    click_button "Ligar"

    assert_selector "[data-doc='#{address}'] .badge", text: "vigiado"
    assert_equal [ "1AbCdEfGhIjKlMnOpQrStUvWxYz0123456789", "OPP-0091" ], Source.sole.then { [ it.key, it.events.sole.particulars["link"] ] }

    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito"
    assert_no_selector "[data-doc='#{address}']"
    assert_empty Source.all
  end

  test "puts the Ligar form back with the refusal beside the field when the save is refused" do
    visit "/portfolio/OPP-0091"
    focus_page
    press "l"
    assert_selector "dialog[open] h2", text: "Ligar documento a OPP-0091"

    fill_in "Título", with: "Sem documento"
    click_button "Ligar"

    assert_selector "dialog[open] h2", text: "Ligar documento a OPP-0091" # the form comes back over the page
    assert_selector "dialog[open] [data-field=ref] [data-field-error], dialog[open] [data-form-error]", text: /diga onde está o documento/
    assert_no_text "doc_link_linked" # never the event's name
    assert_field "Título", with: "Sem documento"
    assert_equal 1, DocLink.count, "a refused save records nothing"
  end

  test "unlinks a document from its row's Desligar, whose dialog names the document it takes off" do
    visit "/portfolio/OPP-0091"
    assert_selector "[data-doc='https://example.com/playbooks/fornada-da-manha']", text: "Playbook da fornada"

    within("[data-doc='https://example.com/playbooks/fornada-da-manha']") { click_link "Desligar" }
    assert_selector "dialog[open] h2", text: "Desligar o documento de OPP-0091: Playbook da fornada"
    click_button "Desligar"

    assert_current_path "/portfolio/OPP-0091"
    assert_selector "#toasts", text: "documento desligado: Playbook da fornada. O documento continua onde está."
    assert_selector "[data-docs] [data-empty]", text: "Nenhum documento ligado."
    assert_empty DocLink.all
  end

  # Keyboard-complete on a page that has a link (E-02): the keyboard sweep opens OPP-0092, which holds none, so its
  # rule over Desligar would hold vacuously there; here the row is on the page.
  test "keys Ligar with l and leaves each row's Desligar mouse-only by the allowlist's reason" do
    visit "/portfolio/OPP-0091"
    assert_selector "[data-docs] a[data-command='doc-link'][aria-keyshortcuts='l']", text: "Ligar documento"
    assert_selector "[data-docs-list] a[data-command='doc-unlink']:not([aria-keyshortcuts])", text: "Desligar"

    unkeyed = page.evaluate_script(%q([ ...document.querySelectorAll("[data-command]:not([aria-keyshortcuts])") ].map((element) => element.dataset.command)))
    assert_includes unkeyed, "doc-unlink", "the Desligar is on the page, with no key"
    allowlist = YAML.load_file(Rails.root.join("test/system/keyboard_allowlist.yml"))
    assert_empty unkeyed.reject { allowlist.key?(it) }, "every unkeyed control on the page has its reason in the allowlist"
    assert_match(/Desligar/, allowlist.fetch("doc-unlink"), "the reason names the control")
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the Arquivos section and the Ligar dialog in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit "/portfolio/OPP-0091"
      assert_selector "[data-docs] h3", text: "Arquivos"
      assert_no_axe_violations

      visit "/documentos/ligar/OPP-0091"
      assert_selector "dialog[open] h2", text: "Ligar documento a OPP-0091"
      assert_no_axe_violations

      visit "/portfolio/OPP-0091"
      within("[data-docs-list]") { click_link "Desligar" }
      assert_selector "dialog[open] h2", text: "Desligar o documento de OPP-0091: Playbook da fornada"
      assert_no_axe_violations
    end
  end

  private
    def focus_page
      find("main h1").click
    end

    def press(*keys)
      page.driver.browser.action.send_keys(*keys).perform
    end

    # Types in a combobox and picks the option the server lists, with the keyboard.
    def pick(label, text, option)
      box = find_field(label, match: :first)
      box.fill_in with: text
      assert_selector "[role=listbox]:not([hidden]) [role=option]", text: option
      find("[role=listbox]:not([hidden]) [role=option]", text: option).click
    end
end

# The Arquivos section and its dialogs at a phone's width (E-21): inside the screen, the Ligar control reachable by
# touch, no keys.
class DocsWritesMobileTest < MobileSystemTestCase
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

  test "keeps the Arquivos section and its dialogs inside the screen at a phone's width" do
    visit "/portfolio/OPP-0091"
    assert_selector "[data-docs] h3", text: "Arquivos"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"

    click_link "Ligar documento"
    assert_selector "dialog[open] h2", text: "Ligar documento a OPP-0091"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "the dialog stays inside the screen"

    long = "https://exemplo.com/#{"a" * 400}"
    { "OPP-0091" => "/portfolio/OPP-0091", "PROC-0091" => "/portfolio/processos/PROC-0091" }.each do |code, path|
      acting_as(:owner) { DocLink.link(target: code, kind: "outro", ref: long) }
      visit path
      assert_selector "[data-docs-list] a", text: "Desligar"
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "a long address stays on its row of #{code}'s page"
    end
    acting_as(:owner) { DocLink.link(target: "OPP-0091", kind: "outro", ref: long, title: "Planilha de custos do forno " * 5) }
    visit "/documentos/ligar/OPP-0091"
    find("[data-field=ref] input[role=combobox]").set(long)
    assert_selector "[role=listbox] [role=option]", text: "ligar este endereço"
    seen = page.evaluate_script("(() => { const s = document.querySelector('[role=listbox] [data-option-label]'); const box = s.closest('[role=option]').getBoundingClientRect(); return { cut: s.scrollWidth > s.clientWidth, display: getComputedStyle(s).display, overflow: getComputedStyle(s).textOverflow, inside: s.getBoundingClientRect().right <= box.right } })()")
    assert_equal({ "cut" => true, "display" => "block", "overflow" => "ellipsis", "inside" => true }, seen, "a long address ends in an ellipsis, which only a block draws")

    find("[role=listbox] [role=option]").click
    find("[data-field=title] input").set("Custos do forno")
    find("dialog[open] button[type=submit]").click
    assert_selector "#toasts .alert", text: "no lugar do que já estava lá"
    outside = page.evaluate_script("[...document.querySelectorAll('#toasts .alert, #toasts .alert *')].filter((e) => { const box = e.getBoundingClientRect(); return box.width && (box.left < 0 || box.right > innerWidth) }).length")
    assert_equal 0, outside, "the toast names what left inside the screen, however long its address"
    assert_operator page.evaluate_script("document.querySelector('#toasts .alert').offsetHeight"), :<, 844 / 3, "and leaves the page to be read"

    visit "/documentos/desligar/OPP-0091?#{{ ref: long }.to_query}"
    assert_selector "dialog[open] h2", text: "Desligar o documento de OPP-0091"
    assert_equal true, page.evaluate_script("(() => { const box = document.querySelector('dialog[open] .modal-box'); return box.scrollWidth <= box.clientWidth })()"),
      "a long address breaks inside the dialog's title"
  end
end
