require "test_helper"
require "support/phone_door"
require "support/package_fixtures"
require "support/phone_pages"
require "turbo/broadcastable/test_helper"

# What a page shows to a phone, and what History says of one (ADR-0035 items 9 and 10; P-21's pick A), through the real door.
class PhonePageTest < ActionDispatch::IntegrationTest
  include PhoneDoor, PhonePages, PackageFixtures, Turbo::Broadcastable::TestHelper

  setup do
    open_way
    @secret, @device = authorized
    in_person { @device.update!(name: "iPhone de demonstração") }
  end

  test "opens each page of Brain's that is a phone's, with no control the door refuses, and says where to do the others" do
    asked = every_page.flat_map { controls_of(it) }

    [ [ "GET", "/tarefas/TASK-0901/conclusao/nova" ], [ "POST", "/tarefas/TASK-0901/conclusao" ], [ "PATCH", "/tarefas/TASK-0901" ], [ "POST", "/tarefas" ],
      [ "POST", "/revisao/ASK-0901/resposta" ], [ "GET", "/pessoas" ] ].each { assert_includes asked, it }
  end

  test "reads the pages of a package, with none of its forms, its moves and its words for them" do
    { "a board" => SCREENS, "a timeline" => TIMELINE, "a list" => LIST }.each do |kind, screens|
      with_package(screens) do
        ExtensionRecord.delete_all
        assert_equal I18n.t("extension_pages.declarative.board.empty.computer"), page_of("/pedidos_demo").at_css("[data-next-step]").text.squish, kind
        code = in_person { add_order({ "canal" => "balcao", "entrega" => Current.today.iso8601 }).code }

        [ "/pedidos_demo", "/pedidos_demo/#{code}" ].each do |address|
          controls_of(address)
          page = page_of(address)
          assert_includes page.at_css("main").text, code, "#{kind}: #{address}"
          assert_empty page.css("[data-package-form], [draggable=true], [data-card-controls], [data-record-actions], [data-command^=package]").map(&:name), "#{kind}: #{address}"
        end

        sign_in
        get "/pedidos_demo"
        assert_select "[data-package-form]", 1, "the computer keeps it"
        get "/pedidos_demo/#{code}"
        assert_select "[data-record-actions] form"
      end
    end
  end

  test "keeps every control of the computer's page" do
    sign_in
    get "/tarefas/TASK-0901"

    assert_select "#activity"
    assert_select "nav a[href='/configuracoes']"
    assert_select "form[action='/configuracoes/aparencia/tema']"
    assert_select "[data-phone-refused]", 0
    get "/tarefas"
    assert_select "[data-move-url='/tarefas/TASK-0901/coluna']"
    get "/revisao/PROP-0901"
    assert_select "[data-command=review-accept]"
  end

  test "says where a proposal is decided, and answers a question right there" do
    box = page_of("/revisao/PROP-0901").at_css("[data-review-actions] [data-phone-refused]")
    assert_equal "Faça no computador #{I18n.t("phones.refused.why.proposal")} Lá, está em Revisão, esperando você.", box.text.squish
    assert_empty page_of("/revisao/PROP-0901").css("[data-gate-rule]"), "what Aceitar does, with no Aceitar"
    assert_empty page_of("/revisao/PROP-0901").css("[data-review-actions] form, [data-review-actions] button")
    assert page_of("/revisao/ASK-0901").at_css("form[action='/revisao/ASK-0901/resposta']")
  end

  test "offers no answer that lets an agent do more, checks the next one, and says where that one is" do
    question = acting_as(:system) { Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Bash", detail: "git status --short") ], run: runs(:resumed_agent)) }.sole
    assert question.grant_for(Question::ALLOW_ALWAYS)
    others = question.options - [ Question::ALLOW_ALWAYS ]

    item = page_of("/revisao?item=#{question.code}").at_css("[data-review-actions='#{question.code}']")
    assert_equal others, item.css("input[name=answer]").map { it["value"] }
    assert_equal others.first, item.at_css("input[name=answer][checked]")["value"]
    own = page_of("/revisao/#{question.code}")
    assert_equal [ *others, "free" ], own.css("li[data-option]").map { it["data-option"] }
    assert_equal [ "/revisao/#{question.code}/resposta" ], own.css("[data-question-card] form").map { it["action"] }.uniq - [ "/revisao/#{question.code}/descarte" ], "its answer resumes no agent from here"
    assert_equal others.size + 1, own.css("[data-question-card] form[action$='/resposta']").size
    [ item, own ].each { assert_equal I18n.t("reviews.actions.allow_at_computer"), it.at_css("[data-allow-at-computer]").text.squish }

    sign_in
    get "/revisao/#{question.code}"
    assert_select "li[data-option='#{Question::ALLOW_ALWAYS}']"
    assert_select "[data-allow-at-computer]", 0
  end

  test "names no control that is not there, and draws none that is off" do
    turn_on "focus", "opportunities", "opportunity_drive", "processes"
    { "/documentos" => /Trazer do computador|Links simbólicos|Marcar como visto é/, "/documentos/notas/nova" => /Trazer do computador/, "/documentos/SRC-0901?aba=original" => /\A\z/,
      "/foco" => /Planejar semana|[Rr]ecalcule/, "/portfolio/pastas" => /Crie, ou escolha/, "/portfolio/OPP-0092" => /Ligar documento/, "/portfolio/processos/PROC-0091" => /Ligar documento/ }.each do |address, words|
      main = page_of(address).at_css("main")
      assert_no_match(words, main.text.squish, address)
      assert_empty main.css("button[disabled], #drop-zone"), address
      get dev_session_path
      get address
      assert_match(words, Nokogiri::HTML(response.body).at_css("main").text.squish, "#{address} at the computer") unless words == /\A\z/
    end

    ActiveStorage::Blob.where(id: originals(:manual_forno).file.blob_id).update_all(key: "originais/saiu-da-pasta.md")
    [ "/documentos/SRC-0905?aba=original", "/documentos?aba=todos" ].each do |address|
      gone = page_of(address).at_css("main")
      assert_empty gone.css("button[disabled], [data-reveal]"), "the file is gone, and its two controls were the computer's"
      assert_equal I18n.t("documents.show.file_at_computer"), gone.at_css("[data-file-at-computer]").text.squish if address.include?("0905")
      get address
      assert_select "[data-reveal=missing]"
    end

    Focus::Plan.delete_all
    assert_match I18n.t("focus.page.no_plan.at_computer"), page_of("/foco").text.squish
    assert_match I18n.t("opportunity_drive.page.no_root.at_computer"), page_of("/portfolio/pastas").text.squish
  end

  test "offers a new person only where one can be added" do
    ask = ->(address) { Nokogiri::HTML(self.ask("GET", address).body) }
    assert_empty ask.("/formularios/opcoes/people?q=Fulana-demo").css("[data-create]")
    assert_equal [ "" ], ask.("/tarefas/nova").css("[data-combobox-create-url-value]").map { it["data-combobox-create-url-value"] }.uniq

    sign_in
    get "/formularios/opcoes/people?q=Fulana-demo"
    assert_select "[data-create='Fulana-demo']"
    get "/tarefas/nova"
    assert_select "[data-combobox-create-url-value='/pessoas.json']"
  end

  test "says why it is the computer's, in the refusal page as in the box" do
    page = Nokogiri::HTML(ask("GET", "/configuracoes/privacidade").body)
    assert_equal [ "Faça no computador", I18n.t("phones.refused.about"), I18n.t("phones.refused.why.page") ], page.css("main h1, main p").map { it.text.squish }.reject(&:empty?)
    assert_equal [ "/" ], page.css("main a").map { it["href"] }
    assert_equal I18n.t("phones.refused.home"), page.at_css("main a").text
    assert page.at_css("nav a[href='/tarefas']"), "with the menu of any other page"
    assert_equal "Faça no computador", page.title
  end

  test "refuses inside the frame that asked, with none of the page around it" do
    answer = ask("GET", "/configuracoes/privacidade", HTTP_TURBO_FRAME: "form")
    assert_match "Faça no computador", answer.body
    assert_empty Nokogiri::HTML5.fragment(answer.body).css("nav, header, main, #toasts").map(&:name)
    assert_no_match(/<html/, answer.body)
  end

  test "says each of two acts whose page had not come yet, and gives what waits to one page alone" do
    2.times { |n| ask("POST", "/tarefas/TASK-090#{n + 1}/descarte", params: { task: { reason: "já foi feito" } }) }
    said = toasts(page_of("/tarefas"))
    assert_equal [ true, true ], [ "TASK-0901", "TASK-0902" ].map { |code| said.any? { it.text.include?(code) } }
    assert_equal 2, said.map { it.at_css("form")["action"] }.uniq.size, "each its own Desfazer"
    assert_equal [ false, true ], said.map { it.at_css("form button").key?("data-hotkey") || it.at_css("form button")["data-controller"].to_s.include?("hotkey") }, "and the key is the last one's"
    assert_empty toasts(page_of("/tarefas"))

    Phone::Said.keep(@device, { "notice" => "Feito." })
    assert_equal [ { "notice" => "Feito." } ], 8.times.map { Thread.new { Phone::Said.take(@device) } }.flat_map(&:value)
  end

  test "says that it is done, with its Desfazer, once, to the phone that did it and to no other" do
    other, = authorized
    answer = ask("POST", "/tarefas/TASK-0901/descarte", params: { task: { reason: "já foi feito" } })
    assert_equal 303, answer.status
    assert_nil answer["set-cookie"], "nothing of it goes in a cookie"

    assert_empty toasts(page_of("/tarefas", cookie: other)), "another phone"
    ask("GET", "/tarefas", HTTP_X_SEC_PURPOSE: "prefetch")
    ask("GET", "/tarefas.json", HTTP_ACCEPT: "application/json")
    ask("GET", "/tarefas/TASK-0901/prazo", HTTP_TURBO_FRAME: "due")
    toast = toasts(page_of("/tarefas")).sole
    undo = toast.at_css("form")
    event = Event.where(action: "task_dropped").order(:id).last
    assert_equal "/eventos/#{event.id}/desfazer", undo["action"]
    assert_empty toasts(page_of("/tarefas")), "a second page"

    params = undo.css("input[name]").to_h { [ it["name"], it["value"] ] }
    assert_equal 303, ask("POST", undo["action"], params:).status
    assert_not_equal "descartada", Task.find_by!(code: "TASK-0901").status
    assert_equal 1, toasts(page_of("/tarefas")).size, "the undo says so too"
  end

  test "takes back from the phone what Brain did because of it too, which stays Brain's in the drawer" do
    proposal = acting_as(:agent) { Proposal.propose(kind: "fechar-acao", summary: "O forno chegou", target: "TASK-0902", prov: "observado", source: "conversa") }
    ask("POST", "/tarefas/TASK-0902/descarte", params: { task: { reason: "já foi feito" } })
    superseded = Event.where(presence: "system", code: proposal.code).order(:id).last
    assert_equal @device, superseded.device

    undo = toasts(page_of("/tarefas")).sole.at_css("form")
    assert undo, "the toast offers it"
    assert_equal 303, ask("POST", undo["action"], params: undo.css("input[name]").map { "#{CGI.escape(it["name"])}=#{CGI.escape(it["value"])}" }.join("&"), CONTENT_TYPE: "application/x-www-form-urlencoded").status
    assert_equal [ "aberta", "aberta" ], [ Task.find_by!(code: "TASK-0902").status, proposal.reload.status ]

    sign_in
    assert_not_includes who_in("/atividade"), "Sistema, pelo iPhone de demonstração"
  end

  test "does once a press that comes twice, by the token of its form, and asks Brain again for the same words pressed on another page" do
    before, ActionController::Base.allow_forgery_protection = ActionController::Base.allow_forgery_protection, true
    press = ->(page) { page.at_css("dialog form[action='/tarefas']").then { |form| { task: { title: "Ligar para o moinho" }, authenticity_token: form.at_css("[name=authenticity_token]")["value"] } } }
    first = press.(page_of("/tarefas/nova"))
    answers = 2.times.map { ask("POST", "/tarefas", params: first) }
    assert_equal [ [ 303 ], 1 ], [ answers.map(&:status).uniq, answers.map { it["location"] }.uniq.size ]
    assert_equal 1, Task.where(title: "Ligar para o moinho").count

    assert_nil ask("POST", "/tarefas", params: press.(page_of("/tarefas/nova")))["location"], "Brain asks whether it is the same task"
  ensure
    ActionController::Base.allow_forgery_protection = before
  end

  test "never says that a press is done while Brain is still at the first" do
    patience = Phone::Pressed::PATIENCE
    silence_warnings { Phone::Pressed.const_set(:PATIENCE, 0.1) }
    said = { task: { reason: "já foi feito" }, authenticity_token: "o-do-formulario" }
    entered, go = Concurrent::Event.new, Concurrent::Event.new
    first = Thread.new { Phone::Pressed.once(@device, Digest::SHA256.digest("/tarefas/TASK-0901/descarte?#{said.to_query}")) { entered.set && go.wait(10) && "/tarefas" } }
    entered.wait(5)

    answer = ask("POST", "/tarefas/TASK-0901/descarte", params: said)
    assert_equal [ 503, nil, "" ], [ answer.status, answer["location"], answer.body ]
    assert_not_equal "descartada", tasks(:forno).reload.status
    go.set
    first.join
    assert_equal "/tarefas", URI(ask("POST", "/tarefas/TASK-0901/descarte", params: said)["location"]).path
  ensure
    go&.set
    silence_warnings { Phone::Pressed.const_set(:PATIENCE, patience) }
  end

  test "asks him to put Brain on the home screen on the phone alone, with the steps of the phone he is on" do
    assert page_of("/").at_css("[data-phone-icon] a[href='/celular/icone']")
    assert_equal "iphone", page_of("/celular/icone").at_css("[data-icon-steps]")["data-icon-steps"]
    @device.update!(kind: "android")
    assert_equal "android", page_of("/celular/icone").at_css("[data-icon-steps]")["data-icon-steps"]
    assert_equal "iphone", page_of("/celular/icone?aparelho=iphone").at_css("[data-icon-steps]")["data-icon-steps"]
    assert_equal "android", page_of("/celular/icone?aparelho=outro").at_css("[data-icon-steps]")["data-icon-steps"]
    @device.update!(kind: "outro")
    assert_equal "iphone", page_of("/celular/icone").at_css("[data-icon-steps]")["data-icon-steps"]

    sign_in
    get "/"
    assert_select "[data-phone-icon], html[data-phone], [data-controller=phone]", 0
    get "/celular/icone"
    assert_response :not_found
  end

  test "forgets in a minute what no page asked for" do
    ask("POST", "/tarefas/TASK-0901/descarte", params: { task: { reason: "já foi feito" } })
    travel 61.seconds do
      assert_empty toasts(page_of("/tarefas"))
    end
  end

  test "names the phone in the drawer, on the record and in the timeline, after a new name and with no access too" do
    ask("POST", "/tarefas/TASK-0901/descarte", params: { task: { reason: "já foi feito" } })
    ask("POST", "/decisoes", params: { decision: { title: "Trocar a farinha", rationale: "A outra acabou" } })
    decision = Decision.order(:id).last
    assert_equal @device, decision.events.sole.device

    sign_in
    assert_equal [ "Você, pelo iPhone de demonstração" ], who_in("/atividade").uniq.grep(/pelo/)
    get "/tarefas/TASK-0901"
    assert_match "Você, pelo iPhone de demonstração, ", response.body
    get "/linha-do-tempo"
    assert_select "[data-item='#{decision.code}'] [data-phone]", text: "pelo iPhone de demonstração"
    assert_select "[data-phone]", 1
    get "/atividade/hoje"
    assert_response :success
    assert_select "[data-done-alone]", 0, "what he did from a phone is his, never the agent's alone"

    ask("POST", "/conquistas", params: { win: { title: "Primeira broa vendida" } })
    win = Win.order(:id).last
    in_person { win.revise(title: "Primeira broa de milho vendida") }
    get "/linha-do-tempo"
    assert_select "[data-item='#{win.code}'] [data-phone]", 1, "corrected at the computer, and still recorded from the phone"

    in_person { @device.update!(name: "Celular do balcão") && @device.take_away }
    assert_includes who_in("/atividade"), "Você, pelo Celular do balcão"
    get "/linha-do-tempo"
    assert_select "[data-phone]", text: "pelo Celular do balcão"
  end

  test "draws the computer's drawer whole when the act came from a phone" do
    sent = capture_turbo_stream_broadcasts(:owner_pages) { ask("POST", "/tarefas/TASK-0901/descarte", params: { task: { reason: "já foi feito" } }) }
    entry = sent.find { it["action"] == "prepend" }
    assert_match "Você, pelo iPhone de demonstração", entry.to_html

    here = in_person { Task.open(title: "Conferir a massa", list: "mine").tap { |task| task.revise({ title: "Conferir a massa do pão" }) } }
    his = here.events.order(:id).last
    ask("POST", "/tarefas/#{here.code}/descarte", params: { task: { reason: "já foi feito" } })
    sent = capture_turbo_stream_broadcasts(:owner_pages) { ask("POST", "/eventos/#{here.events.order(:id).last.id}/desfazer") }
    assert_match "/eventos/#{his.id}/desfazer", sent.find { it["target"] == "event_#{his.id}" }.to_html, "what he did at the computer has its Desfazer back there"
  end

  private
    def ask(verb, address, cookie: @secret, **options)
      path, query = address.split("?", 2)
      door(verb, path, cookie:, **{ QUERY_STRING: query }.compact, **options)
    end

    def page_of(address, **options)
      answer = ask("GET", address, **options)
      assert_equal 200, answer.status, address
      Nokogiri::HTML(answer.body)
    end

    def sign_in = get(dev_session_path)

    # The sample package with these pages, in the registry the phone's way is in.
    def with_package(screens)
      before = loaded_now
      write_screens(screens:, templates: { "resumo" => "{{ today }}" })
      Brain::Extensions::Declarative.root = @packages
      load_test_extension_registry { Brain::Extensions::Declarative.register(it) }
      turn_on_package
      yield
    ensure
      put_back(before)
    end

    def load_test_extension_registry
      Brain::Extensions.registry = Brain::Extensions::Registry.new.tap do |registry|
        Brain::Extensions::Loader.new(registry).then { |loader| [ Rails.root.join(Brain::Extensions::OFFICIAL), TestExtension::FIXTURES ].each { |root| loader.load(root) } }
        yield registry
      end
    end

    # What a page lets a phone ask for, once it is held to be a phone's page, or the refusal: never an error, never a control that is refused, and
    # nothing written to show it.
    def controls_of(address)
      answer = nil
      assert_no_difference(-> { Event.count }, address) { answer = ask("GET", address) }
      if Phone::Door.open_to("GET", address[/\A[^?]*/]) == :computer
        assert_equal 403, answer.status, address
        assert_includes answer.body, I18n.t("phones.refused.title"), address
        return []
      end

      assert_equal 200, answer.status, address
      page = Nokogiri::HTML(answer.body)
      assert_empty page.css("[data-jump-target], #activity, [data-action*='jump#open'], [data-action*='activity#open'], [data-action*='theme#']").map(&:name), address
      assert_no_match(/Configurações/, page.css("nav").text, address)
      assert_empty page.css("meta[name=brain-way-back]"), "#{address}: a phone, which never opens Configurações, keeps no address"
      controls_in(page).tap do |controls|
        assert_empty controls.reject { |verb, path| Phone::Door.open_to(verb, path).in?(%i[ anyone device ]) }, address
      end
    end

    def toasts(page) = page.css("#toasts > *")

    def who_in(address)
      get address
      css_select("[data-activity-who]").map { it.text.squish }
    end

    # What a page lets him ask for: each form, link and frame, with its verb and address.
    def controls_in(page)
      forms = page.css("form[action]").map { |form| [ (form.at_css("input[name=_method]")&.[]("value") || form["method"] || "get").upcase, form["action"] ] }
      links = page.css("a[href]").map { |link| [ (link["data-turbo-method"] || "get").upcase, link["href"] ] }
      frames = page.css("turbo-frame[src]").map { [ "GET", it["src"] ] }
      moves = page.css("[data-move-url]").map { [ "POST", it["data-move-url"] ] }
      (forms + links + frames + moves).filter_map { |verb, address| [ verb, address[/\A[^?#]*/] ] if address.start_with?("/") }.uniq
    end
end
