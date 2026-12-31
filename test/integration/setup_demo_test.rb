require "test_helper"
require_relative "../support/demo_stand_in"

# Ver a demo on Boas-vindas, the way into the demo, and what the demo says of itself on its own pages (P-17, P8-04l). The system
# test opens a real one.
class SetupDemoTest < ActionDispatch::IntegrationTest
  include DemoStandIn, DiskFixtures

  setup { get dev_session_path }

  # What each state says, and the ways on it has: each button's words, address, verb and key.
  OPEN = [ "/configuracao/ver-a-demo", "post", "c" ].freeze
  CLOSE = [ "/configuracao/ver-a-demo", "delete", "x" ].freeze
  STANDINGS = {
    "preparing" => [ { state: "preparing", step: "content" }, /colocando os dados da padaria \(3 de 4\)/, { "Cancelar" => CLOSE } ],
    "ready" => [ { state: "ready", port: 20_123, ends_at: Time.utc(2100, 1, 2, 15, 30).to_i }, /vive até sáb 02\/01, \d\d:30 e depois se apaga sozinha/,
      { "Abrir a demo" => [ "/configuracao/ver-a-demo/entrada", "post", "c" ], "Fechar e apagar" => CLOSE } ],
    "failed" => [ { state: "failed", step: "database" }, /parou ao criar o banco de dados dela\. Nada mudou/, { "Tentar de novo" => OPEN, "Apagar o que sobrou" => CLOSE } ],
    "ended" => [ { state: "ready", port: 20_123, ends_at: 1 }, /parou sozinha e não dá mais para entrar/, { "Abrir outra" => OPEN, "Apagar o que sobrou" => CLOSE } ]
  }.freeze

  test "says where the demo stands, with a way on, in every state" do
    STANDINGS.each do |state, (said, words, buttons)|
      demo_says(**said)
      let_go if state.in?(%w[ failed ended ])
      get "/configuracao/inicio"

      assert_select "[data-demo=#{state}] #demo-standing[role=status]", text: words
      shown = css_select("[data-demo] form").to_h do |form|
        button = form.at("button")
        [ button.text.squish, [ form["action"], form.at("input[name=_method]")&.[]("value") || form["method"], button["aria-keyshortcuts"] ] ]
      end
      assert_equal buttons, shown, state
      assert_select "[data-demo] a", { count: 0 }, "#{state}: Escolher is for when there is none"
      assert_select "main footer a[href='/configuracao/voce']", { text: "Continuar" }, "#{state}: his own setup goes on"
      get setup_demo_path(format: :json)
      signature = response.parsed_body.dig("data", "signature")
      get "/configuracao/inicio"
      assert_select "[data-demo][data-controller=update-job][data-update-job-signature-value='#{signature}'][data-update-job-url-value='#{setup_demo_path(format: :json)}']"
      let_go
      demo_folders.each(&:delete)
    end
  end

  test "tells every step it may be at, and every one it may fail on" do
    [ nil, *Brain::Demo::Supervisor::STEPS.keys, "server" ].each do |step|
      folder = demo_says(**(step ? { state: "preparing", step: } : {}))
      get "/configuracao/inicio"
      going = css_select("#demo-standing").text
      let_go
      get "/configuracao/inicio"
      stopped = css_select("[data-demo=failed] #demo-standing").text

      assert_match(/\d de 4|Começando/, going, step.to_s)
      assert_match(/não abriu: parou/, stopped, step.to_s)
      assert_no_match(/translation|em breve/i, going + stopped)
      folder.delete
    end
  end

  test "opens one by Escolher and Continuar, and shows it" do
    get "/configuracao/inicio"
    assert_select "[data-beginning=ver-a-demo] a[href='/configuracao/inicio?caminho=ver-a-demo'][aria-keyshortcuts=c]", text: "Escolher"
    assert_select "[data-demo]", count: 0
    get "/configuracao/inicio?caminho=ver-a-demo"
    assert_empty @spawned, "choosing changes nothing"
    assert_select "[data-beginning] a[aria-current=true]", count: 1, text: "Escolhido"
    assert_select "main footer form[action='/configuracao/ver-a-demo'] button[aria-keyshortcuts^=Meta]", text: "Continuar"

    2.times { post setup_demo_path }
    assert_redirected_to "/configuracao/inicio"
    assert_equal [ "supervise" ], @spawned, "two presses, one demo"
    follow_redirect!
    assert_select "[data-demo=preparing]"
    get "/configuracao/inicio?caminho=ver-a-demo"
    assert_select "main footer a", { text: "Continuar" }, "one that is there is not opened again by Continuar"
  end

  test "is his to open before Brain knows who he is" do
    Person.where(owner: true).update_all(owner: false)
    post setup_demo_path

    assert_equal [ "supervise" ], @spawned
  end

  test "lets no agent open, watch, enter or close one, not even one that relays the owner, nor a run with nobody there" do
    folder = demo_ready
    reset!
    %w[ agent agent_relaying_owner unattended ].each do |presence|
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write ], presence: }) do
        [ [ :get, setup_demo_path ], [ :post, setup_demo_path ], [ :post, setup_demo_entry_path ], [ :delete, setup_demo_path ] ].each do |verb, path|
          process verb, path, headers: { "Authorization" => "Bearer t", "Accept" => "application/json" }
          assert_includes 400..499, response.status, "#{presence} #{verb} #{path}"
        end
      end
    end

    assert_equal [ "supervise" ], @spawned, "the one the test made"
    assert_not folder.data.join("launch-code").exist?
    assert_not folder.asked_to_close?
  end

  test "says why there is no demo to open, and goes on without it" do
    Demo.availability = -> { false }
    get "/configuracao/inicio?caminho=ver-a-demo"
    assert_select "[data-demo=unavailable] #demo-standing", text: I18n.t("demo.refusals.unavailable")
    assert_select "[data-demo] a, [data-demo] button", count: 0
    assert_select "[data-demo][data-controller]", count: 0
    assert_select "[data-beginning=novo] a[aria-current=true]"
    assert_select "main footer a[href='/configuracao/voce']", text: "Continuar"

    post setup_demo_path, headers: { "Referer" => "http://127.0.0.1/configuracao/inicio" }
    assert_redirected_to "/configuracao/inicio"
    assert_equal I18n.t("demo.refusals.unavailable"), flash[:alert]

    left = left_folder
    get "/configuracao/inicio"
    assert_select "[data-demo=failed] button", { count: 1, text: "Apagar o que sobrou" }, left.path.to_s
  end

  test "says there is no room to begin, back on the card, which still offers it" do
    chosen = "/configuracao/inicio?caminho=ver-a-demo"
    just_before(File, :lstat) { raise Errno::ENOSPC }
    post setup_demo_path, headers: { "Referer" => "http://127.0.0.1#{chosen}" }
    assert_redirected_to chosen
    follow_redirect!
    assert_select "#toasts .alert-error", text: /Veja se há espaço no disco e tente de novo/
    assert_select "main footer form[action='/configuracao/ver-a-demo']"

    # The folder was made, and the program could not start: what is left is told, and gone at the next try.
    Demo.spawner = ->(*, **) { raise Errno::ENOSPC }
    post setup_demo_path, headers: { "Referer" => "http://127.0.0.1#{chosen}" }
    assert_match(/Veja se há espaço/, flash[:alert])
    follow_redirect!
    assert_select "[data-demo=failed] button", text: "Tentar de novo"
  end

  test "goes into the demo by a page that moves on by itself, in a tab of its own, with a pass kept nowhere" do
    folder = demo_ready
    get "/configuracao/inicio"
    assert_select "form[action='/configuracao/ver-a-demo/entrada'][target=_blank][rel=noopener][data-turbo=false]"

    log = logged { post setup_demo_entry_path, headers: { "Host" => "localhost:3999" } }
    pass = folder.data.join("launch-code").read
    assert_response :success
    assert_select "meta[http-equiv=refresh][content='0;url=http://localhost:20123/session/new?code=#{pass}']"
    assert_equal [ "no-store", "no-referrer" ], response.headers.values_at("cache-control", "referrer-policy")
    assert_nil response.headers["location"], "the page's policy stops a form that is sent on to another port"
    assert_match(/form-action 'self'/, response.headers["content-security-policy"])
    assert_includes log, "entrada"
    assert_not_includes log, pass

    post setup_demo_entry_path, headers: { "Host" => "localhost:3999" }
    assert_select "meta[content$='#{pass}']", { count: 1 }, "a second press before the first tab is in takes nothing from it"
    folder.data.join("launch-code").delete
    post setup_demo_entry_path
    assert_select "meta[http-equiv=refresh]"
    assert_select "meta[content$='#{pass}']", { count: 0 }, "one that was used is used"
  end

  test "answers the way in and the demo's last page as pages, whatever is asked for" do
    [ "*/*", "application/json" ].each do |accept|
      demo_ready
      post setup_demo_entry_path, headers: { "Accept" => accept }
      assert_select "meta[http-equiv=refresh]", { count: 1 }, accept

      inside_the_demo
      delete setup_demo_path, headers: { "Accept" => accept }
      assert_select "h1", { text: "A demonstração fechou" }, accept
      Rails.configuration.x.demo = false
      @health_machine.data_dir = @owner
      let_go
      demo_folders.each(&:delete)
    end
  end

  test "says so in the new tab when the demo is gone, or not ready yet" do
    [ -> { }, -> { demo_says }, -> { demo_ready && let_go } ].each do |before|
      before.call
      post setup_demo_entry_path

      assert_redirected_to "/configuracao/inicio"
      assert_equal I18n.t("setup.demo_entries.create.gone"), flash[:alert]
    end
  end

  test "closes it from the card, once or twice, and offers it again when it is gone" do
    folder = demo_ready
    2.times { delete setup_demo_path }
    assert_redirected_to "/configuracao/inicio"
    assert folder.asked_to_close?
    follow_redirect!
    assert_select "[data-demo=closing] #demo-standing", text: /Fechando e apagando/
    assert_select "[data-demo] a, [data-demo] button", count: 0

    let_go
    folder.delete
    delete setup_demo_path
    assert_redirected_to "/configuracao/inicio"
    get setup_demo_path(format: :json)
    assert_equal "none", response.parsed_body.dig("data", "signature")
    get "/configuracao/inicio"
    assert_select "[data-beginning=ver-a-demo] a", text: "Escolher"
  end

  test "says on every page of the demo that it is one and until when, and closes it from there" do
    folder = inside_the_demo
    until_when = Current.zone.at(folder.status["ends_at"]).strftime("%H:%M")

    pages = RoutePages.all
    assert_operator pages.size, :>=, 40
    pages.each do |path|
      get path
      assert_select "[data-demo-band]", { count: 1, text: /Esta é a demonstração\. Nada aqui é seu\..*#{until_when}/m }, path
      assert_select "[data-demo-band] form[action='/configuracao/ver-a-demo'][data-turbo=false] button:not([aria-keyshortcuts])", { count: 1, text: "Apagar agora" }, path
      assert_select "[data-demo-band] details:not([open]) > summary", { count: 1, text: "Fechar e apagar" }, "#{path}: it asks once"
      assert_select "head title", { count: 1, text: /\ADemonstração · ./ }, "#{path}: beside his own Brain's tab, it says which one it is"
      assert_select "link[rel=manifest]", { count: 0 }, "#{path}: an app installed from the demo would outlive it"
    end

    delete setup_demo_path
    assert_response :success
    assert_select "h1", text: "A demonstração fechou"
    assert_select "[data-demo-band] button", count: 0
    assert folder.asked_to_close?
  end

  # Just before midnight too: the end is then another day's, said with its day and a comma of its own.
  { [ 12, 0 ] => "13:00", [ 23, 30 ] => "ter 15/12, 00:30" }.each do |from, ends|
    test "says of a draft's preview that it ends with his Brain too, on the card and inside, and of no other demo, at #{from.first}h" do
      travel_to Current.zone.local(2026, 12, 14, *from)
      demo_ready
      get "/configuracao/inicio"
      assert_select "#demo-standing", text: /até o seu Brain parar/, count: 0

      folder = demo_ready
      folder.package.join("pedidos_demo").mkpath
      get "/configuracao/inicio"
      assert_select "#demo-standing", text: /com a extensão da prévia ligada\. Ela vive até #{ends}, ou até o seu Brain parar, e depois se apaga sozinha/
      inside_the_demo(folder)
      get "/"
      assert_select "[data-demo-band]", text: /Ela vive até #{ends}, ou até o seu Brain parar, e depois se apaga/

      command, lock = Brain::Demo::Folder.create(base: @base, key: Brain::Demo::Folder::COMMAND)
      @locks << lock
      command.data.mkpath
      command.package.join("pedidos_demo").mkpath
      command.say(state: "ready", port: 20_124, ends_at: 1.hour.from_now.to_i)
      inside_the_demo(command)
      get "/"
      assert_select "[data-demo-band]", text: /Ela vive até #{ends} e depois se apaga/
    end
  end

  test "has no demo to open inside the demo, nor an app to install" do
    inside_the_demo
    get "/configuracao/inicio?caminho=ver-a-demo"
    assert_select "[data-beginning]", count: 1
    assert_select "main footer a[href='/configuracao/voce']"
    [ "/configuracao/app", "/configuracoes/aparencia?aba=app" ].each do |path|
      get path
      assert_select "[data-not-in-the-demo]", { count: 1 }, path
      assert_select "#install-app", { count: 0 }, path
    end

    [ setup_demo_path, setup_demo_entry_path ].each do |path|
      post path, headers: { "Referer" => "http://127.0.0.1/configuracao/inicio" }
      assert_redirected_to "/configuracao/inicio", path
      assert flash[:alert].present?, path
    end
    assert_equal [ "supervise" ], @spawned, "the one the test made"
  end

  test "asks for the way in through his own Brain when a tab of the demo is not signed in" do
    folder = inside_the_demo
    reset!
    get "/"
    assert_response :unauthorized
    assert_select "h1", text: "Entre pela Configuração do seu Brain"
    assert_select "[data-demo-band]", count: 1
    assert_select "[data-demo-band] button", count: 0
    delete setup_demo_path
    assert_response :unauthorized
    assert_not folder.asked_to_close?
  end

  test "keeps him in when he enters again, with the forms of the demo's other tabs still good" do
    folder = inside_the_demo
    before, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], folder.data.to_s
    reset!
    get new_session_path(code: pass = LaunchCode.mint)
    assert_redirected_to "/"
    get tasks_path
    session_id = session["session_id"]

    [ LaunchCode.mint, pass ].each do |code|
      get new_session_path(code:)
      assert_redirected_to "/"
      assert_equal session_id, session["session_id"]
      assert_not LaunchCode.path.exist?, "a pass offered is used"
    end
    reset!
    get new_session_path(code: pass)
    assert_response :unauthorized
  ensure
    ENV["BRAIN_DATA_DIR"] = before
  end

  test "still gives his own Brain a new session each time the icon opens it" do
    before, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], @owner.to_s
    get tasks_path
    session_id = session["session_id"]
    get new_session_path(code: LaunchCode.mint)

    assert_response :redirect
    get tasks_path
    assert_response :success
    assert_not_equal session_id, session["session_id"]
  ensure
    ENV["BRAIN_DATA_DIR"] = before
  end

  # brain.css moves these below the band; a panel that sticks at another height would slide under it.
  test "has every panel that stays beside the page at the height the band moves" do
    tops = Dir[Rails.root.join("{app,extensions/*/app}/views/**/*.erb")].flat_map { |file|
      File.read(file).scan(/\bsticky (?:lg:)?top-(\S+?)[" ]/).map { |(top)| [ top, File.basename(file) ] }
    }

    assert_equal [ "0", "4" ], tops.map(&:first).uniq.sort
    # The title of Configurações' menu sticks inside the menu, which scrolls by itself beside the band.
    assert_equal %w[ _demo_band.html.erb _settings_menu.html.erb ], tops.filter_map { |top, file| file if top == "0" }.sort,
      "the band alone is at the very top of the page"
  end

  test "has no band and no word of a demo outside one, nor a card in the preview" do
    get "/"
    assert_select "[data-demo-band]", count: 0
    assert_select "head title", text: "Início"
    Rails.configuration.x.preview = true
    get "/configuracao/inicio"
    assert_select "[data-beginning]", count: 1
  ensure
    Rails.configuration.x.preview = false
  end

  private
    def logged
      before, io = Rails.logger, StringIO.new
      Rails.logger = ActiveSupport::Logger.new(io)
      ActionController::Base.logger, controllers = Rails.logger, ActionController::Base.logger
      yield
      io.string
    ensure
      Rails.logger, ActionController::Base.logger = before, controllers
    end
end
