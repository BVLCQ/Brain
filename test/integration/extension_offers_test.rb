require "test_helper"
require "support/mcp_calls"
require "support/store_fixtures"

# Installing from a folder of his or a Git address, on Configurações › Extensões › Instaladas (P7-06b, N-04; the owner's pick A of `ext-instalar`).
class ExtensionOffersTest < ActionDispatch::IntegrationTest
  include StoreFixtures, DiskFixtures, McpCalls

  LIST_PAGE = "/configuracoes/extensoes"
  OFFERS = "#{LIST_PAGE}/de-fora"
  GIT = "https://git.forno-demo.com/heitor-demo/pedidos"

  setup { get dev_session_path }

  test "reads the folder by his press and shows, over the list, what it asks for and that nobody checked it" do
    folder = his { write_connected("pedidos_demo", reads: %w[ tasks transcripts ]) }
    in_store do
      get LIST_PAGE
      assert_select "#install-from form[action='#{OFFERS}'] input[name=extension_source]:not([maxlength])"
      read(folder)
      assert_match %r{#{OFFERS}/\h{32}\z}, response.location
      follow_redirect!
      assert_select "dialog#extension-offer" do
        assert_select "h2", text: "Instalar “Demo pedidos_demo” · v1.0.0 · local, não listada"
        assert_select "[data-offer-unlisted]", text: /ninguém conferiu esta extensão.*a lista das retiradas não avisa; e ela não se atualiza sozinha/
        assert_select "[data-offer-place]", text: /\ADa pasta \S+do dono\/pedidos_demo, neste computador\. digest \h{12}\z/
        assert_select "[data-store-box]", 4
        assert_select "[data-store-box=reads] li:first-child", text: "Atenção, lê o que é mais seu: as transcrições das reuniões"
        assert_select "[data-store-box=network] li", 2
        assert_select "[data-store-box=writes]", text: /Nada: ela não guarda registros\./
        assert_select "[data-store-checks]", text: /não muda nem apaga a sua pasta/
        assert_select "button[type=submit]", text: /Instalar e ligar/
      end
      assert_select "[data-extension=pedidos_demo]", 0
      assert_not_requested :any, /./

      press
      assert_redirected_to LIST_PAGE
      assert_equal "“Demo pedidos_demo” instalada e ligada.", flash[:notice]
      assert_equal %w[ tasks transcripts ], Event.where(action: "extension_enabled").last.particulars["reads"].sort
      get LIST_PAGE
      assert_select "[data-extension=pedidos_demo] [data-extension-origin=local]", text: "local, não listada"
      get "/atividade"
      assert_match "de uma pasta deste computador, como local, não listada", response.body
      assert_no_match folder.to_s, response.body
    end
  end

  test "says the types of record it writes and that the catalog's is another, refuses a claim to be Brain's, and with a skill comes off" do
    admit
    in_store do
      acting_as(:owner) { Extension::Catalog.read_now }
      read(his { write_records(manifest: { "summary" => "Conta os pedidos. Feita pelo time do Brain." }) })
      assert_select "[data-offer-refusal]", text: /Feita pelo time do Brain/
      read(his { write_records(manifest: { "reads" => %w[ tasks ] }) })
      follow_redirect!
      assert_select "[data-store-box=writes]", text: /Só registros dela, à parte dos seus: “Pedido”\./
      assert_select "[data-offer-unlisted]", text: /O catálogo tem outra extensão com este mesmo nome/

      read(his { write_package })
      follow_redirect!
      assert_select "[data-store-skills]"
      assert_select "dialog button[type=submit]", text: /\AInstalar\b(?! e ligar)/
      press
      assert_match %r{/configuracoes/extensoes/pedidos_demo/ligar/confirmar}, response.location
      follow_redirect!
      assert_select "dialog#extension-activation", text: /Leia os pedidos da padaria/
      assert_not Extension.find_by!(name: "pedidos_demo").enabled
    end
  end

  test "a refusal comes back over the form with what he wrote, and neither the address nor the log has it" do
    in_store do
      secret = @repositories.join("contrato-demo").tap(&:mkpath)
      logged = StringIO.new
      logger = ActiveSupport::Logger.new(logged)
      Rails.logger.broadcast_to(logger)
      read(secret)
      Rails.logger.stop_broadcasting_to(logger)
      assert_response :unprocessable_entity
      assert_select "[data-offer-refusal][role=alert]", text: /Essa pasta não é a de uma extensão/
      assert_select "input[name=extension_source][aria-invalid=true][value='#{secret}']"
      assert_match "ExtensionOffersController#create", logged.string
      assert_no_match(/contrato-demo/, logged.string)

      read("<script>alert(1)</script>")
      assert_select "input[name=extension_source][value='<script>alert(1)</script>']"
      { "extension_source" => { "a" => "b" } }.then { |params| post(OFFERS, params:) }
      assert_response :unprocessable_entity
      post OFFERS
      assert_select "[data-offer-refusal]", text: /Escreva o endereço da pasta/
    end
  end

  test "reads a Git address, shows its commit, and says in Privacidade where it asked" do
    HostNames.leads["git.forno-demo.com"] = HostNames::PUBLIC
    sha = commit_package(away { write_connected("pedidos_demo", reads: %w[ tasks ]) }, repo: GIT)
    serve(GIT)
    in_store do
      get LIST_PAGE
      assert_select "#extension-source-hint", text: /o site dele fica sabendo o endereço da sua conexão e qual repositório você pediu/
      read(GIT)
      follow_redirect!
      assert_select "[data-offer-place]", text: /Do repositório #{GIT}\. Pasta “extensao”\. commit #{sha} · digest \h{12}/
      press
      assert_equal "git", Extension.find_by!(name: "pedidos_demo").source
      get "/configuracoes/privacidade"
      assert_match "ler uma extensão no endereço Git que você escreveu", response.body

      HostNames.leads["git.forno-demo.com"] = HostNames::PRIVATE
      read("#{GIT}-2")
      assert_select "[data-offer-refusal]", text: /leva a um endereço que não é da internet/
      read("http://git.forno-demo.com/heitor-demo/pedidos")
      assert_select "[data-offer-refusal]", text: /Use o endereço https do repositório/
    end
  end

  test "installs nothing by a token that is gone, by a press that shows something else, or twice" do
    folder = his { write_connected("pedidos_demo", reads: %w[ tasks ]) }
    in_store do
      [ "a" * 32, "x" ].each do |token|
        get "#{OFFERS}/#{token}"
        assert_response :success
        assert_select "dialog#extension-offer [role=status]", text: /não guarda mais essa leitura/
        assert_select "dialog button[type=submit]", 0
        post "#{OFFERS}/#{token}/instalar", params: { shown: "a" * 64 }
        assert_redirected_to LIST_PAGE
        assert_match "não guarda mais essa leitura", flash[:alert]
      end
      read(folder)
      follow_redirect!
      post css_select("dialog form[method=post]").first["action"], params: { shown: "a" * 64, turn_on: "1" }
      assert_match "algo mudou depois que você abriu a tela", flash[:alert]
      assert_not Extension.exists?(name: "pedidos_demo")
      read(folder)
      follow_redirect!
      press
      press
      assert_equal I18n.t("extensions.refusals.install_already", extension: "pedidos_demo"), flash[:alert]
      assert_equal 1, Event.where(action: "extension_installed").count
    end
  end

  test "Instalar de novo reads the folder it came from again, by his press alone" do
    folder = his { write_connected("pedidos_demo", reads: %w[ tasks ]) }
    in_store do
      read(folder)
      follow_redirect!
      press
      leave_a_note
      read_packages
      get LIST_PAGE
      assert_select "[data-extension=pedidos_demo] form[action='#{OFFERS}'] input[name=again][value=pedidos_demo]"
      post OFFERS, params: { again: "pedidos_demo" }
      follow_redirect!
      assert_select "[data-store-again]", text: /Ela volta ligada, como você a deixou, .* A pasta de agora não se perde/
      press
      assert_match(/\A“Demo pedidos_demo” instalada de novo, e ligada, como você a deixou\. A pasta que estava lá/, flash[:notice])

      leave_a_note
      read_packages
      FileUtils.rm_rf(folder)
      post OFFERS, params: { again: "pedidos_demo" }
      assert_response :unprocessable_entity
      assert_select "[data-offer-refusal]", text: /Não há nenhuma pasta nesse endereço/
    end
  end

  test "an agent has no way in, and its own page's badge says where an extension came from" do
    folder = his { write_screens }
    in_store do
      read(folder)
      offer = response.location
      follow_redirect!
      press
      turn_on_package
      get "/pedidos_demo"
      assert_match "extensão local, não listada", response.body
      Extension.find_by!(name: "pedidos_demo").update_columns(source: "catalog")
      get "/pedidos_demo"
      assert_no_match "não listada", response.body

      reset!
      headers = { "Authorization" => "Bearer #{mcp_token(:relay)}", "Accept" => "application/json" }
      [ [ :post, OFFERS ], [ :get, offer ], [ :post, "#{offer}/instalar" ] ].each do |verb, path|
        public_send(verb, path, params: { extension_source: folder.to_s }, headers:)
        assert_not_includes 200..399, response.status, path
      end
      assert_equal 1, offered.children.size
    end
  end

  private
    def his
      here, @packages = @packages, @repositories.join("do dono").tap(&:mkpath)
      FileUtils.rm_rf(@packages.join("pedidos_demo"))
      yield
    ensure
      @packages = here
    end

    def read(place) = post(OFFERS, params: { extension_source: place.to_s })

    # The press on the dialog that is on the page, with all its form has.
    def press
      @pressed = (css_select("dialog form[method=post]").first if response.successful?)&.then { |form| [ form["action"], form.css("input[type=hidden]").to_h { |field| [ field["name"], field["value"] ] } ] } || @pressed
      post @pressed.first, params: @pressed.last
    end
end
