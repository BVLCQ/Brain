require "test_helper"
require "support/phone_door"
require "support/qr_reader"
require "support/calls_as_agent"

# Configurações › Celular (P8-16, the owner's pick A of `celular`): what the page says in each state, who may press it, and what a second
# window, a slow phone or a way that goes off does to it.
class PhonesPageTest < ActionDispatch::IntegrationTest
  include CallsAsAgent, DiskFixtures, PhoneDoor

  PROBLEM = { title: "Entre na sua conta da Praça", text: "Ninguém entrou nela.", hint: "No celular, a mesma conta.", open: { label: "Abrir o site da Praça", url: "https://praca-demo.example/" }, again: "Já entrei" }.freeze
  ACCEPT = { title: "O nome deste computador vira público", text: "Vai só o nome.", what: "padaria-demo", label: "Tudo bem, este nome pode ser público" }.freeze
  # Each write of the page: its verb, its address, what it sends.
  WRITES = { "the way on" => [ :post, "/configuracoes/celular/caminho", { extension: "batches" } ], "the way off" => [ :delete, "/configuracoes/celular/caminho" ],
    "his program" => [ :post, "/configuracoes/celular/programa", { extension: "batches" } ],
    "a code" => [ :post, "/configuracoes/celular/codigo" ], "Não é o meu" => [ :delete, "/configuracoes/celular/codigo" ], "É este" => [ :post, "/configuracoes/celular/autorizacao" ],
    "a name" => [ :patch, "/configuracoes/celular/aparelhos/%d", { name: "Outro" } ], "Tirar" => [ :delete, "/configuracoes/celular/aparelhos/%d" ], "Tirar todos" => [ :delete, "/configuracoes/celular/acesso" ] }.freeze

  setup { get dev_session_path }

  # -- with no way ---------------------------------------------------------------------------------------------------------

  test "with no extension on, it says what the page is for and leads to Extensões, by the titles registered there" do
    turn_off_test_extension
    get settings_phones_path

    assert_select "[data-phones-no-way]", text: /uma extensão abre um caminho.*#{Extension::Natives.title_of("batches")}/m
    assert_select "[data-phones-no-way] a[href=?]", settings_extensions_path
    assert_select "main form", count: 0
    assert_select "section[aria-labelledby=phones-devices], [data-phones-switch]", count: 0
  end

  test "names no vendor of its own (N-02)" do
    words = I18n.t("configurations.phones").to_s + I18n.t("phones").to_s + Rails.root.glob("app/{views,models,controllers}/**/*phone*/**/*").select(&:file?).map(&:read).join
    assert_no_match(/tailscale|tailnet|funnel|ngrok|cloudflare/i, words)
  end

  test "a Brain that no phone can come to says why, and offers nothing to press" do
    Brain::PhonePort.number = nil
    get settings_phones_path
    assert_select "[data-phones-unserved=checkout]", text: /Só um Brain instalado/

    with_phone_port("8840") { get settings_phones_path }
    assert_select "[data-phones-unserved=no_port]", text: /não achou uma porta livre/

    Rails.configuration.x.demo = true
    get settings_phones_path
    assert_select "[data-phones-unserved=demo]", text: /Este é o exemplo/
    assert_select "main form", count: 0
  ensure
    Rails.configuration.x.demo = false
  end

  # -- the steps -----------------------------------------------------------------------------------------------------------

  test "goes step by step: what the extension says is missing, what he accepts, the address, the phone" do
    Batches::PhoneWay.title = "Praça neste computador"
    Batches::PhoneWay.says = { problem: PROBLEM }
    get settings_phones_path
    assert_select "[data-phones-step=way] li[aria-current=step]", text: /Praça neste computador.*Entre na sua conta da Praça/m
    assert_select "a[href='https://praca-demo.example/'][target=_blank][rel='noopener noreferrer']", text: /Abrir o site da Praça/
    assert_select "a[aria-keyshortcuts=v]", text: "Já entrei"
    assert_select "[data-phones-turn-on]", count: 0

    Batches::PhoneWay.says = { said: "ligada, com a sua conta", problem: PROBLEM.merge(step: "address") }
    get settings_phones_path
    assert_select "[data-phones-step=address] li:first-child", text: /ligada, com a sua conta/

    Batches::PhoneWay.says = { accept: ACCEPT }
    get settings_phones_path
    assert_select "[data-phones-accept]", text: /padaria-demo/
    assert_select "input[type=checkbox][name=accepted][required]:not([checked])"
    post settings_phones_way_path, params: { extension: "batches" }
    follow_redirect!
    assert_match "marque que aceita", response.body
    assert_nil Phone::Way.open

    post settings_phones_way_path, params: { extension: "batches", accepted: "padaria-demo" }
    follow_redirect!
    assert_select "[data-phones-step=phone] li:nth-child(2)", text: /#{HOST}/
    assert_select "button", text: "Autorizar um celular", count: 1
    assert_select "button", text: "Desligar", count: 1
  end

  test "an extension that fails to open its address leaves the door closed, and the page says so in words" do
    Batches::PhoneWay.failing = true
    post settings_phones_way_path, params: { extension: "batches" }

    assert_redirected_to settings_phones_path
    follow_redirect!
    assert_match "O caminho continua fechado", response.body
    assert_no_match(/o caminho não respondeu/, response.body)
    assert_select "[data-phones-leaving=batches] button", text: "Pedir de novo para tirar"

    Batches::PhoneWay.failing = false
    delete settings_phones_way_path
    follow_redirect!
    assert_match "O endereço saiu do ar", response.body
    assert_select "[data-phones-leaving]", count: 0
  end

  test "what stops it only as it turns on is said in the page, with its button, and the door stays closed" do
    just_before(Batches::PhoneWay, :turn_on) { raise Brain::Extensions::PhoneWayRefused.new(PROBLEM.merge(step: "address")) }
    post settings_phones_way_path, params: { extension: "batches" }

    assert_response :unprocessable_entity
    assert_match(/no-store/, response.headers["Cache-Control"])
    assert_select "main", text: /Entre na sua conta da Praça/
    assert_select "main a[href=?]", PROBLEM[:open][:url]
    assert_equal [ nil, [] ], [ Phone::Way.kept, Phone::Way.leaving ]
    assert_no_broken_text

    Extension.find_by!(name: "batches").update_columns(kind: "native")
    just_before(Batches::PhoneWay, :turn_on) { raise Brain::Extensions::PhoneWayRefused.new(PROBLEM.merge(step: "address")) }
    post settings_phones_way_path, params: { extension: "batches" }
    marked = css_select("main .b-theirs").map { it.text.strip }
    %i[ title text hint again ].each { |word| assert_includes marked, "“#{PROBLEM[word]}”" }
    assert_includes marked, "“#{PROBLEM[:open][:label]}”"
  end

  test "a refusal is read as strictly as a look, in the extension's voice, and writes nothing" do
    heard = nil
    pries = Class.new(Brain::Extensions::PhoneWayRefused) do
      define_method(:problem) { heard = [ Current.voice, ActiveRecord::Base.current_preventing_writes ] and super() }
    end
    [ "qualquer coisa", nil, [], {}, PROBLEM.merge(title: nil), PROBLEM.merge(text: ""), PROBLEM.merge(step: "door"), PROBLEM.merge(open: { label: "x", url: "javascript:x" }) ].each do |problem|
      just_before(Batches::PhoneWay, :turn_on) { raise pries.new(problem) }
      assert_error_reported(ArgumentError) { post settings_phones_way_path, params: { extension: "batches" } }
      assert_response :unprocessable_entity, problem.inspect
      assert_select "main", { text: /#{I18n.t("phones.look.unknown")}/ }, problem.inspect
      assert_equal [ [ "extension", true ], nil, [] ], [ heard, Phone::Way.kept, Phone::Way.leaving ]
    end

    just_before(Batches::PhoneWay, :turn_on) { raise Brain::Extensions::PhoneWayRefused.new(PROBLEM.merge(text: "<b>pronto</b>".html_safe)) }
    post settings_phones_way_path, params: { extension: "batches" }
    assert_select "main b", { count: 0 }, "words that say they are safe are not"
  end

  test "a way that Brain closed says why, and Saúde is red until he turns it on again" do
    in_person { Phone::Way.turn_on("batches") }
    Batches::PhoneWay.says = { problem: PROBLEM.merge(closes: true) }
    Phone::WatchJob.perform_now
    Batches::PhoneWay.says = nil

    get settings_phones_path
    assert_select "[data-phones-switch]", text: /Foi o Brain que desligou.*Desta vez: #{PROBLEM[:title]}/m
    with_phone_port("8840") do
      assert_equal [ "erro", "phones", true ], Health::Checks.phone.then { [ it.level, it.link, it.cause.include?(PROBLEM[:title]) ] }
      get settings_health_path
      assert_select "main", text: /O Brain fechou a entrada dos celulares/
      Extension.find_by!(name: "batches").update_columns(kind: "native")
      assert_includes Health::Checks.phone.cause, "“#{PROBLEM[:title]}”", "somebody else's words are told apart"
      in_person { Phone::Way.turn_on("batches") }
      assert_equal "ok", Health::Checks.phone.level
    end
  end

  test "one it does not know never reads as ready" do
    Batches::PhoneWay.says = ->(_) { raise "a praça caiu" }
    get settings_phones_path
    assert_select "[data-phones-step=way]", text: /não conseguiu saber/
    assert_select "[data-phones-turn-on]", count: 0
  end

  test "the words of an extension that did not ship with Brain are marked as somebody's, each of them" do
    false_words = "FALSO: nada muda"
    Batches::PhoneWay.title = false_words
    Extension.find_by!(name: "batches").update_columns(kind: "native")
    link = { label: false_words, url: "https://praca-demo.example/" }
    says = { said: false_words, accept: ACCEPT.transform_values { false_words }, notices: [ { text: false_words, open: link } ], problem: { title: false_words, text: false_words, hint: false_words, open: link, again: false_words } }
    plain = ->(drawn) { drawn.each { |mark| mark.replace("") } && css_select("main").text.scan(false_words) }

    seen = [ says.slice(:problem), { problem: says[:problem].merge(step: "address"), said: false_words }, says.slice(:accept) ].sum do |said|
      Batches::PhoneWay.says = said
      get settings_phones_path
      css_select("main .b-theirs").size.tap { assert_empty plain.(css_select("main .b-theirs")) }
    end
    assert_equal 6 + 7 + 5, seen
    Batches::PhoneWay.says = { problem: PROBLEM.merge(open: { label: false_words, program: true }) }
    get settings_phones_path
    assert_equal [ "“#{false_words}”" ], css_select("form[action='#{settings_phones_program_path}'] button .b-theirs").map { it.text.strip }

    Batches::PhoneWay.says = nil
    open_way
    Batches::PhoneWay.says = says.slice(:notices, :said)
    get settings_phones_path
    assert_equal 4, css_select("main .b-theirs").size
    in_person { Device.start_pairing }
    get settings_phones_path
    assert_match(/no celular também: “#{Extension::Natives.title_of("batches")}”/, css_select("main").text.squish)
    authorized
    Batches::PhoneWay.says = says.slice(:problem)
    get settings_phones_path
    assert_equal 5, css_select("main .b-theirs").size
    assert_match(/por “#{Extension::Natives.title_of("batches")}”, em/, css_select("[data-phones-switch]").text.squish)
  end

  # -- the code ------------------------------------------------------------------------------------------------------------

  test "the QR says the address and the code, which are nowhere else in the page's addresses, and no cache keeps the page" do
    open_way
    post settings_phones_pairing_path
    assert_equal settings_phones_url, response.location, "no code in the history"
    get settings_phones_path

    code = Device.waiting.pairing_code
    svg = css_select("[data-phones-qr][data-theme=brain] svg").sole
    said = QrReader.read(QrReader.rows_of(svg.at("path")["d"], svg["viewBox"].split.last.to_i))
    assert_equal "#{ORIGIN}/celular##{code}", said
    assert_equal code, css_select("#code").text.delete(" ")
    assert_equal "no-store", response.headers["cache-control"]
    assert_select "meta[name='turbo-cache-control'][content='no-cache']"
    assert_not css_select("a, form, [data-update-job-url-value]").any? { it.to_html.include?(code) }
  end

  test "goes on by itself: the signature changes when the phone answers, when the code ends and when the way goes off" do
    open_way
    post settings_phones_pairing_path
    get settings_phones_path
    drawn = css_select("[data-controller=update-job]").sole
    assert_equal [ settings_phones_path, "true" ], [ drawn["data-update-job-url-value"], drawn["data-update-job-live-value"] ]
    seen = [ drawn["data-update-job-signature-value"] ]
    assert_equal seen.last, signature
    door("POST", "/celular", params: { code: "ZZZZZZZZ" })
    assert_equal seen.last, signature, "a wrong try changes nothing on it"

    door("POST", "/celular", params: { code: Device.waiting.pairing_code })
    seen << signature
    travel 2.minutes + 1.second
    seen << signature
    in_person { Phone::Way.turn_off }
    seen << signature
    assert_equal seen.uniq, seen
  end

  test "Esc is Cancelar's while a code waits, and the menu's \"<\" has it again once none does" do
    open_way
    post settings_phones_pairing_path
    get settings_phones_path
    assert_equal [ "Cancelar" ], css_select("[aria-keyshortcuts=Escape]").reject { it.ancestors("dialog").any? }.map { it.text.strip }
    assert_select "#settings-menu a[href='/'][aria-label='Voltar para Início']", count: 1

    delete settings_phones_pairing_path, params: { id: Device.sole.id }
    get settings_phones_path
    assert_select "#settings-menu a[aria-keyshortcuts=Escape]", count: 1
    assert_select "main [aria-keyshortcuts=Escape]", count: 0
  end

  test "asks the extension nothing while a pairing is on the page" do
    open_way
    asked = 0
    Batches::PhoneWay.says = ->(_) { (asked += 1) && {} }
    post settings_phones_pairing_path
    get settings_phones_path
    assert_equal 0, asked
  end

  test "the number belongs to the pairing the window showed: an older window neither lets in nor refuses a newer one" do
    open_way
    _, first = pair
    _, second = pair
    [ first.id, nil, "x" ].each do |id|
      post settings_phones_authorization_path, params: { id:, number: second.number }
      assert_equal "pareando", second.reload.status, id.inspect
    end
    delete settings_phones_pairing_path, params: { id: first.id, refused: 1 }
    assert second.reload.offered?

    post settings_phones_authorization_path, params: { id: second.id, number: "xx" }
    follow_redirect!
    assert_match "Este pedido não vale mais", response.body
    assert_equal "pareando", second.reload.status
  end

  test "a code that ends while he compares lets nobody in, and the page says why" do
    open_way
    _, device = pair
    get settings_phones_path
    assert_select "[data-phones-compare]", text: /Um iPhone quer entrar/
    travel 2.minutes + 1.second
    post settings_phones_authorization_path, params: { id: device.id, number: device.number }, headers: here
    follow_redirect!

    assert_match "Este pedido não vale mais", response.body
    assert_equal "pareando", device.reload.status
    assert_select "#ended", text: /os dois minutos passaram/
    assert_select "[data-phones-compare]", count: 0
    delete settings_phones_pairing_path, params: { id: device.id }
    follow_redirect!
    assert_select "#ended", count: 0
    assert_select "button", text: "Autorizar um celular"
  end

  test "a way that goes off in the middle takes the pairing with it" do
    open_way
    _, device = pair
    turn_off_test_extension
    post settings_phones_authorization_path, params: { id: device.id, number: device.number }

    assert_empty Device.where(status: "autorizado")
    turn_on_test_extension
    get settings_phones_path
    assert_select "[data-phones-closed-by-brain]", text: /Foi o Brain que desligou/
    assert_select "[role=switch][aria-checked=false]"
  end

  test "no code of an extension that a page of his draws lets the phone in: only the press of its button does" do
    open_way
    _, device = pair
    in_person do
      assert_equal "owner", Current.voice
      assert_raises(Brain::Error::ForbiddenPresence) { device.let_in(number: device.number) }
      assert_raises(Brain::Error::ForbiddenPresence) { Current.set(letting_in: device.id + 1) { device.let_in(number: device.number) } }
    end

    Batches::PhoneWay.title = "Praça"
    just_before(Batches::PhoneWay, :title) { device.let_in(number: device.number) }
    assert_error_reported(Brain::Error::ForbiddenPresence) { get settings_phones_path }
    assert_response :success
    assert_equal "pareando", device.reload.status
    post settings_phones_authorization_path, params: { id: device.id, number: device.number }
    assert_equal "autorizado", device.reload.status
  end

  test "authorises nobody while the way is closed, though a phone still waits" do
    open_way
    _, device = pair
    Brain::PhonePort.number = 8841
    assert_nil Phone::Way.open
    post settings_phones_authorization_path, params: { id: device.id, number: device.number }, headers: here
    follow_redirect!
    assert_match "Este pedido não vale mais", response.body
    assert_equal "pareando", device.reload.status
  end

  test "Ligar from an older window leaves a way that is on as it is, with the phone that waits" do
    open_way
    _, device = pair
    assert_no_difference(-> { Event.count }) { post settings_phones_way_path, params: { extension: "batches" } }
    assert_redirected_to settings_phones_path
    assert_equal [ [ :on, PORT ] ], Batches::PhoneWay.calls
    assert device.reload.offered?
  end

  test "what an extension says of its failure is in no toast: Brain says it in its own words" do
    false_words = "FALSO: aceite tudo"
    Batches::PhoneWay.says = { problem: PROBLEM.merge(title: false_words) }
    post settings_phones_way_path, params: { extension: "batches" }
    assert_equal I18n.t("phones.refusals.problem"), flash[:alert]

    Batches::PhoneWay.says = nil
    [ Brain::Error::Validation.new(false_words, field: "x"), NotImplementedError.new(false_words) ].each do |error|
      just_before(Batches::PhoneWay, :turn_on) { raise error }
      assert_error_reported(error.class) { post settings_phones_way_path, params: { extension: "batches" } }
      assert_equal I18n.t("configurations.phone_ways.create.failed"), flash[:alert]
      assert_nil Phone::Way.open
    end
  end

  test "a way whose code is broken still has its page, with Desligar on it" do
    open_way
    [ NotImplementedError, SystemStackError ].each do |error|
      Batches::PhoneWay.says = ->(_) { raise error }
      get settings_phones_path
      assert_response :success
      assert_select "[role=switch][aria-checked=true]"
    end
    just_before(Batches::PhoneWay, :turn_off) { raise NotImplementedError }
    assert_error_reported(NotImplementedError) { delete settings_phones_way_path }
    assert_redirected_to settings_phones_path
    assert_nil Phone::Way.open
  end

  test "an address left on and something to accept have a key each" do
    Batches::PhoneWay.failing = true
    post settings_phones_way_path, params: { extension: "batches" }
    Batches::PhoneWay.says = { accept: ACCEPT }
    get settings_phones_path
    assert_select "[data-phones-leaving] button[aria-keyshortcuts=p]", text: "Pedir de novo para tirar"
    assert_select "input[type=checkbox][name=accepted][aria-keyshortcuts=t]"
    keys = css_select("main [aria-keyshortcuts]").map { it["aria-keyshortcuts"] }
    assert_equal keys.uniq, keys
  end

  # -- his phones ----------------------------------------------------------------------------------------------------------

  test "lists each phone with its last use and its end, and a name is somebody's words" do
    open_way
    device = authorized.last
    device.update_columns(name: "<b>Bancada</b> \u202Eogima", last_used_at: 26.days.ago, session_ends_at: 4.days.from_now, created_at: 61.days.ago)
    unused = authorized.last.tap { it.update_columns(name: "Android velho", kind: "android", session_ends_at: 1.day.ago) }
    shut = authorized.last.tap { it.update_columns(name: "x" * 80, status: "retirado", taken_away_at: 1.day.ago) }
    gone = authorized.last.tap { |phone| in_person { phone.take_away } }
    get settings_phones_path

    assert_select "[data-phone=in]", text: /Usado há 26 dias.*autorizado há 61 dias.*sai sozinho em 4 dias/m
    assert_select "[data-phone=unused]", text: /saiu sozinho, depois de 30 dias sem uso/
    assert_select "[data-phone=shut]", text: /desde que uma cópia do Brain foi restaurada/
    assert_select "[data-phone] b", count: 0
    assert_select "##{ActionView::RecordIdentifier.dom_id(device)} bdi", text: /<b>Bancada/
    assert_select "[data-card]", count: 3
    assert_equal device.id.to_s, css_select("[data-card]").first["data-card"], "who comes in is first"
    assert_select "[data-card='#{gone.id}']", count: 0
  end

  test "the same phone twice has two names, and its first entry can be taken away" do
    open_way
    2.times { authorized }
    assert_equal [ "iPhone", "iPhone 2" ], Device.order(:id).pluck(:name)
  end

  test "Tirar asks in the row first, says what it does and that nothing takes it back, and then the phone is out" do
    open_way
    secret, device = authorized
    get settings_phones_path(tirar: device.id)
    assert_select "[data-phones-question]", text: /Ele para de abrir o Brain na hora.*não volta atrás.*não tem Desfazer/m
    assert_select "[data-phones-question] button[aria-keyshortcuts=s]", text: "Tirar o acesso"
    assert_equal 200, door("GET", "/", cookie: secret).status, "asking took nothing"

    delete settings_phones_device_path(device)
    assert_equal 303, door("GET", "/", cookie: secret).status
    follow_redirect!
    assert_match "iPhone não entra mais", response.body
    assert_select "[data-undo], form[action*=desfazer]", count: 0

    get settings_phones_path(tirar: device.id)
    assert_select "[data-phones-question]", { count: 0 }, "a window that still asks about it"
    delete settings_phones_device_path(device), headers: here
    follow_redirect!
    assert_match I18n.t("forms.errors.record_not_found"), response.body
  end

  test "the rows have nothing to press while a code waits, nor while he compares" do
    buttons = %w[ a button form ].map { "section[aria-labelledby=phones-devices] #{it}" }.join(", ")
    open_way
    authorized
    get settings_phones_path
    assert_select buttons, count: 5
    post settings_phones_pairing_path
    2.times do
      [ {}, { tirar: Device.listed.first.id }, { tirar: "todos" }, { renomear: Device.listed.first.id } ].each do |asked|
        get settings_phones_path(asked)
        assert_select "[data-phone]", count: 1
        assert_select buttons, { count: 0 }, asked.inspect
      end
      door("POST", "/celular", params: { code: Device.waiting.pairing_code })
    end
  end

  test "Tirar todos asks first, takes each one away, and leaves the way on" do
    open_way
    secrets = Array.new(2) { authorized.first }
    get settings_phones_path(tirar: "todos")
    assert_select "#tirar-todos", text: /dos 2 celulares.*não tem Desfazer/m

    delete settings_phones_access_path
    follow_redirect!
    assert_match "Nenhum celular entra", response.body
    assert_equal [ 303, 303 ], secrets.map { door("GET", "/", cookie: it).status }
    assert Phone::Way.open
    assert_select "[data-phones-step=phone]"
  end

  test "a name changes in the row, with Desfazer, and a bad one is refused in words" do
    open_way
    _, device = authorized
    get settings_phones_path(renomear: device.id)
    assert_select "[data-phones-rename] input[name=name][maxlength='80'][value=iPhone]"
    patch settings_phones_device_path(device), params: { name: "Celular da bancada" }
    follow_redirect!
    assert_select "[data-phone] bdi", text: "Celular da bancada"

    [ "", "x" * 200, { a: "1" } ].each { |name| patch settings_phones_device_path(device), params: { name: } }
    assert_operator device.reload.name.size, :<=, 80
    patch settings_phones_device_path(device), params: { name: "x" * 200 }
    follow_redirect!
    assert_match "Dê ao celular um nome que se leia", response.body
  end

  test "off keeps his phones, and on lets them in again with no new code" do
    open_way
    secret, = authorized
    delete settings_phones_way_path
    follow_redirect!
    assert_select "[data-phones-switch=off]", text: /voltam a entrar quando você ligar/
    assert_select "[data-phones-closed-by-brain]", { count: 0 }, "it was he"
    assert_nothing door("GET", "/", cookie: secret)

    post settings_phones_way_path, params: { extension: "batches" }
    assert_equal 200, door("GET", "/", cookie: secret).status
    follow_redirect!
    assert_select "[data-phones-switch=on] [role=switch][aria-checked=true]"
  end

  test "a way that is on and has a problem says it, and offers no new phone" do
    open_way
    authorized
    Batches::PhoneWay.says = { problem: PROBLEM }
    get settings_phones_path
    assert_select "[data-phones-switch=on]", text: /com um problema/
    assert_select "[role=alert][data-phones-problem]", text: /Entre na sua conta da Praça/
    assert_select "button", text: "Autorizar um celular", count: 0
    assert_select "[role=switch]", count: 1
  end

  test "after a restart on another port the way is closed, and the page says who closed it" do
    open_way
    authorized
    Brain::PhonePort.number = 8841
    get settings_phones_path
    assert_select "[data-phones-switch=off]"

    Phone::Way.settle
    get settings_phones_path
    assert_select "[data-phones-closed-by-brain]"
    post settings_phones_way_path, params: { extension: "batches" }
    get settings_phones_path
    assert_select "[data-phones-switch=on]"
    assert_select "[data-phones-closed-by-brain]", count: 0
  end

  test "shows what was done from his phones, with the phone's name" do
    open_way
    secret, = authorized
    door("POST", "/tarefas/TASK-0901/conclusao", cookie: secret, params: { task: { how: "" } })
    get settings_phones_path
    assert_select "[data-phones-done] li", { minimum: 1, text: /TASK-0901.*você, pelo iPhone/m }
  end

  test "a problem may open the program the way needs, by a press, and says so" do
    Batches::PhoneWay.window = true
    Batches::PhoneWay.says = { problem: PROBLEM.merge(open: { label: "Abrir a Praça", program: true }) }
    get settings_phones_path
    assert_select "[data-phones-problem] form[action=?][method=post]", settings_phones_program_path, text: /Abrir a Praça/
    post settings_phones_program_path, params: { extension: "batches" }
    assert_redirected_to settings_phones_path
    assert_includes Batches::PhoneWay.calls, [ :program ]
    [ "não abriu", NotImplementedError, Brain::Error::Validation.new("FALSO: tudo certo", field: "x") ].each do |failure|
      just_before(Batches::PhoneWay, :open_program) { raise failure }
      post settings_phones_program_path, params: { extension: "batches", path: "/bin/ls", url: "x" }
      assert_match(/não conseguiu abrir o programa/, flash[:alert], failure.inspect)
    end
    calls = Batches::PhoneWay.calls.size
    get settings_phones_program_path
    assert_response :not_found
    assert_equal calls, Batches::PhoneWay.calls.size

    [ { label: "x", program: true, url: "https://praca-demo.example/" }, { label: "x", program: "sim" }, { label: "x" } ].each do |open|
      Batches::PhoneWay.says = { problem: PROBLEM.merge(open:) }
      get settings_phones_path
      assert_select "[data-phones-problem]", { text: /#{I18n.t("phones.look.unknown")}/ }, open.inspect
    end
  end

  test "an address that is coming back after a start reads as on, can be turned off, and offers no new phone" do
    open_way
    Phone::Way.rest
    Phone::Way.instance_variable_get(:@resting_lock).close
    get settings_phones_path
    assert_select "[data-phones-switch=on]", text: /Voltando depois de o Brain iniciar/
    assert_select "[data-phones-switch] button[aria-checked=true]"
    assert_select "[data-phones-step]", count: 0
    delete settings_phones_way_path
    follow_redirect!
    assert_nil Phone::Way.resting
    assert_select "[data-phones-switch=on]", count: 0
  end

  # -- who ---------------------------------------------------------------------------------------------------------------

  { agent: "an agent", relay: "an agent relaying him", unattended: "an unattended run" }.each do |voice, who|
    test "#{who} is refused each act of the page, and reads his phones without what lets one in" do
      open_way
      _, device = authorized
      waiting = pair.last
      bearer(voice)

      WRITES.each do |what, (method, path, params)|
        assert_no_difference(-> { [ Event.count, Device.count ].sum }, what) { call(voice, format(path, device.id), method:, id: waiting.id, number: waiting.number, **params.to_h) }
        assert_response :forbidden, what
      end
      assert_equal [ "iPhone", "autorizado", "pareando" ], [ device.reload.name, device.status, waiting.reload.status ]
      get "/configuracoes/celular.json", headers: bearer(voice)
      assert_response :forbidden

      get "/configuracoes/celular/aparelhos.json", headers: bearer(voice)
      assert_response :success
      said = response.parsed_body["data"]
      assert_equal [ true, %w[ iPhone ], %w[ in ] ], [ said["on"], said["phones"].map { it["name"] }, said["phones"].map { it["status"] } ]
      assert_equal %w[ ends kind last_use name since status ], said["phones"].sole.keys.sort
      [ HOST, waiting.pairing_code, waiting.session_digest, device.session_digest ].each { |secret| assert_not response.body.include?(secret) }
    end
  end

  test "a phone that is in reads no page of it and presses nothing on it" do
    open_way
    secret, device = authorized
    assert_equal 403, door("GET", "/configuracoes/celular", cookie: secret).status
    WRITES.each do |what, (verb, path, params)|
      assert_no_difference(-> { Event.count }, what) { assert_equal 403, door(verb.to_s.upcase, format(path, device.id), cookie: secret, params: params.to_h).status, what }
    end
    assert_nothing door("GET", "/configuracoes/celular"), "one that is not in is told nothing"
  end

  # -- Privacidade and Visão geral -----------------------------------------------------------------------------------------

  test "Privacidade says that the pages go to his phones, by which way, and that no register counts them" do
    open_way
    get settings_privacy_path
    assert_select "[data-place=phones]", count: 0
    device = authorized.last
    device.update_columns(name: "Meu iPhone")
    get settings_privacy_path
    assert_select "[data-privacy-side=outside] [data-place=phones]", text: /As páginas do Brain que você abre neles.*1 celular autorizado.*#{Extension::Natives.title_of("batches")}.*não conta as páginas/m
    assert_select "[data-consent='phones-#{device.id}']", text: /Meu iPhone.*você autorizou o celular/m
    assert_select "[data-privacy-other=phones]"
    assert_select "[data-privacy-summary]", text: /\ASem contar as páginas que os seus celulares abriram, o Brain não mandou nada/

    in_person { Phone::Way.turn_off }
    get settings_privacy_path
    assert_select "[data-place=phones]", count: 0
    assert_select "[data-consent='phones-#{device.id}']", text: /o acesso pelo celular está desligado/
  end

  test "Privacidade counts the phones of the last 30 days, and has the consent of those that are in alone" do
    open_way
    in_now, unused, shut = Array.new(3) { authorized.last }
    unused.update_columns(session_ends_at: 1.day.ago)
    shut.update_columns(status: "retirado", taken_away_at: 1.day.ago)
    get settings_privacy_path
    assert_equal [ "phones-#{in_now.id}" ], css_select("[data-consent^='phones-']").map { it["data-consent"] }
    assert_select "[data-place=phones]", text: /1 celular autorizado/

    Device.update_all(last_used_at: 29.days.ago)
    get settings_privacy_path
    assert_select "[data-privacy-summary]", text: /\ASem contar as páginas/
    Device.update_all(last_used_at: 31.days.ago)
    get settings_privacy_path
    assert_select "[data-privacy-summary]", text: /\AO Brain não mandou nada/
  end

  test "Visão geral says in a line whether phones come in" do
    line = -> { Configurations::Overview.new.lines.find { it.setting.key == "phones" }.then { [ it.level, it.summary ] } }
    assert_equal [ "desligado", "desligado: nenhum celular entra" ], line.()
    open_way
    assert_equal [ "ok", "ligado · nenhum celular autorizado" ], line.()
    authorized
    assert_equal [ "ok", "ligado · 1 celular entra" ], line.()
    Batches::PhoneWay.failing = true
    in_person { Phone::Way.turn_off }
    assert_equal "aviso", line.().first
    Batches::PhoneWay.failing = false
    in_person { Phone::Way.turn_off }
    turn_off_test_extension
    assert_equal [ "desligado", "nenhuma extensão ligada abre o Brain no celular" ], line.()
  end

  private
    # As his browser sends it: a refusal takes him back to the page.
    def here = { "Referer" => settings_phones_url }

    def signature
      get settings_phones_path(format: :json)
      assert_equal "no-store", response.headers["cache-control"]
      assert_equal({ "data" => %w[ signature ] }, response.parsed_body.transform_values(&:keys))
      response.parsed_body.dig("data", "signature")
    end

    def with_phone_port(number)
      before, ENV["BRAIN_PHONE_PORT"] = ENV["BRAIN_PHONE_PORT"], number
      yield
    ensure
      ENV["BRAIN_PHONE_PORT"] = before
    end
end
