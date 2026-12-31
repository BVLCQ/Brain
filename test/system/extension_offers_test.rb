require "application_system_test_case"
require "support/store_fixtures"

# Installing from a folder of his in a real browser (P7-06b; the owner's pick A of `ext-instalar`), by mouse and by keyboard, in both themes and
# on a phone. The folder is the tests' own, and nothing leaves.
module OffersInBrowser
  extend ActiveSupport::Concern
  include StoreFixtures, PackageFixtures::InBrowser, DiskFixtures

  FIELD = "Endereço da pasta neste computador, ou endereço https do repositório"

  included do
    setup do
      @loaded_before = loaded_now
      read_packages
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end

    teardown do
      put_back(@loaded_before)
      FileUtils.rm_rf([ arriving, offered ])
    end

    test "reads well with a refusal and with the dialog open, in both themes" do
      folder = his { write_connected("pedidos_demo", reads: %w[ tasks transcripts ]) }
      %w[ light dark ].each do |scheme|
        emulate_color_scheme(scheme)
        visit settings_extensions_path
        fill_in FIELD, with: "pedidos_demo"
        click_on "Ler e mostrar"
        assert_selector "[data-offer-refusal]", text: "desde o começo do disco"
        assert_no_axe_violations
        fill_in FIELD, with: folder.to_s
        click_on "Ler e mostrar"
        assert_selector "dialog#extension-offer[open]"
        assert_no_axe_violations
        assert_operator evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, "nothing runs off the side"
      end
    end

    test "asks for a box of his before one takes what another of its name left, and reads well with it" do
      folder = his { write_records }
      records_left
      %w[ light dark ].each do |scheme|
        emulate_color_scheme(scheme)
        visit settings_extensions_path
        fill_in FIELD, with: folder.to_s
        click_on "Ler e mostrar"
        assert_selector "dialog#extension-offer[open] [data-records-kept=another]", text: "Há 2 registros guardados por uma extensão com este mesmo nome, que veio do catálogo."
        assert_no_axe_violations
        assert_operator evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, "nothing runs off the side"
      end
      within("dialog#extension-offer") do
        assert_no_checked_field "take_records"
        click_on "Instalar e ligar"
        assert_equal "take-records", evaluate_script("document.activeElement.id")
      end
      assert_selector "dialog#extension-offer[open]"
      assert_not Extension.exists?(name: "pedidos_demo")
      check "take_records"
      click_on "Instalar e ligar"
      assert_selector "#toasts", text: "“Demo pedidos_demo” instalada e ligada."
      assert_selector "article[data-extension=pedidos_demo] [data-extension-origin=local]"
    end

    test "updates one from its card: what it asks more and what becomes of his records first, then what is left to accept" do
      folder = his { write_records }
      in_person { Extension::Offer.take(folder.to_s).then { it.installation(shown: it.shown).call } }
      turn_on_package
      acting_as(:owner) { add_order({ "recado" => "sem sal" }) }
      his { write_records(records: records_with(fields: { "recado" => nil }), manifest: { "version" => "1.1.0", "reads" => %w[ transcripts ] }) }
      %w[ light dark ].each do |scheme|
        emulate_color_scheme(scheme)
        visit settings_extensions_path
        within("article[data-extension=pedidos_demo]") { click_on "Ler de novo a pasta de “Demo pedidos_demo”, para atualizar" }
        assert_selector "dialog#extension-offer[open] [data-update-more]", text: "as transcrições das reuniões"
        assert_selector "[data-update-records]", text: "“Pedido”, de que você tem 1 registro. Deixa de mostrar “Recado”"
        assert_checked_field "Exportar os registros antes, em página HTML e em Markdown"
        assert_no_axe_violations
        assert_operator evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, "nothing runs off the side"
      end
      within("dialog#extension-offer") { click_on "Atualizar" }
      assert_selector "dialog#extension-activation[open] [data-extension-reads-shown]", text: "as transcrições das reuniões"
      assert_equal "sem sal", ExtensionRecord.sole.document["recado"]
      assert_match "sem sal", Export.sole.kept_text("md").force_encoding(Encoding::UTF_8)
      within("dialog#extension-activation") { find("[data-command=extension-confirm]").click }
      assert_selector "article[data-extension=pedidos_demo] [data-extension-state=on]"
      assert_empty Extension.find_by!(name: "pedidos_demo").reads_to_accept
    end

    test "keeps the presses of a tall dialog in view, over no field he is at and not over its last line" do
      folder = his { write_records }
      in_person { Extension::Offer.take(folder.to_s).then { it.installation(shown: it.shown).call } }
      turn_on_package
      acting_as(:owner) { add_order({ "recado" => "sem sal" }) }
      his { write_records(records: { "fornada" => { **PackageFixtures::RECORDS["pedido"], "prefix" => "FOR" } }, commands: { "create" => { "act" => "create", "record" => "fornada" } }, manifest: { "version" => "2.0.0", "reads" => %w[ transcripts tasks people ] }) }
      visit settings_extensions_path
      within("article[data-extension=pedidos_demo]") { click_on "Ler de novo a pasta de “Demo pedidos_demo”, para atualizar" }
      assert_selector "dialog#extension-offer[open] #export-records"
      measured = evaluate_async_script(<<~JS)
        const done = arguments[0]
        Promise.all(document.querySelector("#extension-offer").getAnimations({ subtree: true }).map(it => it.finished)).then(() => {
          const box = document.querySelector("#extension-offer .modal-box"), edge = (selector, side) => box.querySelector(selector).getBoundingClientRect()[side]
          const row = () => edge(".modal-action", "top"), seen = () => [ edge("[data-command=store-confirm]", "bottom") - innerHeight, box.getBoundingClientRect().bottom - innerHeight ]
          box.scrollTop = 0
          const first = seen(), foot = box.getBoundingClientRect(), under = document.elementFromPoint(foot.left + 40, foot.bottom - 6).closest(".modal-action") !== null
          box.querySelector("#export-records").blur()
          box.scrollTop += edge("#export-records", "bottom") - edge("[data-command=store-confirm]", "bottom")
          box.querySelector("#export-records").focus()
          const field = edge("#export-records", "bottom") - row()
          box.scrollTop = box.scrollHeight
          done({ tall: box.scrollHeight - box.clientHeight, first, under, field, last: edge("[data-records-export]", "bottom") - row(), end: seen() })
        })
      JS
      assert_operator measured["tall"], :>, 40, "it scrolls"
      assert_operator measured["first"].max, :<=, 0, "Atualizar is on the screen before he scrolls"
      assert measured["under"], "and nothing is read below them"
      assert_operator measured["field"], :<=, 0, "the box he is at is over the row"
      assert_operator measured["last"], :<=, 0, "and so is the last line, at the end"
      assert_operator measured["end"].max, :<=, 0
    end
  end

  private
    # One of the catalog's was here, kept two orders and was removed.
    def records_left
      entry = admit
      install(entry)
      turn_on_package
      acting_as(:owner) { 2.times { add_order } && Extension.find_by!(name: "pedidos_demo").remove }
    end

    def his
      here, @packages = @packages, @repositories.join("do dono").tap(&:mkpath)
      yield
    ensure
      @packages = here
    end
end

class ExtensionOffersSystemTest < ApplicationSystemTestCase
  include OffersInBrowser

  test "shows what the folder has, then installs and turns it on by mouse, marked as local" do
    folder = his { write_connected("pedidos_demo", reads: %w[ tasks ]) }
    visit settings_extensions_path
    fill_in FIELD, with: folder.to_s
    click_on "Ler e mostrar"
    within("dialog#extension-offer[open]") do
      assert_text "Local, não listada: ninguém conferiu esta extensão."
      assert_text "Lê tarefas"
      click_on "Instalar e ligar"
    end
    assert_selector "#toasts", text: "“Demo pedidos_demo” instalada e ligada."
    assert_selector "article[data-extension=pedidos_demo] [data-extension-origin=local]", text: "local, não listada"
    assert_selector "article[data-extension=pedidos_demo] [data-extension-state=on]"
  end

  test "all by keyboard: ↵ reads, Esc closes with nothing installed, ⌘↵ installs, and a refusal gives the field back as it was" do
    folder = his { write_package }
    visit settings_extensions_path
    find_field(FIELD).send_keys(@repositories.to_s, :enter)
    assert_selector "[data-offer-refusal]", text: "Essa pasta não é a de uma extensão"
    assert_field FIELD, with: @repositories.to_s, focused: true

    2.times do |time|
      find_field(FIELD).then { |field| field.set("") && field.send_keys(folder.to_s, :enter) }
      assert_selector "dialog#extension-offer[open]"
      if time == 1
        until_read
        next press(:control, :enter)
      end

      press(:escape)
      assert_no_selector "dialog[open]"
      assert_not Extension.exists?(name: "pedidos_demo")
    end
    within("dialog#extension-activation[open]") { assert_text "Ler o texto inteiro" }
    assert Extension.exists?(name: "pedidos_demo")
  end

  test "by keyboard: Space takes the mark off the export, and ⌘↵ updates without it" do
    folder = his { write_records }
    in_person { Extension::Offer.take(folder.to_s).then { it.installation(shown: it.shown).call } }
    turn_on_package
    acting_as(:owner) { add_order({ "recado" => "sem sal" }) }
    his { write_records(records: records_with(fields: { "recado" => nil }), manifest: { "version" => "1.1.0" }) }
    visit settings_extensions_path
    within("article[data-extension=pedidos_demo]") { click_on "Ler de novo a pasta de “Demo pedidos_demo”, para atualizar" }
    find_field("Exportar os registros antes, em página HTML e em Markdown", checked: true).send_keys(:space)
    assert_unchecked_field "Exportar os registros antes, em página HTML e em Markdown"
    until_read
    press(:control, :enter)
    assert_selector "#toasts", text: "“Demo pedidos_demo” atualizada. Ela continua ligada."
    assert_equal [ "1.1.0", 0 ], [ Extension.find_by!(name: "pedidos_demo").version, Export.count ]
  end

  private
    def press(*keys)
      keyboard = page.driver.browser.action
      keyboard.key_down(:control) if keys.include?(:control)
      keyboard.send_keys(*keys.without(:control))
      keyboard.key_up(:control) if keys.include?(:control)
      keyboard.perform
    end
end

class ExtensionOffersMobileSystemTest < MobileSystemTestCase
  include OffersInBrowser
end
