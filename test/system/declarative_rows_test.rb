require "application_system_test_case"
require "support/package_fixtures"
require "support/text_fit"

# What the timeline and the list of a package do in a real browser (P7-01g, the owner's pick E of `relatorios`), at each size: a record opens and
# closes in its own place, and nothing else of the page moves.
module DeclarativeRowsCases
  extend ActiveSupport::Concern
  include PackageFixtures, TextFit
  include PackageFixtures::InBrowser

  included do
    setup do
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end

    { "a timeline" => PackageFixtures::TIMELINE, "a list" => PackageFixtures::LIST }.each do |name, screens|
      test "opens and closes a record of #{name} in its own place, and leaves the rest of the page as it was" do
        on_package(screens) do
          12.times { order "recado" => "pedido #{it}", "entrega" => day(-it) }
          visit "/pedidos_demo"
          find("#package-field_recado").set("meio escrito")
          mark_the_page
          code = "PED-0006"
          within(item(code)) { click_link "“Heitor-demo”" }
          assert_selector "#{item(code)}[aria-current=true] [data-record=#{code}]", text: "“pedido 5”"
          assert_current_path "/pedidos_demo/#{code}"
          assert_equal "meio escrito", find("#package-field_recado").value

          other = "PED-0008"
          execute_script("document.querySelector(arguments[0]).scrollIntoView({ block: 'center' })", item(other))
          held = top_of(other)
          within(item(other)) { click_link "“Heitor-demo”" }
          assert_selector "#{item(other)}[aria-current=true] [data-record=#{other}]"
          assert_selector "[data-record]", count: 1
          assert_in_delta held, top_of(other), 2, "what he pressed stays under his finger, whatever opened or closed above it"
          within(item(other)) { click_link "Fechar" }
          assert_no_selector "[data-record]"
          assert_current_path "/pedidos_demo"
          assert_equal "meio escrito", find("#package-field_recado").value
          assert_same_page

          go_back
          assert_selector "#{item(other)} [data-record=#{other}]", wait: ApplicationSystemTestCase::SETTLE_WAIT
        end
      end
    end

    test "opens at the address of a record far down, and says which address is of none" do
      on_package(PackageFixtures::TIMELINE) do
        60.times { order "entrega" => day(-it) }
        visit "/pedidos_demo/PED-0048"
        assert_selector "[data-record=PED-0048]"
        assert_operator top_of("PED-0048"), :<, evaluate_script("innerHeight")
        assert_operator evaluate_script("document.querySelector('#record-PED-0048').getBoundingClientRect().bottom"), :>, 0
        assert_selector "[data-pager] [aria-current=page]", text: "Página 1 de 2"

        visit "/pedidos_demo/PED-0999"
        find("#package-field_recado").set("meio escrito")
        within("[data-gone]") { click_link "Fechar" }
        assert_no_selector "[data-gone]"
        assert_equal "meio escrito", find("#package-field_recado").value

        within("[data-pager]") { click_link "Próxima" }
        assert_selector item("PED-0060")
        assert_no_selector item("PED-0001")
        assert_current_path "/pedidos_demo?pagina=2"
        assert_operator evaluate_script("Math.abs(document.querySelector('#package-rows').getBoundingClientRect().top)"), :<, evaluate_script("innerHeight / 2"), "the page begins at its top"
        assert_equal "meio escrito", find("#package-field_recado").value
      end
    end

    test "keeps the record open, and what he typed, while an agent's arrive and its own changes" do
      on_package(PackageFixtures::TIMELINE) do
        2.times { order "entrega" => day(-it) }
        visit "/pedidos_demo"
        within(item("PED-0001")) { click_link "Abrir" }
        assert_selector "[data-record=PED-0001]"
        find("#package-field_recado").set("meio escrito")
        execute_script("const said = document.querySelector('[data-permissions] p'); said.dataset.liveUntilAsked = ''; said.textContent = 'dito uma vez'")
        until_refreshed { order "entrega" => day(1) }
        assert_selector item("PED-0003")
        assert_selector "#{item("PED-0001")}[aria-current=true] [data-record=PED-0001]"
        until_refreshed { acting_as(:owner) { Brain::Extensions.run("pedidos_demo.revise") { ExtensionRecord.find_by!(code: "PED-0001").revise({ "paes" => 7 }) } } }
        assert_selector "[data-record=PED-0001] dd", text: "7"
        assert_selector "[data-permissions] p", text: "dito uma vez", wait: 0
        assert_equal "meio escrito", find("#package-field_recado").value
        within(item("PED-0001")) { click_link "Fechar" }
        assert_no_selector "[data-record]"
        until_refreshed { order "entrega" => day(2) }
        assert_no_selector "[data-record]", wait: 0

        within(item("PED-0002")) { click_link "Abrir" }
        assert_selector "[data-record=PED-0002]"
        until_refreshed { acting_as(:owner) { ExtensionRecord.find_by!(code: "PED-0002").events.where(action: "extension_record_created").sole.undo } }
        assert_selector "[data-gone]"
        assert_no_selector item("PED-0002")
        assert_selector item("PED-0001")
        assert_equal "meio escrito", find("#package-field_recado").value, "a record that leaves takes nothing else with it"
      end
    end

    test "acts on the open record without closing it, and says why an act was refused" do
      on_package(PackageFixtures::TIMELINE) do
        2.times { order "entrega" => day(-it) }
        visit "/pedidos_demo/PED-0002"
        until_answered { within(item("PED-0002")) { click_button "“Comecar”" } }
        assert_selector "#{item("PED-0002")}[aria-current=true] .step-primary", text: "“Producao”"
        assert_current_path "/pedidos_demo/PED-0002"

        execute_script("document.addEventListener('turbo:before-stream-render', (event) => event.preventDefault(), true)")
        acting_as(:owner) { Brain::Extensions.run("pedidos_demo.terminar") { ExtensionRecord.find_by!(code: "PED-0002").move("terminar") } }
        within(item("PED-0002")) { click_button "“Terminar”" }
        assert_selector "#toasts", text: "PED-0002 está em “Pronto”", wait: ApplicationSystemTestCase::SETTLE_WAIT
        assert_selector "[data-record=PED-0002]"
      end
    end

    test "draws the page that came when the area went off, or the session ended, in the meantime" do
      on_package(PackageFixtures::LIST) do
        order
        visit "/pedidos_demo"
        assert_selector item("PED-0001")
        execute_script("document.addEventListener('turbo:before-stream-render', (event) => event.preventDefault(), true)")
        acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").turn_off }
        click_link "“Heitor-demo”"
        assert_selector "[data-extension-off]", wait: ApplicationSystemTestCase::SETTLE_WAIT
      end
    end
  end

  private
    def on_package(screens, **package)
      write_screens(screens:, **package)
      with_packages do |registry|
        assert_empty registry.broken
        turn_on_package
        yield
      end
    end

    def order(given = {}, **values) = acting_as(:owner) { add_order({ "cliente" => "Heitor-demo", **given, **values }) }
    def day(from_today) = (Current.today + from_today).iso8601
    def item(code) = "[data-card=#{code}]"
    def top_of(code) = evaluate_script("document.querySelector(arguments[0]).getBoundingClientRect().top", item(code))

    # A page drawn anew loses the mark on its form.
    def mark_the_page = execute_script("document.querySelector('[data-package-form]').mark = true")
    def assert_same_page = assert(evaluate_script("document.querySelector('[data-package-form]').mark === true"), "the page was drawn anew")
end

class DeclarativeRowsSystemTest < ApplicationSystemTestCase
  include DeclarativeRowsCases

  test "opens, walks, acts and closes by the keys, on the selected record alone" do
    on_package(PackageFixtures::TIMELINE) do
      3.times { order "entrega" => day(-it) }
      visit "/pedidos_demo"
      assert_selector "#{item("PED-0001")}[data-selected]"
      press "j"
      assert_selector "#{item("PED-0002")}[data-selected]"
      press :enter
      assert_selector "#{item("PED-0002")}[data-selected] [data-record=PED-0002]"
      assert_equal "record-PED-0002", focused, "the focus stays on what he opened"
      assert_selector "#{item("PED-0002")} button[aria-keyshortcuts=m]", text: "“Comecar”"
      press "j"
      assert_selector "#{item("PED-0003")}[data-selected]"
      assert_no_selector "[data-record] [aria-keyshortcuts=m]"
      press "k"
      press "m"
      assert_selector "#{item("PED-0002")} .step-primary", text: "“Producao”", wait: ApplicationSystemTestCase::SETTLE_WAIT
      assert_equal "producao", ExtensionRecord.find_by!(code: "PED-0002").state
      assert_page_settled
      find("main h1").click
      assert_selector "#{item("PED-0002")}[data-selected] a[aria-keyshortcuts=i]", text: "Editar"
      press "i"
      assert_selector "dialog[open] h2", text: "Mudar PED-0002"
      within("dialog[open]") { fill_in "Paes", with: "9" }
      until_answered { find("dialog[open] button[type=submit]").click }
      assert_current_path "/pedidos_demo/PED-0002"
      assert_selector "[data-record=PED-0002] dd", text: "9"
      find("main h1").click
      press "b"
      assert_no_selector "[data-record]"
      assert_current_path "/pedidos_demo"
    end
  end

  test "presses the control the Tab reached, and keeps the focus on it" do
    on_package(PackageFixtures::TIMELINE) do
      3.times { order "entrega" => day(-it) }
      visit "/pedidos_demo"
      assert_selector "#{item("PED-0001")}[data-selected]"
      execute_script("document.querySelector(arguments[0]).focus()", "#{item("PED-0003")} a.btn")
      press :enter
      assert_selector "#{item("PED-0003")}[data-selected] [data-record=PED-0003]"
      assert_no_selector "[data-record=PED-0001]"
      assert_equal "Fechar", evaluate_script("document.activeElement.textContent.trim()")

      execute_script("document.querySelector(arguments[0]).focus()", "#{item("PED-0003")} button[data-command=package-card-move]")
      until_answered { press :enter }
      assert_equal "producao", ExtensionRecord.find_by!(code: "PED-0003").state
      assert_selector "[data-record=PED-0003]"
    end
  end

  test "presses a link of the list that is in no record, and not the record that is selected" do
    on_package(PackageFixtures::TIMELINE) do
      51.times { order "entrega" => day(-it) }
      2.times { order }
      visit "/pedidos_demo"
      assert_selector "[data-card][data-selected]"
      execute_script("document.querySelector('[data-undated-elsewhere] a').focus()")
      press :enter
      assert_selector "[data-undated]"
      assert_no_selector "[data-record]"
      assert_current_path "/pedidos_demo?pagina=2"
    end
  end

  test "keeps the record open when a press of it comes the moment it opens" do
    on_package(PackageFixtures::TIMELINE) do
      2.times { order "entrega" => day(-it) }
      visit "/pedidos_demo"
      execute_script(<<~JS, "#{item("PED-0002")} [data-record]", "#{item("PED-0002")} button[data-command=package-card-move]")
        const [ record, move ] = arguments
        const opened = new MutationObserver(() => {
          if (document.querySelector(record)) {
            opened.disconnect()
            document.querySelector(move).click()
          }
        })
        opened.observe(document.querySelector("#package-rows"), { childList: true, subtree: true })
      JS
      until_answered { find("#{item("PED-0002")} a.btn").click }
      assert_equal "producao", ExtensionRecord.find_by!(code: "PED-0002").state
      assert_current_path "/pedidos_demo/PED-0002"
      assert_selector "[data-record=PED-0002]"
    end
  end

  test "gives the keys to the next record when the one he opens is gone by then" do
    on_package(PackageFixtures::LIST) do
      3.times { order }
      visit "/pedidos_demo"
      press "j"
      assert_selector "#{item("PED-0002")}[data-selected]"
      execute_script("document.addEventListener('turbo:before-stream-render', (event) => event.preventDefault(), true)")
      acting_as(:owner) { ExtensionRecord.find_by!(code: "PED-0002").events.where(action: "extension_record_created").sole.undo }
      press :enter
      assert_selector "[data-gone]"
      assert_no_selector item("PED-0002")
      assert_selector "#{item("PED-0001")}[data-selected]"
      assert_equal "record-PED-0001", focused
    end
  end

  test "gives every control a key or a reason, and no key two controls" do
    on_package(PackageFixtures::TIMELINE, templates: { "resumo" => "{{ today }}" }) do
      2.times { order "entrega" => day(-it), "recado" => "x" * 500 }
      order
      allowed = YAML.load_file(Rails.root.join("test/system/keyboard_allowlist.yml")).keys
      %w[ /pedidos_demo /pedidos_demo/PED-0002 /pedidos_demo/PED-0003 /pedidos_demo/PED-0999 ].each do |path|
        visit path
        assert_selector "[data-card][data-selected]"
        keys = evaluate_script("[...document.querySelectorAll('[aria-keyshortcuts]')].filter((it) => it.checkVisibility()).flatMap((it) => it.getAttribute('aria-keyshortcuts').split(' '))")
        assert_equal keys.uniq, keys, path
        unkeyed = evaluate_script("[...document.querySelectorAll('main [data-command]:not([aria-keyshortcuts])')].map((it) => it.dataset.command)").uniq
        assert_empty unkeyed - allowed, path
      end
    end
  end

  test "keeps each word of an open record's steps whole, with its quotation marks, on a phone" do
    on_package(PackageFixtures::TIMELINE) do
      order
      visit "/pedidos_demo/PED-0001"
      assert_selector "#{item("PED-0001")} ol.steps li", minimum: 3
      assert_page_settled
      at_phone_widths do |width|
        assert_empty words_split("ol.steps"), "#{width} px"
        with_wide_letters { assert_empty words_split("ol.steps"), "#{width} px, in wide letters" }
      end
    end
  end

  test "leads from the board to the whole of a column, and back" do
    on_package(PackageFixtures::SCREENS) do
      52.times { order "entrega" => day(it) }
      visit "/pedidos_demo"
      click_link "e mais 2"
      assert_selector "[data-rows-count]", text: "52", wait: ApplicationSystemTestCase::SETTLE_WAIT
      within("[data-pager]") { click_link "Próxima" }
      assert_selector item("PED-0052")
      until_answered { within(item("PED-0051")) { click_button "“Comecar”" } }
      assert_no_selector item("PED-0051")
      assert_selector item("PED-0052")
      assert_page_settled
      find("main h1").click
      press "b"
      assert_selector "[data-board]", wait: ApplicationSystemTestCase::SETTLE_WAIT
    end
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core and fits a phone, with wide letters and words of no end too, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      long = "W" * 60
      labels = labels_of("pedidos_demo", PackageFixtures::RECORDS).deep_merge("pedidos_demo" => { "records" => { "pedido" => { "name" => long, "fields" => { "cliente" => long, "pago" => long, "entrega" => long },
        "options" => { "canal" => { "balcao" => long } }, "states" => { "recebido" => long }, "moves" => { "comecar" => long } } } })
      { PackageFixtures::TIMELINE => {}, PackageFixtures::LIST => { labels:, manifest: { "title" => long } }, PackageFixtures::TIMELINE.merge("form" => {}).except("form") => { labels:, manifest: { "title" => long } },
        PackageFixtures::SCREENS => { labels: } }.each do |screens, package|
        ExtensionRecord.delete_all
        on_package(screens, **package) do
          words = package.empty? ? {} : { "cliente" => "W" * 80, "recado" => "W" * 500, "canal" => "balcao" }
          visit "/pedidos_demo"
          fits_a_phone if screens.key?("timeline")
          order words, "entrega" => "2019-01-01"
          order words
          52.times { order "entrega" => day(it) }
          screens.key?("board") ? visit("/pedidos_demo?coluna=0") : visit("/pedidos_demo/#{ExtensionRecord.order(:id).second.code}")
          assert_selector "[data-pager]"
          fits_a_phone
          next if screens.key?("board")

          visit "/pedidos_demo/#{ExtensionRecord.order(:id).first.code}"
          fits_a_phone
          visit "/pedidos_demo/PED-9999"
          fits_a_phone
        end
      end
    end
  end

  private
    def press(*keys) = page.driver.browser.action.send_keys(*keys).perform
    def focused = evaluate_script("document.activeElement.id")

    # The words of a part of the page that begin on one line and end on another.
    def words_split(scope)
      evaluate_script(<<~'JS', "#{scope} bdi")
        [ ...document.querySelectorAll(arguments[0]) ].flatMap(({ firstChild: text }) => [ ...text.data.matchAll(/\S+/g) ].filter((word) => {
          const range = document.createRange()
          range.setStart(text, word.index)
          range.setEnd(text, word.index + word[0].length)
          return range.getClientRects().length > 1
        }).map(([ word ]) => word))
      JS
    end

    # At the widths of two phones, with this computer's letters and with the widest: no sideways scroll, and nothing of the records past
    # their card or cut.
    def fits_a_phone
      assert_page_settled
      assert_no_axe_violations
      at_phone_widths do |width|
        assert_nothing_past width
        with_wide_letters { assert_nothing_past width }
        assert_no_axe_violations
      end
    end

    def assert_nothing_past(width)
      wide, past = evaluate_script(<<~JS)
        (() => {
          const past = [ ...document.querySelectorAll("#package-rows, #package-rows *") ].filter((it) => {
            const { left, right } = it.getBoundingClientRect()
            return it.checkVisibility() && !it.closest("ol.steps, .timeline > li > hr") && (left < 0 || right > innerWidth + 0.5 || (it.matches("button, a.btn, .badge") && it.scrollWidth > it.clientWidth + 1))
          })
          return [ document.documentElement.scrollWidth, past.map((it) => it.outerHTML.slice(0, 160)) ]
        })()
      JS
      assert_operator wide, :<=, width, current_path
      assert_empty past, "#{current_path}, #{width} px"
    end
end

class DeclarativeRowsMobileSystemTest < MobileSystemTestCase
  include DeclarativeRowsCases

  test "puts the records before the form on a phone while one is open" do
    on_package(PackageFixtures::TIMELINE) do
      order "entrega" => day(0)
      visit "/pedidos_demo"
      assert_operator form_top, :<, rows_top
      execute_script("document.querySelector(arguments[0]).scrollIntoView({ block: 'center' })", item("PED-0001"))
      held = top_of("PED-0001")
      assert_equal "none", evaluate_script("getComputedStyle(document.querySelector('#package-rows').parentElement).transitionProperty"), "under reduced motion the order would change a frame late"
      click_link "Abrir"
      assert_selector "[data-record]"
      assert_includes 0..held, top_of("PED-0001"), "what he pressed is in sight while the records go before the form, at the top of the page"
      assert_operator rows_top, :<, form_top
      visit "/pedidos_demo/PED-0001"
      assert_operator rows_top, :<, form_top
    end
  end

  private
    def form_top = evaluate_script("document.querySelector('[data-package-form]').getBoundingClientRect().top")
    def rows_top = evaluate_script("document.querySelector('#package-rows').getBoundingClientRect().top")
end
