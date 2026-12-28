require "application_system_test_case"
require "support/package_fixtures"

# What he has half written in the form of a package's page, whatever is drawn around it (P7-01g): the address moves with what opens in
# place, so Voltar, Avançar, and an answer that was under way when it moved, are each about an address the page has left.
class DeclarativeDraftsTest < ApplicationSystemTestCase
  include PackageFixtures
  include PackageFixtures::InBrowser

  # Answers held on the server until the test lets them go, or that fail: the page's own, the frame's, a command's, or a page of the Core's.
  # Let go, a request is waited for until the server has ended it, which it does even when the browser gave it up.
  module Held
    mattr_accessor :what, :broken
    CAME, GO, ENDED = Queue.new, Queue.new, Queue.new

    def self.hold(what, broken: false) = (self.what, self.broken = what, broken)
    def self.came! = CAME.pop(timeout: 20) || raise("nothing came to be held")

    def self.go
      GO << true
      ENDED.pop(timeout: 20) || raise("the held request did not end")
    end

    def self.pass(kind)
      return yield(what == :broken) unless what == kind

      begin
        breaks, self.what = broken, nil
        CAME << true
        GO.pop(timeout: 30)
        yield breaks
      ensure
        ENDED << true
      end
    end

    def self.clear
      self.what = nil
      GO << true while GO.num_waiting.positive?
    end

    # Around the whole of the action, the drawing of its page too.
    module Pages
      def process_action(*)
        framed = request.headers["Turbo-Frame"].present?
        Held.pass(framed ? :frame : :page) { |breaks| framed && breaks ? render(html: "<h1>quebrou</h1>".html_safe, status: :internal_server_error) : super }
      end
    end

    module Commands
      def process_action(*) = Held.pass(:press) { |breaks| breaks ? head(:internal_server_error) : super }
    end

    module People
      def process_action(*) = Held.pass(:people) { super }
    end
  end
  ExtensionPagesController.prepend(Held::Pages)
  ExtensionCommandsController.prepend(Held::Commands)
  PeopleController.prepend(Held::People)

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  teardown do
    network(offline: false)
    [ Held::CAME, Held::GO, Held::ENDED ].each(&:clear)
  end

  test "keeps the record open and the form when a live refresh that was under way comes after it" do
    on_orders(12) do
      draft
      Held.hold(:page)
      order "entrega" => day(1)
      Held.came!
      execute_script("document.querySelector(arguments[0]).scrollIntoView({ block: 'center' })", item("PED-0008"))
      open_record "PED-0008"
      held = top_of("PED-0008")
      assert_operator evaluate_script("scrollY"), :>, 100
      let_go
      assert_selector item("PED-0013")
      assert_open "PED-0008"
      assert_draft
      assert_in_delta held, top_of("PED-0008"), 2, "the page stays where he is reading it"
      go_back
      assert_closed
      assert_draft
      go_back
      assert_no_selector "[data-package-form]", wait: SETTLE_WAIT
    end
  end

  test "keeps the record open and the form when the answer of a press on another comes after it, with its toast and its new state" do
    on_orders(screens: PackageFixtures::LIST) do
      draft
      open_record "PED-0001"
      Held.hold(:press)
      within(item("PED-0003")) { click_button "“Comecar”" }
      Held.came!
      open_record "PED-0002"
      let_go
      assert_selector "#toasts", text: "PED-0003 passou a", wait: SETTLE_WAIT
      assert_selector "#{item("PED-0003")} button", text: "“Terminar”"
      assert_open "PED-0002"
      assert_draft
      go_back
      assert_open "PED-0001"
      assert_draft
      go_back
      assert_closed
      assert_draft
    end
  end

  test "opens the record he pressed when a live refresh is drawn before its answer" do
    on_orders do
      draft
      Held.hold(:frame)
      within(item("PED-0002")) { click_link "Abrir" }
      Held.came!
      until_refreshed { order "entrega" => day(1) }
      let_go
      assert_open "PED-0002"
      assert_selector item("PED-0004")
      assert_draft
    end
  end

  test "draws the last record he pressed, and none that he pressed before it" do
    on_orders do
      draft
      execute_script(<<~JS, "#{item("PED-0001")} a.btn")
        const other = arguments[0], rows = document.querySelector("#package-rows")
        window.drawn = []
        new MutationObserver(() => window.drawn.push(rows.querySelector("[data-record]")?.dataset.record)).observe(rows, { childList: true, subtree: true })
        rows.addEventListener("turbo:before-frame-render", () => document.querySelector(other).click(), { once: true })
      JS
      within(item("PED-0003")) { click_link "Abrir" }
      assert_open "PED-0001"
      assert_equal [ "PED-0001" ], evaluate_script("window.drawn").uniq
      assert_draft
      go_back
      assert_closed
    end
  end

  test "follows the last thing he asked: a link pressed after a record opened is no late answer" do
    on_orders(templates: { "resumo" => "{{ today }}", "outro" => "{{ today }}" }) do
      draft
      Held.hold(:page)
      order "entrega" => day(1)
      Held.came!
      open_record "PED-0002"
      click_link "“Outro”"
      let_go
      assert_selector "a[aria-current=true]", text: "“Outro”", wait: SETTLE_WAIT
      assert_equal "/pedidos_demo?modelo=1", address
      assert_draft
      go_back
      assert_open "PED-0002"
      assert_selector "a[aria-current=true]", text: "“Resumo”"
      assert_draft
    end
  end

  test "opens nothing here for a click that opened a tab, or that something else took" do
    on_orders do
      draft
      here, abrir = current_window, find("#{item("PED-0002")} a.btn")
      { "a tab" => -> { abrir.click(tab_key) }, "a window" => -> { abrir.click(:shift) },
        "the middle button" => -> { page.driver.browser.action.move_to(abrir.native).pointer_down(:middle).pointer_up(:middle).perform },
        "a link that opens elsewhere" => -> { execute_script("arguments[0].target = '_blank'", abrir); abrir.click },
        "a click taken" => -> { execute_script("arguments[0].target = ''; addEventListener('click', (event) => event.preventDefault(), { capture: true, once: true })", abrir); abrir.click }
      }.each_with_index do |(how, click), index|
        opened = how == "a click taken" ? nil : window_opened_by(&click)
        click.call unless opened
        opened&.close
        switch_to_window here
        until_refreshed { order "entrega" => day(index + 1) }
        assert_no_selector "#package-rows[busy]"
        assert_selector item("PED-000#{index + 4}")
        assert_closed
        assert_draft
      end
      open_record "PED-0002"
    end
  end

  test "shows the page of the Core he went back to, or on to, though a record he had pressed was still on its way" do
    on_orders do
      visit "/pessoas"
      find(:link, "“Demo pedidos_demo”", match: :first).click
      assert_selector item("PED-0002")
      assert_page_settled

      # The record's answer comes before the page's.
      execute_script("Turbo.cache.clear()")
      press_once_asked "PED-0002"
      Held.hold(:people)
      execute_script("history.back()")
      Held.came!
      Held.go
      drawn_by_now
      assert_no_selector "[data-record]"
      assert_not_equal "/pedidos_demo/PED-0002", address
      Held.go
      assert_selector "main h1", text: "Pessoas", wait: SETTLE_WAIT
      assert_equal "/pessoas", address
      until_refreshed { order "entrega" => day(1) }
      assert_selector "main h1", text: "Pessoas"
      go_forward
      assert_selector item("PED-0002"), wait: SETTLE_WAIT
      assert_closed

      # And after it, when the copy the browser keeps of this page had none.
      press_once_asked "PED-0002"
      click_link "Pessoas", match: :first
      assert_selector "main h1", text: "Pessoas", wait: SETTLE_WAIT
      Held.go
      go_back
      assert_selector item("PED-0002"), wait: SETTLE_WAIT
      drawn_by_now
      assert_closed
      assert_no_selector "#package-rows[src]"
    end
  end

  test "draws the last of two records he pressed, when the first one's answer comes after, broken or not" do
    on_orders do
      draft
      [ false, true ].each do |broken|
        press_once_asked("PED-0003", broken:)
        within(item("PED-0001")) { click_link "Abrir" }
        assert_open "PED-0001"
        Held.go
        drawn_by_now
        assert_open "PED-0001"
        assert_no_selector "#toasts [data-unanswered]"
        assert_draft
        go_back
        assert_closed
      end

      # The first one's comes, or fails, while the last is still on its way.
      press_once_asked "PED-0003"
      Held.hold(:frame)
      execute_script("document.querySelector(arguments[0]).click()", "#{item("PED-0001")} a.btn")
      Held.came!
      Held.go
      drawn_by_now
      assert_no_selector "[data-record]"
      execute_script(<<~JS)
        const request = { url: new URL("/pedidos_demo/PED-0003", location.href) }
        document.querySelector("#package-rows").dispatchEvent(new CustomEvent("turbo:fetch-request-error", { bubbles: true, detail: { request } }))
      JS
      assert_no_selector "#toasts [data-unanswered]"
      Held.go
      assert_open "PED-0001"
      assert_draft
    end
  end

  # An answer waits for a repaint before it is drawn, and by then the frame may be at the address he asked for next.
  test "draws the last of two records he pressed, when the first one's answer was about to be drawn" do
    on_orders do
      execute_script(<<~JS, "#{item("PED-0003")} a.btn")
        const next = arguments[0], rows = document.querySelector("#package-rows")
        document.addEventListener("turbo:before-frame-render", function about({ target }) {
          if (target !== rows) return
          document.removeEventListener("turbo:before-frame-render", about, true)
          document.querySelector(next).click()
        }, true)
      JS
      within(item("PED-0001")) { click_link "Abrir" }
      assert_open "PED-0003"
      drawn_by_now
      assert_open "PED-0003"
      go_back
      assert_closed
    end
  end

  test "draws no record he had pressed once he goes on, not even one whose answer is here" do
    on_orders do
      execute_script(<<~JS)
        const rows = document.querySelector("#package-rows")
        window.drawn = []
        new MutationObserver(() => window.drawn.push(rows.querySelector("[data-record]")?.dataset.record)).observe(rows, { childList: true, subtree: true })
        rows.addEventListener("turbo:before-frame-render", () => document.querySelector("a[href='/pessoas']").click(), { once: true })
      JS
      within(item("PED-0003")) { click_link "Abrir" }
      assert_selector "main h1", text: "Pessoas", wait: SETTLE_WAIT
      assert_empty evaluate_script("window.drawn").compact
      go_back
      assert_selector item("PED-0003"), wait: SETTLE_WAIT
      assert_closed
    end
  end

  test "goes back and forward through what he opened, with the form as he has it now" do
    on_orders do
      draft
      open_record "PED-0001"
      open_record "PED-0002"
      go_back
      assert_open "PED-0001"
      go_back
      assert_closed
      assert_draft
      find("#package-field_recado").set("outra coisa")
      find("#package-field_canal").select("“Mensagem”")
      go_forward
      assert_open "PED-0001"
      go_forward
      assert_open "PED-0002"
      assert_draft "outra coisa"
      assert_equal "mensagem", find("#package-field_canal").value
      until_answered { within(item("PED-0002")) { click_button "“Comecar”" } }
      go_back
      assert_open "PED-0001"
      go_back
      assert_closed
      assert_draft "outra coisa"
      execute_script("history.go(2)")
      assert_open "PED-0002"
      assert_selector "[data-record=PED-0002] .step-primary", text: "“Producao”"
      assert_draft "outra coisa"
    end
  end

  test "goes back while a refresh is under way, and refreshes while he goes back" do
    on_orders do
      draft
      open_record "PED-0002"
      Held.hold(:page)
      order "entrega" => day(1)
      Held.came!
      go_back
      assert_closed
      let_go
      assert_selector item("PED-0004")
      assert_closed
      assert_draft

      open_record "PED-0002"
      Held.hold(:frame)
      go_back
      Held.came!
      order "entrega" => day(2)
      # Chrome asks one address once at a time, so the refresh waits for the frame's answer.
      assert_selector "html[aria-busy]", wait: SETTLE_WAIT
      let_go
      assert_selector item("PED-0005")
      assert_closed
      assert_draft
    end
  end

  test "goes back while a press is on its way, which is done and said" do
    on_orders do
      draft
      open_record "PED-0002"
      Held.hold(:press)
      within(item("PED-0002")) { click_button "“Comecar”" }
      Held.came!
      go_back
      assert_closed
      let_go
      assert_selector "#toasts", text: "PED-0002 passou a", wait: SETTLE_WAIT
      assert_closed
      assert_draft
      assert_equal "producao", ExtensionRecord.find_by!(code: "PED-0002").state
    end
  end

  test "changes the page of the list while an answer is under way" do
    on_orders(52) do
      draft
      Held.hold(:page)
      order
      Held.came!
      within("[data-pager]") { click_link "Próxima" }
      assert_selector "[data-pager] [aria-current=page]", text: "Página 2 de 2"
      let_go
      assert_selector "[data-rows-count]", text: "53"
      assert_selector "[data-pager] [aria-current=page]", text: "Página 2 de 2"
      assert_equal "/pedidos_demo?pagina=2", address
      assert_draft
      go_back
      assert_selector "[data-pager] [aria-current=page]", text: "Página 1 de 2"
      assert_draft
    end
  end

  test "comes back from a page of the Core with the form as he left it" do
    on_orders do
      draft
      open_record "PED-0002"
      leave_for "Pessoas"
      go_back
      assert_open "PED-0002"
      assert_draft
      go_back
      assert_closed
      assert_draft
      go_forward
      assert_open "PED-0002"
      go_forward
      assert_selector "main h1", text: "Pessoas"
      assert_no_selector "[data-package-form]"
    end
  end

  test "keeps the form through the form of an open record: saved, given up, gone back from, refreshed" do
    on_orders do
      draft
      open_record "PED-0002"
      edit "9"
      until_refreshed { order "entrega" => day(1) }
      assert_equal "9", in_dialog { find_field("“Paes”").value }
      until_answered { in_dialog { find("button[type=submit]").click } }
      assert_open "PED-0002"
      assert_selector "[data-record=PED-0002] dd", text: "9"
      assert_draft

      edit "11"
      in_dialog { click_link "Cancelar" }
      assert_no_selector "dialog[open]"
      assert_open "PED-0002"
      assert_draft

      edit "12"
      go_back
      assert_no_selector "dialog[open]"
      assert_open "PED-0002"
      assert_selector "[data-record=PED-0002] dd", text: "9"
      assert_draft
    end
  end

  test "empties the form he sent, and keeps no draft of it on the way back" do
    on_orders do
      draft
      open_record "PED-0002"
      find("#package-field_cliente").set("Marina-demo")
      until_answered { within("[data-package-form]") { find("button[type=submit]").click } }
      assert_selector item("PED-0004")
      assert_open "PED-0002"
      assert_draft ""
      go_back
      assert_closed
      assert_draft ""
    end
  end

  test "empties the form he sent though he opened a record before its answer" do
    on_orders do
      draft
      find("#package-field_cliente").set("Marina-demo")
      Held.hold(:press)
      within("[data-package-form]") { find("button[type=submit]").click }
      Held.came!
      open_record "PED-0002"
      let_go
      assert_selector item("PED-0004"), wait: SETTLE_WAIT
      assert_open "PED-0002"
      assert_draft ""
      go_back
      assert_closed
      go_back
      assert_no_selector "[data-package-form]", wait: SETTLE_WAIT
    end
  end

  # Refused, saved, or never answered: he went on before he could know, and the page cannot either.
  test "keeps the form he sent and says that no answer came, when he goes to a page of the Core and back" do
    on_orders do
      each_answer do |broken:, records:, **sent|
        cut_off(broken:, **sent) { click_link "Pessoas", match: :first }
        assert_selector "main h1", text: "Pessoas", wait: SETTLE_WAIT
        # What the server says of it is heard there, and the copy the browser kept of this page is from before.
        broken || sent[:tarefa].present? ? Held.go : until_refreshed { Held.go }
        go_back
        assert_unanswered(**sent)
        assert_selector "[data-rows-count]", text: records, wait: SETTLE_WAIT
      end
    end
  end

  test "keeps the form he sent and says that no answer came, when he chooses another template before it" do
    on_orders(templates: { "resumo" => "{{ today }}", "outro" => "{{ today }}" }) do
      each_answer do |broken:, records:, **sent|
        cut_off(broken:, **sent) { find("a[href*='modelo=']:not([aria-current]), a[href='/pedidos_demo']:not([aria-current])", match: :first, text: /Resumo|Outro/).click }
        assert_unanswered(**sent)
        assert_page_settled
        Held.go
        assert_selector "[data-rows-count]", text: records, wait: SETTLE_WAIT
        assert_unanswered(**sent)
      end
    end
  end

  test "keeps the form he sent and says that no answer came, when he presses a move of a record before it" do
    on_orders(screens: PackageFixtures::LIST) do
      each_answer do |broken:, records:, **sent|
        cut_off(broken:, **sent) { find("[data-card] button", match: :first, text: "“Comecar”").click }
        assert_selector "#toasts", text: "passou a", wait: SETTLE_WAIT
        assert_unanswered(**sent)
        assert_page_settled
        Held.go
        assert_selector "[data-rows-count]", text: records, wait: SETTLE_WAIT
        assert_unanswered(**sent)
      end
    end
  end

  test "keeps the note with the form through a record, Voltar and Avançar, a refresh and the form of a record, and reads it out again on the way back" do
    on_orders do
      sent = { recado: "meio escrito", tarefa: "nada" }
      cut_off(**sent) { click_link "Pessoas", match: :first }
      assert_selector "main h1", text: "Pessoas", wait: SETTLE_WAIT
      Held.go
      execute_script(<<~JS)
        window.read = 0
        new MutationObserver((changes) => {
          for (const { target, addedNodes } of changes) if (target.matches("[data-package-form] [role=status]") && addedNodes.length) window.read++
        }).observe(document, { childList: true, subtree: true })
      JS
      go_back
      assert_unanswered(**sent)
      assert_page_settled
      assert_equal 1, evaluate_script("window.read")
      open_record "PED-0002"
      go_back
      assert_closed
      go_forward
      assert_open "PED-0002"
      until_refreshed { order "entrega" => day(1) }
      assert_unanswered(**sent)
      edit "9"
      assert_unanswered(visible: :all, **sent)
      in_dialog { click_link "Cancelar" }
      assert_no_selector "dialog[open]", wait: SETTLE_WAIT
      assert_open "PED-0002"
      assert_unanswered(**sent)
      assert_equal 1, evaluate_script("window.read")
    end
  end

  test "keeps the form of a record open when it is what he pressed before the answer to the page's own" do
    on_orders do
      open_record "PED-0002"
      cut_off(recado: "meio escrito") { edit "9" }
      Held.go
      assert_selector "[data-rows-count]", text: 4, visible: :all, wait: SETTLE_WAIT
      assert_page_settled
      assert_equal "9", in_dialog { find_field("“Paes”").value }
      assert_unanswered(recado: "meio escrito", visible: :all)
      until_answered { in_dialog { find("button[type=submit]").click } }
      assert_open "PED-0002"
      assert_selector "[data-record=PED-0002] dd", text: "9"
      assert_unanswered(recado: "meio escrito")
    end
  end

  test "takes the note away with an answer, refused or saved, and with what he empties" do
    on_orders do
      leave = -> { find("[data-card] button", match: :first, text: "“Comecar”").click }
      open_record "PED-0001"
      cut_off(recado: "um", tarefa: "nada", &leave)
      assert_unanswered(recado: "um", tarefa: "nada")
      Held.go
      assert_page_settled
      until_answered { within("[data-package-form]") { find("button[type=submit]").click } }
      assert_selector "dialog[open] [data-field=tarefa] [data-field-error]"
      assert_no_selector "[data-form-unanswered]", visible: :all
      in_dialog do
        find("#package-dialog-field_tarefa").set("")
        find("button[type=submit]").click
      end
      assert_no_selector "dialog[open]", wait: SETTLE_WAIT
      assert_selector "[data-rows-count]", text: 4, wait: SETTLE_WAIT
      assert_no_selector "[data-form-unanswered]", visible: :all

      go_unanswered(recado: "dois")
      click_button "Limpar o formulário"
      assert_no_selector "[data-form-unanswered]"
      assert_draft ""
      assert_equal "package-field_cliente", evaluate_script("document.activeElement.id")

      go_unanswered(recado: "três")
      find("#package-field_recado").set("")
      assert_selector "[data-form-unanswered]"
      find("#package-field_cliente").set("")
      assert_no_selector "[data-form-unanswered]"

      go_unanswered(recado: "quatro")
      until_answered { within("[data-package-form]") { find("button[type=submit]").click } }
      assert_selector "[data-rows-count]", text: 5, wait: SETTLE_WAIT
      assert_no_selector "[data-form-unanswered]"
      assert_draft ""
    end
  end

  test "leaves the search of another form that he goes on typing" do
    on_orders do
      draft
      # Each search he types gives up the one before it.
      execute_script(<<~JS)
        const query = document.querySelector("#jump-query")
        window.ended = []
        query.value = "pão"
        addEventListener("turbo:submit-end", ({ detail }) => document.documentElement.dataset.ended = window.ended.push(detail.success ?? "given up"))
        query.form.requestSubmit()
        query.form.requestSubmit()
      JS
      assert_selector "html[data-ended='2']", wait: SETTLE_WAIT
      assert_equal [ "given up", true ], evaluate_script("window.ended")
      assert_equal "pão", evaluate_script("document.querySelector('#jump-query').value")
    end
  end

  test "says nothing beside his form of a record's, which no answer came to" do
    on_orders do
      draft
      open_record "PED-0002"
      edit "9"
      go_offline
      execute_script('document.addEventListener("brain:unanswered", () => document.documentElement.dataset.lost = "yes", { once: true })')
      in_dialog { find("button[type=submit]").click }
      assert_selector "html[data-lost]", wait: SETTLE_WAIT
      go_online
      assert_no_selector "[data-form-unanswered]", visible: :all
      assert_equal "9", in_dialog { find_field("“Paes”").value }
    end
  end

  test "goes back and forward to an address with an anchor, or with a query spelled another way" do
    on_orders do
      [ "/pedidos_demo#inicio", "/pedidos_demo?x=a%20b" ].each do |from|
        visit from
        assert_page_settled
        draft
        open_record "PED-0002"
        steps = evaluate_script("history.length")
        go_back
        assert_no_selector "[data-record]", wait: SETTLE_WAIT
        assert_equal from, evaluate_script("location.pathname + location.search + location.hash")
        go_forward
        assert_open "PED-0002"
        assert_draft
        assert_equal steps, evaluate_script("history.length"), "a way back is no new step"
        assert_no_selector "#toasts [data-unanswered]"
      end
    end
  end

  test "brings a refused form back over the page as he had it, with the record open" do
    on_orders(templates: { "resumo" => "{{ today }}", "outro" => "{{ today }}" }) do
      click_link "“Outro”"
      assert_selector "a[aria-current=true]", text: "“Outro”", wait: SETTLE_WAIT
      assert_page_settled
      open_record "PED-0002"
      refuse
      in_dialog { assert_equal "meio escrito", find("#package-dialog-field_recado").value }
      # On Fechar, or on the dialog's box when it is long enough to scroll, which Chrome then counts as its first control.
      assert evaluate_script("document.activeElement.matches('dialog[open] a.btn-circle, dialog[open] .modal-box')"), "the focus lands at the top of the dialog"
      assert_open "PED-0002"
      assert_selector "a[aria-current=true]", text: "“Outro”", visible: :all
      in_dialog { click_link "Cancelar" }
      assert_no_selector "dialog[open]", wait: SETTLE_WAIT
      assert_open "PED-0002"
      assert_equal "/pedidos_demo/PED-0002?modelo=1", address
    end
  end

  test "keeps the page when Brain breaks or does not answer, says so, and tries again" do
    on_orders do
      draft
      open_record "PED-0002"
      { -> { Held.what = :broken } => -> { Held.what = nil }, -> { go_offline } => -> { go_online } }.each do |fail, mend|
        fail.call
        within(item("PED-0001")) { click_link "Abrir" }
        assert_selector "#toasts [data-unanswered]", count: 1
        assert_open "PED-0002"
        assert_draft
        go_back
        assert_selector "#toasts [data-unanswered]", count: 1
        assert_open "PED-0002"
        assert_draft
        mend.call
        open_record "PED-0001"
        assert_draft
        open_record "PED-0002"
        within("#toasts [data-unanswered]") { click_button "Fechar" }
      end
    end
  end

  test "draws a page of the Core, or another package's, as itself" do
    on_orders do
      draft
      open_record "PED-0002"
      other = <<~JS
        const body = document.body.cloneNode(true)
        body.querySelector("#package-rows").dataset.inPlacePageValue = "/outra_demo"
        body.querySelector("[data-package-form] form").setAttribute("action", "/outra_demo/create")
        const seen = { newBody: body, renderMethod: "replace", render() {} }, { render } = seen
        const event = new CustomEvent("turbo:before-render", { detail: seen, cancelable: true })
        document.dispatchEvent(event)
        return [ event.defaultPrevented, seen.render === render ]
      JS
      assert_equal [ false, true ], evaluate_script("(() => { #{other} })()")
      leave_for "Pessoas"
      assert_no_selector "[data-package-form], #package-rows"
    end
  end

  test "keeps the form of each of two windows, and shows in one what was done in the other" do
    on_orders do
      draft
      open_record "PED-0002"
      here = current_window
      there = open_new_window
      within_window(there) do
        visit "/pedidos_demo/PED-0002"
        draft "na outra janela"
        until_answered { within(item("PED-0002")) { click_button "“Comecar”" } }
        assert_draft "na outra janela"
      end
      switch_to_window here
      assert_selector "[data-record=PED-0002] .step-primary", text: "“Producao”", wait: SETTLE_WAIT
      assert_draft
    ensure
      there&.close
    end
  end

  private
    def on_orders(count = 3, screens: PackageFixtures::TIMELINE, templates: {})
      write_screens(screens:, templates:)
      with_packages do |registry|
        assert_empty registry.broken
        turn_on_package
        count.times { order "entrega" => day(-it) }
        visit "/pedidos_demo"
        assert_page_settled
        yield
        assert_no_selector "#package-rows[busy]", wait: SETTLE_WAIT
        assert_page_settled
      ensure
        Held.clear
      end
    end

    def order(given = {}) = acting_as(:owner) { add_order({ "cliente" => "Heitor-demo", **given }) }
    def day(from_today) = (Current.today + from_today).iso8601
    def item(code) = "[data-card=#{code}]"
    def address = evaluate_script("location.pathname + location.search")
    def top_of(code) = evaluate_script("document.querySelector(arguments[0]).getBoundingClientRect().top", item(code))

    def draft(text = "meio escrito") = find("#package-field_recado").set(text)
    def assert_draft(text = "meio escrito") = assert_equal(text, find("#package-field_recado").value)

    # The late answer, until the page has drawn it.
    def let_go
      Held.go
      assert_page_settled
      assert_no_selector "#package-rows[busy]", wait: SETTLE_WAIT
    end

    # Pressed when Turbo had asked for it already, as the pointer came over it: such an answer comes to the frame whatever he does next.
    # A pointer that rests where a page is drawn anew is over its link already, and has asked before the test holds anything.
    def press_once_asked(code, broken: false)
      find("main h1").hover
      page.server.wait_for_pending_requests
      Held.hold(:frame, broken:)
      link = find("#{item(code)} a.btn")
      link.hover
      Held.came!
      link.click
    end

    # Long enough for an answer the server has ended to be drawn, when what is looked for is that it was not.
    def drawn_by_now = evaluate_async_script("const done = arguments[0]; setTimeout(() => requestAnimationFrame(() => requestAnimationFrame(done)), 300)")

    def open_record(code)
      within(item(code)) { click_link "“Heitor-demo”" }
      assert_open code
    end

    def assert_open(code)
      assert_selector "#{item(code)}[aria-current=true] [data-record=#{code}]", wait: SETTLE_WAIT
      assert_selector "[data-record]", count: 1
      assert_current_path "/pedidos_demo/#{code}", ignore_query: true
    end

    def assert_closed
      assert_no_selector "[data-record]", wait: SETTLE_WAIT
      assert_current_path "/pedidos_demo"
    end

    # The three ways the answer he did not wait for may go, and how many records there are after each.
    def each_answer
      [ { tarefa: "nada", broken: false, records: 3 }, { tarefa: "", broken: false, records: 4 }, { tarefa: "", broken: true, records: 4 } ].each do |answer|
        yield(recado: "meio escrito", **answer)
        click_button "Limpar o formulário"
        assert_no_selector "[data-form-unanswered]"
      end
    end

    def write_form(recado:, tarefa: "")
      draft recado
      find("#package-field_cliente").set("Marina-demo")
      find("#package-field_tarefa").set(tarefa)
    end

    # The form sent, with its answer held while the block goes on to something else.
    def cut_off(broken: false, **sent)
      write_form(**sent)
      Held.hold(:press, broken:)
      within("[data-package-form]") { find("button[type=submit]").click }
      Held.came!
      yield
    end

    # Sent with nobody to answer it, which he waits for.
    def go_unanswered(**sent)
      write_form(**sent)
      go_offline
      within("[data-package-form]") { find("button[type=submit]").click }
      assert_unanswered(**sent)
      go_online
    end

    def assert_unanswered(recado:, tarefa: "", visible: true)
      assert_selector "[data-package-form] [role=status] [data-form-unanswered]", text: /a resposta não chegou.*pode já estar gravado.*antes de enviar de novo/, count: 1, wait: SETTLE_WAIT, visible: visible
      assert_equal [ recado, "Marina-demo", tarefa ], %w[ recado cliente tarefa ].map { find("#package-field_#{it}").value }
    end

    # Sent with a task that is no code.
    def refuse
      draft
      find("#package-field_cliente").set("Marina-demo")
      find("#package-field_tarefa").set("nada")
      until_answered { within("[data-package-form]") { find("button[type=submit]").click } }
      assert_selector "dialog[open] [data-field=tarefa] [data-field-error]"
    end

    # What opens a link in a tab of its own, held down.
    def tab_key = RUBY_PLATFORM.include?("darwin") ? :meta : :control

    def leave_for(name)
      within("nav", match: :first) { click_link name }
      assert_selector "main h1", text: name, wait: SETTLE_WAIT
    end

    def edit(breads)
      within("[data-record]") { click_link "Editar" }
      in_dialog { fill_in "“Paes”", with: breads }
    end

    def in_dialog(&) = within("dialog[open]", wait: SETTLE_WAIT, &)

    def go_offline = network(offline: true)

    # Chrome goes on failing requests for a moment after it is told that the network is back.
    def go_online
      network(offline: false)
      answered = using_wait_time(SETTLE_WAIT) { evaluate_async_script(<<~JS) }
        const done = arguments[0], until = Date.now() + 9000
        const ask = () => fetch("/up", { cache: "no-store" }).then((it) => done(it.ok), () => Date.now() < until ? setTimeout(ask, 50) : done(false))
        ask()
      JS
      assert answered, "the network did not come back"
    end

    def network(offline:)
      page.driver.browser.execute_cdp("Network.enable")
      page.driver.browser.execute_cdp("Network.emulateNetworkConditions", offline:, latency: 0, downloadThroughput: -1, uploadThroughput: -1)
    end
end
