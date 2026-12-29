require "test_helper"
require "support/mcp_calls"
require "support/store_fixtures"
require "support/export_fixtures"
require "support/reading_package"

# Remover… on Configurações › Extensões (P7-06e; the owner's pick B of `ext-instaladas`): what leaves, what stays, and the export before.
class ExtensionRemovalsTest < ActionDispatch::IntegrationTest
  include StoreFixtures, DiskFixtures, ExportFixtures, McpCalls, ReadingPackage

  LIST_PAGE = "/configuracoes/extensoes"
  DIALOG = "#{LIST_PAGE}/pedidos_demo/remover/confirmar"

  setup { get dev_session_path }

  test "says what leaves and what stays, with the export marked, and his press exports, removes and says both" do
    installed(records: 2) do
      get LIST_PAGE
      assert_select "[data-extension=pedidos_demo] a[data-command=extension-remove-open][href='#{DIALOG}']", text: "Remover…"
      assert_select "[data-extension=processes] a[data-command=extension-remove-open]", 0

      get DIALOG
      assert_select "dialog#extension-removal" do
        assert_select "h2", text: "Remover “Demo pedidos_demo”?"
        assert_select "[data-removal-records]", text: "Guarda 2 registros: “Pedido”, 2."
        assert_select "[data-removal-stays]", text: /não são apagados/
        assert_select "[data-removal-irreversible]", text: /não tem Desfazer/
        assert_select "input[type=checkbox][name=export_records][checked]", 1
        assert_select "[data-removal-dependents]", 0
        assert_select "button[type=submit]", text: /\ARemover\b/
      end
      assert_equal 0, Export.count, "looking exports nothing"

      press(export_records: "1")
      assert_redirected_to LIST_PAGE
      assert_equal "“Demo pedidos_demo” removida. Registros exportados na pasta de exportação, em página HTML e em Markdown: brain-records-pedidos_demo.html. Os 2 registros ficaram guardados no Brain.", flash[:notice]
      assert folder.join("brain-records-pedidos_demo.html").file?
      get LIST_PAGE
      assert_select "[data-extension=pedidos_demo]", 0
      get "/atividade"
      assert_response :success
      get DIALOG
      assert_select "[data-removal-refused]", text: "Esta extensão não está mais instalada."
      assert_select "dialog button[type=submit]", 0
    end
  end

  test "says what becomes of the key, of the skill and of a folder that is not as it was, and all of it does" do
    in_store do
      offer = in_person { Extension::Offer.take(his { write_package(manifest: { "egress" => HOSTS, "credential" => HOSTS.first }) }.to_s) }
      in_person { offer.installation(shown: offer.shown).call }
      acting_as(:owner) { Extension.turn_on("pedidos_demo", skills: Extension::Activation.new("pedidos_demo").skills.map(&:token)) }
      in_person { Extension.find_by!(name: "pedidos_demo").then { it.allow_network && it.give_key("chave-demo") } } # secret-scan: allow
      leave_a_note
      assert_equal 1, Extension::Skills.offered.count { it.extension == "pedidos_demo" }

      get DIALOG
      assert_select "[data-removal-key]", text: /\AA chave que você deu para #{Regexp.escape(HOSTS.first)} é apagada/
      assert_select "[data-removal-skills]", text: /deixa de ir aos seus agentes na hora.*quando você apertar Conectar/
      assert_select "[data-removal-folder=aside]", text: /não está como foi instalada/
      assert_select "[data-removal-records]", text: "Não guarda nenhum registro."
      assert_select "[data-records-export]", 0
      assert_no_match "chave-demo", response.body
      press
      assert_match(/o Brain a guardou, e não a apaga/, flash[:notice])
      assert_equal 0, Extension::Skills.offered.count { it.extension == "pedidos_demo" }
      assert_not @packages.join("pedidos_demo").exist?
    end
  end

  test "names the dependents, on a button that says how many leave" do
    installed(records: 1) do
      install_dependent
      get DIALOG
      assert_select "[data-removal-dependents]", text: "“Demo fornadas_demo” precisa de “Demo pedidos_demo”. Não dá para remover só ela: as duas saem juntas."
      assert_equal %w[ fornadas_demo pedidos_demo ], css_select("[data-removal-leaving]").map { it["data-removal-leaving"] }
      assert_select "button[type=submit]", text: /\ARemover as duas/
      press
      assert_match(/\A“Demo fornadas_demo” e “Demo pedidos_demo” removidas\. O registro/, flash[:notice])
      assert_not Extension.exists?(name: %w[ pedidos_demo fornadas_demo ])
      assert_equal 0, Export.count, "the box was not marked"
    end
  end

  test "says of a folder he put there himself that it stays on the list, before the press and after" do
    in_store do
      write_records
      read_packages
      turn_on_package
      get DIALOG
      assert_select "[data-removal-folder=his]", text: /foi você quem pôs.*Ela continua na lista, desligada/
      assert_select "[data-removal-irreversible]", text: /não tem Desfazer\. Para tê-la de novo, ligue-a na lista/
      assert_select "dialog#extension-removal", { text: /instale-a/, count: 0 }
      press
      assert_equal "“Demo pedidos_demo” saiu do Brain, e continua na lista, desligada, porque a pasta dela é sua.", flash[:notice]
      get LIST_PAGE
      assert_select "[data-extension=pedidos_demo] [data-extension-state=off]"
    end
  end

  test "says that its button leaves the pages, and names one whose needs cannot be read" do
    in_store do
      offer = in_person { Extension::Offer.take(his("fichas_demo") { write_reading(screens: { **SCREENS, "pages" => { "person" => "gerar" } }) }.to_s) }
      in_person { offer.installation(shown: offer.shown).call }
      @packages.join("quebrada_demo").mkpath
      @packages.join("quebrada_demo/extension.yml").write("isto não é um manifesto")
      Extension.create!(name: "quebrada_demo", version: "1.0.0", kind: "declarative", source: "local")
      get "#{LIST_PAGE}/fichas_demo/remover/confirmar"
      assert_select "[data-removal-pages]", text: "O botão que ela põe na página de cada pessoa sai também."
      assert_select "[data-removal-unread]", text: "O Brain não conseguiu ler do que quebrada_demo precisa. Se for desta, ela vai deixar de funcionar."
    end
  end

  test "offers the export of those that fit, and names before the press the one that does not" do
    installed(records: 1) do
      offer = in_person { Extension::Offer.take(his("fornadas_demo") { write_records("fornadas_demo", records: { "fornada" => { **PackageFixtures::RECORDS["pedido"], "prefix" => "FOR" } }, commands: { "create" => { "act" => "create", "record" => "fornada" } }, screens: {}, manifest: { "requires" => { "pedidos_demo" => ">=1.0" } }) }.to_s) }
      in_person { offer.installation(shown: offer.shown).call }
      ExtensionRecord.insert!({ extension: "fornadas_demo", record_type: "fornada", code: "FOR-0001", schema_version: 1, document: { "cliente" => "x" * 2.megabytes } })
      before = Extension::Records::MAX_BYTES
      silence_warnings { Extension::Records.const_set(:MAX_BYTES, 1.megabyte) }
      get DIALOG
      assert_select "[data-records-export=removal] label", text: "Exportar antes os registros de “Demo pedidos_demo”, em página HTML e em Markdown"
      assert_select "[data-records-export=too-big]", text: /os registros de “Demo fornadas_demo” passam de 1 MB/
      press(export_records: "1")
      assert_match "brain-records-pedidos_demo.html.", flash[:notice]
    ensure
      silence_warnings { Extension::Records.const_set(:MAX_BYTES, before) } if before
    end
  end

  test "a stale dialog and a failed export come back to the dialog with nothing removed" do
    installed(records: 1) do
      get DIALOG
      acting_as(:owner) { add_order }
      press(export_records: "1")
      assert_redirected_to DIALOG
      assert_match(/\ANada foi removido: algo mudou/, flash[:alert])

      get DIALOG
      just_before(File, :link) { raise Errno::ENOSPC }
      press(export_records: "1")
      assert_match(/\AOs registros não foram exportados, e por isso nada mudou/, flash[:alert])
      assert Extension.exists?(name: "pedidos_demo")
      follow_redirect!
      assert_select "dialog#extension-removal button[type=submit]", 1
    end
  end

  test "one that ships with Brain says it is turned off and not removed, and an agent has no way in" do
    installed do
      get "#{LIST_PAGE}/processes/remover/confirmar"
      assert_select "[data-removal-refused]", text: "Ela vem com o Brain: dá para desligar, e não para remover."
      get DIALOG
      form = css_select("dialog form[method=post]").first

      reset!
      headers = { "Authorization" => "Bearer #{mcp_token(:relay)}", "Accept" => "application/json" }
      post form["action"], params: { shown: form.at_css("[name=shown]")["value"], export_records: "1" }, headers: headers
      assert_not_includes 200..399, response.status
      assert Extension.exists?(name: "pedidos_demo")
      assert_equal 0, Export.count
    end
  end

  private
    def installed(records: 0)
      in_store do
        offer = in_person { Extension::Offer.take(his { write_records }.to_s) }
        in_person { offer.installation(shown: offer.shown).call }
        turn_on_package
        acting_as(:owner) { records.times { add_order } }
        yield
      end
    end

    def install_dependent
      offer = in_person { Extension::Offer.take(his("fornadas_demo") { write_package("fornadas_demo", skill: nil, manifest: { "requires" => { "pedidos_demo" => ">=1.0" }, "declarative" => {} }) }.to_s) }
      in_person { offer.installation(shown: offer.shown).call }
    end

    def his(name = "pedidos_demo")
      here, @packages = @packages, @repositories.join("do-dono").tap(&:mkpath)
      FileUtils.rm_rf(@packages.join(name))
      yield
    ensure
      @packages = here
    end

    def press(**more)
      form = css_select("dialog form[method=post]").first
      post form["action"], params: { **form.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] }, **more }
    end
end
