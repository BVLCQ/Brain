require "application_system_test_case"
require "support/package_fixtures"
require "support/served_fields"
require "support/text_fit"

# The page of the demo's sample in a real browser (P7-01f; the owner's pick A of `encomendas`): the board by the keys and by the mouse, a
# move with its Desfazer, the form with n, the record, the page while the extension is off, on a phone and in both themes.
class DeclarativePagesSystemTest < ApplicationSystemTestCase
  include PackageFixtures, ServedFields, TextFit
  include PackageFixtures::InBrowser

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "moves a card with its letter and by dragging it, only to where a move leads, and takes it back with Desfazer" do
    on_sample do
      visit "/encomendas"
      focus_page
      press "j"
      assert_selector "[data-card=ENC-0001][data-selected] [data-card-move][aria-keyshortcuts=m]", text: "“Começar produção”"
      press "m"
      assert_toast "ENC-0001 passou a “Em produção”."
      assert_current_path "/encomendas"
      assert_selector "[data-column='1'] [data-card=ENC-0001]"
      within("#toasts") { click_button "Desfazer" }
      assert_selector "[data-column='0'] [data-card=ENC-0001]"
      assert_page_settled

      execute_script("window.sent = 0; document.addEventListener('submit', () => window.sent++, true)")
      drag "ENC-0001", to: 3
      assert_equal 0, evaluate_script("window.sent"), "no move leads there, so nothing is pressed"
      assert_selector "[data-column='0'] [data-card=ENC-0001]"
      drag "ENC-0001", to: 1
      assert_selector "[data-column='1'] [data-card=ENC-0001]"
      assert_equal "producao", ExtensionRecord.find_by!(code: "ENC-0001").state
    end
  end

  test "registers with n on the page, opens the record, marks the yes and edits with e" do
    on_sample do
      visit "/encomendas"
      focus_page
      press "n"
      assert_equal "package-field_cliente", evaluate_script("document.activeElement.id")
      fill_in "Cliente", with: "Marina-demo"
      fill_in "Itens", with: "Broa de milho × 4"
      find("#package-field_retirada").set(Current.today + 1)
      fill_in "Valor (R$)", with: "32.5"
      click_button "Registrar"
      assert_toast "ENC-0003 registrado."
      assert_selector "[data-column='0'] [data-card=ENC-0003]", text: "“Sem sinal”"

      click_link "“Broa de milho × 4”"
      assert_selector "[data-record=ENC-0003]", wait: SETTLE_WAIT
      assert_page_settled
      assert_selector "[data-record] h2", text: "“Broa de milho × 4”"
      assert_selector "[data-fields]", text: "32,50"
      focus_page
      click_button "Marcar “Sinal pago”"
      assert_toast "ENC-0003 atualizado."
      assert_no_selector "[data-command=package-mark]"
      assert_page_settled
      focus_page
      press "e"
      assert_selector "dialog[open] h2", text: "Mudar ENC-0003"
      fill_in "Hora", with: "11:00"
      press [ :control, :enter ]
      assert_no_selector "dialog[open]", wait: SETTLE_WAIT
      assert_page_settled
      assert_selector "[data-fields]", text: "11:00"
      assert_equal %w[ hora ], ExtensionRecord.find_by!(code: "ENC-0003").events.order(:id).last.particulars["after"].keys
      focus_page
      press "b"
      assert_current_path "/encomendas"
    end
  end

  test "gives every control a key or a reason, and no key two controls" do
    on_sample do
      allowed = YAML.load_file(Rails.root.join("test/system/keyboard_allowlist.yml")).keys
      %w[ /encomendas /encomendas/ENC-0001 ].each do |path|
        visit path
        focus_page
        keys = evaluate_script("[...document.querySelectorAll('[aria-keyshortcuts]')].filter((it) => it.checkVisibility()).flatMap((it) => it.getAttribute('aria-keyshortcuts').split(' '))")
        assert_equal keys.uniq, keys, path
        unkeyed = evaluate_script("[...document.querySelectorAll('main [data-command]:not([aria-keyshortcuts])')].map((it) => it.dataset.command)").uniq
        assert_empty unkeyed - allowed, path
      end
    end
  end

  # What the owner did not touch goes back as it was, whatever a browser makes of it on its way through a control.
  test "changes the one field he edited, whatever the others of the record keep" do
    kept = { "cliente" => "Heitor", "nota" => "Ligar antes.\nPortão azul", "recado" => "\numa\r\nduas\u2028três\u2029quatro\u0085cinco ", "paes" => 3, "total" => "1234.50", "pago" => false,
      "entrega" => "2026-12-24", "canal" => "mensagem", "tarefa" => "TASK-9999" }
    write_screens(records: records_with(fields: { "nota" => { "type" => "text", "max" => 300 } }))
    on_package do
      acting_as(:owner) { add_order }
      { "cliente" => "Marina", "nota" => "Ligar antes.\nPortão verde", "paes" => "4", "total" => "10.00", "pago" => "sim", "canal" => "“Balcao”" }.each do |field, value|
        ExtensionRecord.sole.update_columns(document: kept)
        edit(field) { |control| control.tag_name == "select" ? control.select(value) : control.set(value) }
        assert_no_selector "dialog[open]", wait: SETTLE_WAIT
        now = ExtensionRecord.sole.document
        assert_equal kept.except(field), now.except(field), field
        assert_equal({ "paes" => 4, "pago" => true, "canal" => "balcao" }.fetch(field, value), now[field])
        assert_equal [ field ], ExtensionRecord.sole.events.order(:id).last.particulars["after"].keys
      end
    end
  end

  # An update of the package took back what a field accepts, and the record keeps it. A save has to fit today's fields, so it is refused beside
  # that field, with nothing changed; the value stands there, and goes only when he changes it.
  test "keeps a value its field takes no more, says so beside it, and saves when he changes that one too" do
    {
      "canal" => [ "balcao", { "type" => "choice", "required" => true, "options" => %w[ mensagem ] }, "“Mensagem”", "mensagem" ],
      "pago" => [ nil, { "type" => "boolean", "required" => true }, "não", false ],
      "recado" => [ "Portão azul, tocar", { "type" => "text", "max" => 10 }, "Portão", "Portão" ],
      "paes" => [ 3, { "type" => "integer", "min" => 5, "max" => 9 }, "6", 6 ],
      "total" => [ "1.234,5", { "type" => "money" }, "12.5", "12.50" ],
      "entrega" => [ "24/12/2026", { "type" => "date" }, "2026-12-24", "2026-12-24" ],
      "tarefa" => [ "TASK-9999", { "type" => "link", "to" => "PROJ" }, "PROJ-91", "PROJ-91" ]
    }.each do |field, (value, declared, chosen, saved)|
      write_screens(records: records_with(fields: { field => declared }, schema_version: 2, computed: nil), screens: PackageFixtures::SCREENS.deep_merge("board" => { "chips" => [] }, "detail" => { "fields" => %w[ cliente ] }))
      on_package do
        record = acting_as(:owner) { ExtensionRecord.find_by(code: "PED-0001") || add_order({ field => saved }) }
        record.update_columns(document: kept = { "cliente" => "Heitor", field => value }.compact, schema_version: 1)
        edit("cliente") { it.set("Marina") }
        assert_selector "dialog[open] [data-field=#{field}] [data-field-error]", wait: SETTLE_WAIT
        assert_equal kept, record.reload.document, field
        assert_equal value.to_s, find("dialog[open] [data-form-field=#{field}]").value, field
        find("dialog[open] [data-form-field=#{field}]").then { |control| control.tag_name == "select" ? control.select(chosen) : control.set(chosen) }
        find("dialog[open] button[type=submit]").click
        assert_no_selector "dialog[open]", wait: SETTLE_WAIT
        assert_equal({ "cliente" => "Marina", field => saved }, record.reload.document)
      end
    end
  end

  test "keeps what he chose and typed in the form while an agent's record lands on the board" do
    on_sample do
      visit "/encomendas"
      find("#package-field_itens").set("Broa")
      find("#package-field_observacao").set("Sem açúcar")
      find("#package-field_sinal").select("sim")
      find("#package-field_cliente").set("Marina-demo")
      acting_as(:owner) { write_order "create", "cliente" => "Caio-demo", "itens" => "Pão", "retirada" => Current.today.iso8601 }
      assert_selector "[data-card=ENC-0003]", wait: SETTLE_WAIT
      assert_page_settled
      assert_equal [ "Broa", "Sem açúcar", "true", "Marina-demo" ], %w[ itens observacao sinal cliente ].map { find("#package-field_#{it}").value }
    end
  end

  test "says beside the form that no answer came to it, and shows on the way back what was registered meanwhile" do
    on_sample do
      visit "/encomendas"
      { "Broa" => -> { go_back }, "Sonho" => -> { click_link "Encomendas", match: :first } }.each do |breads, come_back|
        before = ExtensionRecord.count
        find("#package-field_cliente").set("Marina-demo")
        find("#package-field_itens").set(breads)
        find("#package-field_retirada").set(Current.today)
        leave_once_the_server_has_it
        assert_equal before + 1, ExtensionRecord.uncached { ExtensionRecord.count }
        # What the server had to say of it was heard here, before he comes back: the board has to ask for its records.
        until_refreshed { Event.broadcast_refresh }
        come_back.call
        assert_selector "main h1", text: "Encomendas", wait: SETTLE_WAIT
        assert_selector "[data-card]", count: before + 1, wait: SETTLE_WAIT
        assert_page_settled
        assert_selector "[data-package-form] [role=status] [data-form-unanswered]"
        assert_equal breads, find("#package-field_itens").value
      end
    end
  end

  # Whether it was written is not known on the page, which says the same and keeps his text.
  test "says the same, and keeps what he wrote, when the form he sent never left the browser" do
    on_sample do
      visit "/encomendas"
      { "Broa" => -> { go_back }, "Sonho" => -> { click_link "Encomendas", match: :first } }.each do |breads, come_back|
        before = ExtensionRecord.count
        find("#package-field_cliente").set("Marina-demo")
        find("#package-field_itens").set(breads)
        find("#package-field_retirada").set(Current.today)
        assert_equal 0, posts { leave_before_it_is_sent }
        come_back.call
        assert_selector "main h1", text: "Encomendas", wait: SETTLE_WAIT
        assert_selector "[data-package-form] [role=status] [data-form-unanswered]"
        assert_page_settled
        assert_selector "[data-package-form] [role=status] [data-form-unanswered]"
        assert_equal [ "Marina-demo", breads ], %w[ cliente itens ].map { find("#package-field_#{it}").value }
        assert_equal before, ExtensionRecord.count
        assert_selector "[data-card]", count: before
      end
    end
  end

  # As Tarefas' board does (tasks_test), through a refresh too, whose markup never says `data-more`.
  test "shades the side of the board where there are more columns, on a phone" do
    on_sample do
      visit "/encomendas"
      at_phone_widths do
        assert_selector "[data-board][data-more='right']"
        assert_shaded "[data-board]"
        find("[data-board]").execute_script("this.scrollTo({ left: 200, behavior: 'instant' })")
        assert_selector "[data-board][data-more='left right']"
        find("[data-board]").execute_script("this.scrollTo({ left: this.scrollWidth, behavior: 'instant' })")
        assert_selector "[data-board][data-more='left']"
        find("[data-board]").execute_script("this.scrollTo({ left: 0, behavior: 'instant' })")
        until_refreshed { acting_as(:owner) { write_order "create", "cliente" => "Caio-demo", "itens" => "Pão", "retirada" => Current.today.iso8601 } }
        assert_selector "[data-board][data-more='right']"
      end
    end
  end

  test "follows the server in a list of the form he left alone, and keeps the one he chose, however many times it changes" do
    on_sample do
      visit "/encomendas"
      find("main h1").click
      assert_a_list_is_his_or_the_servers "#package-field_sinal"
    end
  end

  # In a form, a control's name hides what the form itself has by that name (`form.elements`). What the page's code reads of its forms is
  # asked of the forms themselves, through a morph, a refusal, a save and a press, and none of it may be a field's name.
  test "lets no package name a field after what a form is read by" do
    write_screens
    on_package do
      acting_as(:owner) { add_order }
      visit "/pedidos_demo"
      execute_script(<<~JS)
        window.read = {}
        for (let it = HTMLFormElement.prototype; it; it = Object.getPrototypeOf(it)) {
          for (const [ name, { get, set, value, configurable, enumerable } ] of Object.entries(Object.getOwnPropertyDescriptors(it))) {
            if (!configurable || name === "constructor") continue
            Object.defineProperty(it, name, { configurable, enumerable, set: set ?? (get ? undefined : function(given) { Object.defineProperty(this, name, { value: given, configurable: true, writable: true }) }), get() {
              if (this instanceof HTMLFormElement) window.read[name] = true
              return get ? get.call(this) : value
            } })
          }
        }
      JS
      find("#package-field_recado").set("meio escrito")
      find("main h1").click
      until_refreshed { acting_as(:owner) { add_order } }
      assert_equal "meio escrito", find("#package-field_recado").value
      # On the page, refused, and then in the dialog it comes back in.
      { "package-field" => "nada", "package-dialog-field" => "TASK-0901" }.each do |ids, task|
        find("##{ids}_cliente").set("Marina-demo")
        find("##{ids}_tarefa").set(task)
        find("form:has(##{ids}_tarefa) button[type=submit]").click
        task == "nada" ? assert_selector("[data-field=tarefa] [data-field-error]") : assert_selector("[data-card=PED-0003]")
        assert_page_settled
      end
      find("[data-card=PED-0001] button[data-command=package-card-move]", match: :first).click
      assert_selector "[data-column='1'] [data-card=PED-0001]"
      read = evaluate_script("Object.keys(window.read)")
      assert_empty %w[ id attributes matches closest ] - read
      field = Brain::Extensions::Declarative::Field
      assert_empty read.grep(Brain::Extensions::Declarative::Part::NAME) - field::RESERVED - field::OF_FORM
    end
  end

  # The move was made elsewhere, and this page had not heard of it yet.
  test "says where the card is when another tab moved it first" do
    on_sample do
      visit "/encomendas"
      focus_page
      execute_script("document.addEventListener('turbo:before-stream-render', (event) => event.preventDefault(), true)")
      acting_as(:owner) { write_order "comecar", "code" => "ENC-0001" }
      find("[data-card=ENC-0001] button").click
      assert_toast "ENC-0001 está em “Em produção”, e nenhum passo daí leva aonde foi pedido. Nada mudou."
      assert_no_selector "dialog[open]"
      assert_selector "[data-column='1'] [data-card=ENC-0001]"
    end
  end

  test "says its area is off, with Ligar, and comes back with every record" do
    on_sample do
      acting_as(:owner) { Extension.find_by!(name: "encomendas").turn_off }
      visit "/encomendas/ENC-0002"
      assert_selector "[data-extension-off]", text: "“Encomendas”"
      focus_page
      press "l"
      assert_selector "h2", text: "ENC-0002"
    end
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core and fits a phone, with wide letters and words of no end too, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      on_sample do
        %w[ /encomendas /encomendas/ENC-0002 /encomendas/revise?code=ENC-0002 ].each { fits_a_phone(it) }
      end
      FileUtils.rm_rf(@packages.join("encomendas"))
      long = "W" * 60
      labels = labels_of("pedidos_demo", PackageFixtures::RECORDS).deep_merge("pedidos_demo" => { "records" => { "pedido" => { "name" => long, "fields" => { "cliente" => long, "pago" => long, "canal" => long },
        "options" => { "canal" => { "balcao" => long } }, "states" => { "recebido" => long }, "moves" => { "comecar" => long } } } })
      write_screens(manifest: { "title" => long }, labels:)
      on_package do
        acting_as(:owner) { add_order({ "cliente" => "W" * 80, "recado" => "W" * 500, "canal" => "balcao" }) }
        %w[ /pedidos_demo /pedidos_demo/PED-0001 /pedidos_demo/revise?code=PED-0001 /pedidos_demo/create ].each { fits_a_phone(it) }
      end
    end
  end

  private
    # Sends the form and goes to Pessoas while the server has it and has not answered, and then lets it write.
    def leave_once_the_server_has_it
      came, go, done = Queue.new, Queue.new, Queue.new
      hold = ->(*, action) { came.push(true) && go.pop(timeout: 30) if action[:method] == "POST" }

      over = ->(*, action) { done << action[:status] if action[:method] == "POST" }

      ActiveSupport::Notifications.subscribed(over, "process_action.action_controller") do
        ActiveSupport::Notifications.subscribed(hold, "start_processing.action_controller") do
          execute_script("document.querySelector('[data-package-form] form').requestSubmit()")
          assert came.pop(timeout: 20), "the server never had the form"
          click_link "Pessoas", match: :first
          assert_selector "main h1", text: "Pessoas", wait: SETTLE_WAIT
        ensure
          go << true
        end
        assert_equal 303, done.pop(timeout: 30), "the server did not register it"
      ensure
        page.server.wait_for_pending_requests
      end
    end

    # Sends the form and goes to Pessoas as Turbo is about to ask: the request is given up before the browser makes it.
    def leave_before_it_is_sent
      execute_script(<<~JS)
        addEventListener("turbo:submit-start", () => document.querySelector("nav a[href='/pessoas']").click(), { once: true })
        document.querySelector("[data-package-form] form").requestSubmit()
      JS
      assert_selector "main h1", text: "Pessoas", wait: SETTLE_WAIT
      assert_page_settled
      page.server.wait_for_pending_requests
    end

    # How many forms reached the server meanwhile.
    def posts(&)
      reached = Queue.new
      ActiveSupport::Notifications.subscribed(->(*, action) { reached << true if action[:method] == "POST" }, "start_processing.action_controller", &)
      reached.size
    end

    # At the widths of two phones: no sideways scroll, and no control past the edge or cut.
    def fits_a_phone(path)
      visit path
      assert_selector "[data-package]"
      assert_page_settled
      assert_empty evaluate_script(<<~JS), "#{path}: areas past the sidebar's edge, under the page"
        [ ...document.querySelectorAll("#shell-sidebar nav a") ]
          .filter((it) => it.getBoundingClientRect().right > document.querySelector("#shell-sidebar").getBoundingClientRect().right)
          .map((it) => it.textContent.trim())
      JS
      assert_no_axe_violations
      at_phone_widths do |width|
        %w[ normal 0.12em ].each do |spacing|
          wide, past = evaluate_script(<<~JS, spacing)
            ((spacing) => {
              const letters = new CSSStyleSheet(), page = document.documentElement
              letters.replaceSync(`* { letter-spacing: ${spacing} !important; transition: none !important }`)
              document.adoptedStyleSheets.push(letters)
              const controls = [ ...document.querySelectorAll(":is(main, dialog[open]) :is(button, a.btn, label, h1, h2, input, select, textarea)") ]
                .filter((it) => it.checkVisibility() && !it.closest("[data-board]"))
              const answer = [ page.scrollWidth, controls.filter((it) => it.getBoundingClientRect().right > innerWidth + 0.5 || (it.matches("button, a.btn") && it.scrollWidth > it.clientWidth + 1)).map((it) => it.outerHTML.slice(0, 160)) ]
              document.adoptedStyleSheets.pop()
              return answer
            })(arguments[0])
          JS
          assert_operator wide, :<=, width, "#{path}, #{spacing}"
          assert_empty past, "#{path}, #{width} px, #{spacing}"
        end
        assert_no_axe_violations
      end
    end

    # Opens the record's form, has one field changed, and saves.
    def edit(field)
      visit "/pedidos_demo/revise?code=PED-0001"
      assert_selector "dialog[open]"
      yield find("dialog[open] [data-form-field=#{field}]")
      find("dialog[open] button[type=submit]").click
    end

    def on_package
      with_packages do |registry|
        assert_empty registry.broken
        turn_on_package
        yield
      end
    end

    def focus_page
      find("main h1").click
    end

    def press(*keys)
      if keys.first.is_a?(Array)
        modifier, *rest = keys.first
        page.driver.browser.action.key_down(modifier).send_keys(*rest).key_up(modifier).perform
      else
        page.driver.browser.action.send_keys(*keys).perform
      end
    end

    def on_sample
      with_sample do
        acting_as(:owner) do
          Brain::Extensions::Declarative.install(DemoContent::SAMPLE)
          Extension.turn_on("encomendas")
          write_order "create", "cliente" => "Sônia-demo", "itens" => "Bolo de fubá × 2", "retirada" => (Current.today + 2).iso8601, "hora" => "10:00", "valor" => "96.00"
          write_order "create", "cliente" => "Heitor-demo", "itens" => "Cento de pão de queijo × 3", "retirada" => (Current.today - 1).iso8601, "sinal" => true
          write_order "comecar", "code" => "ENC-0002"
        end
        yield
      end
    end

    def write_order(command, params) = ExtensionCommand.new(Brain::Extensions.registry.command("encomendas.#{command}")).call(params)

    # The answer of a write, which a busy machine may take its time to draw.
    def assert_toast(text) = assert_selector("#toasts", text:, wait: SETTLE_WAIT)

    def drag(code, to:) = find("[data-card=#{code}]").drag_to(find("[data-column='#{to}']"))
end
