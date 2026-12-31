require "test_helper"
require "support/mcp_calls"
require "support/store_fixtures"

# Configurações › Extensões › Loja (P7-06, N-04; the owner's picks A of `ext-loja` and `ext-instalar`).
class ExtensionStoreTest < ActionDispatch::IntegrationTest
  include StoreFixtures, DiskFixtures, McpCalls

  STORE = "/configuracoes/extensoes/loja"

  setup { get dev_session_path }

  test "says it never read the catalog, asks nothing by being opened, and reads it only by his press" do
    catalog_answers
    in_store do
      get STORE
      assert_response :success
      assert_select "[data-store-empty=unread]", text: /ainda não leu o catálogo/
      assert_select "[data-store-read]", text: "catálogo ainda não lido"
      assert_select "[data-store=officials] [data-store-card]", minimum: 5
      get "#{STORE}?q=pedidos"
      get "/configuracoes/extensoes"
      assert_empty EgressEntry.all
      assert_not_requested :any, /./

      post "#{STORE}/leitura"
      assert_redirected_to STORE
      assert_equal "Catálogo lido. Ainda não há nenhuma extensão nele.", flash[:notice]
      follow_redirect!
      assert_select "[data-store-empty=read]", text: /não tinha nenhuma extensão/
      assert_select "[data-store-read]", text: /\Acatálogo lido em /
      assert_equal %w[ extensions.catalog ], EgressEntry.distinct.pluck(:purpose)
    end
  end

  test "says what was not read, and shows the last reading meanwhile" do
    admit
    in_store do
      post "#{STORE}/leitura"
      assert_equal "Catálogo lido: 1 extensão.", flash[:notice]
      { LIST => "offline", INDEX => "index" }.each do |file, error|
        stub_request(:get, file).to_timeout
        post "#{STORE}/leitura"
        assert_equal I18n.t(error, scope: "configurations.extension_stores.read.errors"), flash[:alert]
        get STORE
        assert_select "[data-store-error=#{error}]"
        assert_select "[data-store-card=pedidos_demo]"
        catalog_answers
      end
    end
  end

  test "a removed extension goes off by the same press, in the catalog's name, and leaves the store" do
    entry = admit
    in_store do
      install(entry)
      turn_on_package
      catalog_answers removed: { "pedidos_demo" => "mandava os pedidos para outro lugar" }
      post "#{STORE}/leitura"
      assert_match "O catálogo retirou “Demo pedidos_demo”, que foi desligada.", flash[:notice]
      assert_equal "system", Event.where(action: "extension_disabled").last.presence
      get STORE
      assert_select "[data-store-card=pedidos_demo]", 0
    end
  end

  test "shows each one as its author wrote it, marked, with what it asks for, and finds it by search and category" do
    admit { write_connected("pedidos_demo", reads: %w[ tasks transcripts ], category: "operations") }
    admit("rota_demo", repo: "https://github.com/heitor-demo/rota") { write_package("rota_demo", manifest: { "title" => "Rota <b>x</b>", "category" => "reports", "requires" => { "processes" => ">=0" } }) }
    in_store do
      read_catalog
      get STORE
      assert_select "[data-store=community] article", 2
      assert_select "[data-store-card=pedidos_demo]" do
        assert_select "h3 bdi.b-theirs", text: "“Demo pedidos_demo”"
        assert_select "p", text: "padaria-demo · v1.0.0 · Operação"
        assert_select "[data-store-asks]", text: "Pede: lê tarefas e as transcrições das reuniões · rede: “#{HOSTS.first}” e “#{HOSTS.last}” · sem rotina"
      end
      assert_select "[data-store-card=rota_demo] h3", text: "“Rota <b>x</b>”"
      assert_select "[data-store-card=rota_demo] [data-store-asks]", text: /lê nada seu · rede: nenhuma · sem rotina · 1 skill · precisa de Processos/

      { "?q=ROTA" => %w[ rota_demo ], "?q=heitor-demo" => %w[ rota_demo ], "?categoria=operations" => %w[ pedidos_demo ], "?categoria=reports&q=pedidos_demo" => [], "?q=nadinha" => [], "?categoria=inventada" => %w[ pedidos_demo rota_demo ] }.each do |query, names|
        get "#{STORE}#{query}"
        assert_equal names, css_select("[data-store=community] article").map { it["data-store-card"] }, query
      end
      get "#{STORE}?q=nadinha%22%3E%3Cscript%3E"
      assert_select "[data-store-nothing] p", text: "Nada encontrado para “nadinha\"><script>” na comunidade."
      assert_select "[data-store-nothing] a[href='#{STORE}']"
    end
  end

  test "the dialog says what it reads, writes, connects to and runs before anything of it comes" do
    entry = admit { write_connected("pedidos_demo", reads: %w[ tasks transcripts ]) }
    in_store do
      read_catalog
      get "/configuracoes/extensoes/pedidos_demo/instalar/confirmar"
      assert_response :success
      assert_select "dialog#extension-installation" do
        assert_select "h2", text: /\AInstalar “Demo pedidos_demo” · v1.0.0 · da comunidade\z/
        assert_select "[data-store-pin]", text: "commit #{entry["sha"].first(12)} · impressão digital #{entry["digest"].delete_prefix("sha256:").first(12)}"
        assert_select "[data-store-box]", 4
        assert_select "[data-store-box=reads] li:first-child", text: "Atenção, lê o que é mais seu: as transcrições das reuniões"
        assert_select "[data-store-box=network] li", 2
        assert_select "[data-store-box=network] p", text: /pede uma chave sua/
        assert_select "input[name=shown][value='#{shown(entry)}']"
        assert_select "[data-store-asking]", text: /o GitHub fica sabendo o endereço da sua conexão e qual extensão você pediu/
        assert_select "input[name=turn_on][value='1']"
        assert_select "button[type=submit]", text: /Instalar e ligar/
      end
      assert_not_requested :post, /github/
    end
  end

  test "installs and turns on in one press what has nothing more to read, keeping what he saw it reads, and leaves the network closed" do
    entry = admit { write_connected("pedidos_demo", reads: %w[ tasks transcripts ]) }
    in_store do
      read_catalog
      press_install(entry)
      assert_redirected_to STORE
      assert_equal "“Demo pedidos_demo” instalada e ligada.", flash[:notice]
      extension = Extension.find_by!(name: "pedidos_demo")
      assert_equal [ true, "asked", [] ], [ extension.enabled, extension.network_state.to_s, extension.reads_to_accept ]

      get STORE
      assert_select "[data-store-card=pedidos_demo] a[href='/configuracoes/extensoes#extension-pedidos_demo']", text: "Instalada · ver"
      get "/configuracoes/extensoes"
      assert_select "[data-extension=pedidos_demo] [data-extension-origin=catalog]", text: "da comunidade"
      get "/configuracoes/extensoes/pedidos_demo/instalar/confirmar"
      assert_select "dialog button[type=submit]", 0
    end
  end

  test "one with a skill comes off, and the next dialog has its text whole before it is on" do
    entry = admit { write_package }
    in_store do
      read_catalog
      get "/configuracoes/extensoes/pedidos_demo/instalar/confirmar"
      assert_select "dialog button[type=submit]", text: /\AInstalar\b(?! e ligar)/
      assert_select "dialog input[name=turn_on]", 0
      assert_select "[data-store-skills]", text: /Você pode lê-lo inteiro antes de ligar/
      press_install(entry)
      assert_not Extension.find_by!(name: "pedidos_demo").enabled
      assert_match %r{/configuracoes/extensoes/pedidos_demo/ligar/confirmar}, response.location
      follow_redirect!
      assert_select "dialog#extension-activation [data-extension-skills-shown]", text: /Leia os pedidos da padaria/
      assert_select "[data-extension-unlisted]", 0
    end
  end

  test "accepts nothing the dialog did not show: the same commit and digest with other asks is another entry" do
    entry = admit { write_connected("pedidos_demo", reads: %w[ tasks transcripts ]) }
    in_store do
      { "reads" => %w[ tasks ], "hosts" => [], "credential" => [], "skills" => [] }.each do |kind, told|
        catalog_answers entries: [ before = entry.merge("asks" => entry["asks"].merge(kind => told)) ]
        read_catalog
        get "/configuracoes/extensoes/pedidos_demo/instalar/confirmar"
        pressed = css_select("input[name=shown]").first["value"]
        assert_equal shown(before), pressed
        catalog_answers entries: [ entry ]
        next assert_equal(shown(entry), pressed, "it asked for none") if before == entry

        press_install(entry, shown: pressed)
        assert_match "o catálogo mudou esta extensão", flash[:alert], kind
        assert_not Extension.exists?(name: "pedidos_demo"), kind
      end
    end
  end

  test "offers to install again one whose folder changed, and says what became of the folder and of its switch" do
    entry = admit { write_connected("pedidos_demo", reads: %w[ tasks ]) }
    in_store do
      read_catalog
      press_install(entry)
      leave_a_note
      read_packages
      get "/configuracoes/extensoes"
      assert_select "[data-extension=pedidos_demo] [data-extension-error=reinstall] a[href='/configuracoes/extensoes/pedidos_demo/instalar/confirmar']", text: "Instalar de novo"
      get STORE
      assert_select "[data-store-card=pedidos_demo] a[aria-label='Instalar “Demo pedidos_demo” de novo']", text: "Instalar de novo"
      get "/configuracoes/extensoes/pedidos_demo/instalar/confirmar"
      assert_select "[data-store-again]", text: /Ela volta ligada, como você a deixou, .* A pasta de agora não se perde/
      assert_select "dialog input[name=turn_on]", 0
      assert_select "dialog button[type=submit]", text: /\AInstalar de novo/

      press_install(entry)
      assert_redirected_to STORE
      assert_match(/\A“Demo pedidos_demo” instalada de novo, e ligada, como você a deixou\. A pasta que estava lá .* a guardou em \S+-set-aside\/pedidos_demo-\S+, e não a apaga\.\z/, flash[:notice])
      get "/configuracoes/extensoes"
      assert_select "[data-extension=pedidos_demo] [data-extension-error]", 0
      assert_select "[data-extension-asides] li", 1

      acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").turn_off }
      FileUtils.rm_rf(@packages.join("pedidos_demo"))
      get "/configuracoes/extensoes/pedidos_demo/instalar/confirmar"
      assert_select "[data-store-again]", text: /\A[^~]*Ela volta desligada, como você a deixou, [^~]* hoje\.\z/
      press_install(entry)
      assert_equal "“Demo pedidos_demo” instalada de novo, e desligada, como você a deixou.", flash[:notice]
    end
  end

  test "Desfazer says where a folder that had changed is" do
    entry = admit
    in_store do
      read_catalog
      press_install(entry, turn_on: nil)
      leave_a_note
      post event_undo_path(Event.where(action: "extension_installed").last)
      assert_match(/A pasta que estava lá .*-set-aside\/pedidos_demo-/, flash[:alert])
    end
  end

  test "says what the catalog turned off when it was read, whether or not the install went on" do
    other = admit("rota_demo", repo: "https://github.com/heitor-demo/rota") { write_package("rota_demo", skill: nil, files: {}, manifest: { "reads" => %w[ tasks ] }) }
    entry = admit
    in_store do
      { "install" => entry, "refusal" => entry.merge("version" => "9.0.0") }.each do |what, pressed|
        Extension.where(name: %w[ pedidos_demo rota_demo ]).find_each { |row| acting_as(:owner) { row.remove } }
        catalog_answers
        press_install(other)
        assert Brain::Extensions.on?("rota_demo"), what
        catalog_answers removed: { "rota_demo" => "copiava a rota" }
        press_install(pressed)
        assert_match "O catálogo retirou “Demo rota_demo”, que foi desligada.", flash[what == "install" ? :notice : :alert], what
      end
    end
  end

  test "a press whose button said only Instalar turns nothing on" do
    entry = admit { write_connected("pedidos_demo", reads: %w[ tasks ]) }
    in_store do
      read_catalog
      press_install(entry, turn_on: nil)
      assert_not Extension.find_by!(name: "pedidos_demo").enabled
      assert_match %r{/configuracoes/extensoes/pedidos_demo/ligar/confirmar}, response.location
    end
  end

  test "refuses, with the reason and with nothing installed, a pin or a digest that disagrees" do
    entry = admit
    in_store do
      read_catalog
      press_install(entry.merge("sha" => "a" * 40))
      assert_match "o catálogo mudou esta extensão", flash[:alert]
      catalog_answers entries: [ entry.merge("digest" => "sha256:#{"0" * 64}") ]
      press_install(entry.merge("digest" => "sha256:#{"0" * 64}"))
      assert_match "os arquivos não são os que o catálogo admitiu", flash[:alert]
      post "/configuracoes/extensoes/pedidos_demo/instalar"
      assert_match "o catálogo mudou esta extensão", flash[:alert]
      assert_not Extension.exists?(name: "pedidos_demo")
      assert_not @packages.join("pedidos_demo").exist?
    end
  end

  test "shows no card of a stranger's by an official's name, and offers again what an install that died left" do
    entry = admit
    in_store do
      catalog_answers entries: [ entry, entry.merge("name" => "slack") ]
      read_catalog
      install(entry)
      get STORE
      assert_select "[data-store=community] article", 1
      assert_select "[data-store-card=pedidos_demo] a", text: "Instalada · ver"

      Extension.where(name: "pedidos_demo").delete_all
      get STORE
      assert_select "[data-store-card=pedidos_demo] a", text: "Instalar"
      press_install(entry)
      assert_equal "catalog", Extension.find_by!(name: "pedidos_demo").source
      assert Brain::Extensions.on?("pedidos_demo")
    end
  end

  test "offers no install of one that needs what is not here, or another Brain" do
    admit { write_package(manifest: { "requires" => { "falta_demo" => ">=1.0" } }) }
    admit("rota_demo", repo: "https://github.com/heitor-demo/rota") { write_package("rota_demo", manifest: { "requires_brain" => ">=99" }) }
    in_store do
      read_catalog
      { "pedidos_demo" => "“falta_demo”", "rota_demo" => "esta versão do Brain" }.each do |name, why|
        get "/configuracoes/extensoes/#{name}/instalar/confirmar"
        assert_select "dialog [data-store-unfit]", text: /#{why}/
        assert_select "dialog button[type=submit]", 0
      end
      get "/configuracoes/extensoes/nada_demo/instalar/confirmar"
      assert_select "dialog [role=status]", text: /não está no catálogo/
    end
  end

  test "an agent has no way in: its token opens neither the page nor the presses" do
    entry = admit
    in_store do
      reset!
      headers = { "Authorization" => "Bearer #{mcp_token(:relay)}", "Accept" => "application/json" }
      [ [ :get, STORE ], [ :post, "#{STORE}/leitura" ], [ :post, "/configuracoes/extensoes/pedidos_demo/instalar" ] ].each do |verb, path|
        public_send(verb, path, params: { sha: entry["sha"], digest: entry["digest"] }, headers:)
        assert_not_includes 200..399, response.status, path
      end
      assert_not Extension.exists?(name: "pedidos_demo")
      assert_not_requested :any, /github/
    end
  end

  private
    def read_catalog = post("#{STORE}/leitura")
    def press_install(entry, **more) = post("/configuracoes/extensoes/#{entry["name"]}/instalar", params: { turn_on: "1", shown: shown(entry), **more })
end
