require "test_helper"
require "support/mcp_calls"
require "support/draft_fixtures"
require "support/store_fixtures"

# Installing from a folder of his or a Git address, on Configurações › Extensões › Instaladas (P7-06b, N-04; the owner's pick A of `ext-instalar`).
class ExtensionOffersTest < ActionDispatch::IntegrationTest
  include DraftFixtures, McpCalls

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
        assert_select "[data-offer-unlisted]", text: /ninguém conferiu esta extensão.*Se o catálogo retirar uma extensão com este mesmo nome, o Brain desliga esta também\. Ela não se atualiza sozinha/
        assert_select "[data-offer-place]", text: /\ADa pasta \S+do dono\/pedidos_demo, neste computador\. impressão digital \h{12}\z/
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
      assert_select "dialog#extension-activation [data-extension-unlisted]", text: /“Demo pedidos_demo” · Local, não listada: ninguém conferiu esta extensão/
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
      assert_select "[data-offer-place]", text: /Do repositório #{GIT}\. Pasta “extensao”\. commit #{sha} · impressão digital \h{12}/
      assert_select "[data-offer-passed]", 0, "what is outside its folder is no neighbour of its files"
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

  test "names the files at the top of the repository that are no part of the package, and are not installed" do
    HostNames.leads["git.forno-demo.com"] = HostNames::PUBLIC
    folder = away { write_connected("pedidos_demo", reads: %w[ tasks ]) }
    commit_package(folder.join("nada").tap(&:mkpath), repo: GIT, subdir: "vazia", beside: { "extension.yml" => folder.join("extension.yml").read, "README.md" => "# Pedidos", ".gitignore" => "tmp" })
    serve(GIT)
    in_store do
      read(GIT)
      follow_redirect!
      assert_select "[data-offer-passed]", text: "Ao lado dela, no começo do repositório, há .gitignore e README.md. Não fazem parte dela: o Brain não os lê nem os instala."
      press
      assert_equal %w[ extension.yml ], @packages.join("pedidos_demo").children.map { it.basename.to_s }
    end
  end

  test "says what a removed one of the name left: what the same folder finds again, and what another takes only by the box he ticks" do
    admit
    folder = his { write_records }
    in_store do
      acting_as(:owner) { Extension::Catalog.read_now }
      read(folder)
      follow_redirect!
      assert_select "[data-records-kept]", 0
      press
      leave_orders(2)

      read(folder)
      follow_redirect!
      assert_select "[data-records-kept=same]", text: "Há 2 registros guardados com este nome, de quando você a instalou deste mesmo lugar. Ela volta a encontrá-los."
      assert_select "[data-store-box=writes]", text: /Só registros dela, à parte dos seus/
      assert_select "input[name=take_records]", 0

      get "/configuracoes/extensoes/pedidos_demo/instalar/confirmar"
      assert_select "[data-store-box=writes]", text: /Registros dela, e os que já estão guardados com este nome, ditos no aviso\./
      assert_select "[data-records-kept=another]", text: /Há 2 registros guardados por uma extensão com este mesmo nome, que veio da pasta \S+do dono\/pedidos_demo\. Esta pode ser outra\. Se você a instalar, ela passa a poder ler e mudar esses registros\./
      assert_select "form [data-records-kept] input[type=checkbox][name=take_records][required]:not([checked])", 1
      press
      assert_match "marque que você aceita", flash[:alert]
      assert_not Extension.exists?(name: "pedidos_demo")
      press(take_records: "1")
      assert_equal "catalog", Extension.find_by!(name: "pedidos_demo").source
      leave_orders(1)

      read(folder)
      follow_redirect!
      assert_select "[data-records-kept=another]", text: /Há 3 registros .* que veio do catálogo\./
      assert_select "[data-store-box=writes]", text: /Registros dela, e os que já estão guardados com este nome, ditos no aviso: “Pedido”\./
      assert_select "input[name=take_records][required]:not([checked])", 1
      press
      assert_match "marque que você aceita", flash[:alert]
      press(take_records: "1")
      assert_equal "folder", Extension.find_by!(name: "pedidos_demo").source
      get "/configuracoes/extensoes/pedidos_demo/instalar/confirmar"
      assert_select "[data-records-kept]", 0
    end
  end

  test "a disk that takes nothing more is a sentence beside the field, and one beside the list at his press" do
    folder = his { write_connected("pedidos_demo", reads: %w[ tasks ]) }
    in_store do
      [ Errno::ENOSPC, Errno::EROFS, Errno::EACCES ].each do |error|
        just_before(File, :rename) { raise error }
        read(folder)
        assert_response :unprocessable_entity, error
        assert_select "[data-offer-refusal]", text: /O disco recusou a gravação do que o Brain leu, e nada foi instalado/
        assert_select "input[name=extension_source][value='#{folder}']"
      end
      Seam::HOOKS.clear
      read(folder)
      follow_redirect!
      just_before(File, :rename) { raise Errno::ENOSPC }
      press
      assert_redirected_to LIST_PAGE
      assert_match "O disco recusou a gravação", flash[:alert]
      assert_not Extension.exists?(name: "pedidos_demo")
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
      assert_select "[data-store-again]", text: /Ela volta ligada, como você a deixou/
      assert_select "[data-store-aside]", text: /\AA pasta de agora não se perde/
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

  test "updates one of the catalog from its card: says first what it asks more, then installs that, and opens what is left to accept" do
    admit { write_connected("pedidos_demo", reads: %w[ tasks people ]) }
    in_store do
      install(@index["pedidos_demo"])
      acting_as(:owner) { Extension.turn_on("pedidos_demo", reads: %w[ pedidos_demo@tasks pedidos_demo@people ]) }
      get LIST_PAGE
      assert_select "[data-extension=pedidos_demo] [data-command=extension-update]", 0

      admit { write_connected("pedidos_demo", hosts: %w[ outra.forno-demo.example ], reads: %w[ tasks transcripts ], version: "1.1.0") }
      acting_as(:owner) { Extension::Catalog.read_now }
      [ LIST_PAGE, "#{LIST_PAGE}/loja" ].each do |page|
        get page
        assert_select "form[action='#{OFFERS}'] input[name=newer][value=pedidos_demo]", 1
        assert_select "form[action='#{OFFERS}'] button[data-command=extension-update]", text: "Atualizar para v1.1.0"
      end
      assert_equal "1.0.0", Extension.find_by!(name: "pedidos_demo").version, "looking updates nothing"

      post OFFERS, params: { newer: "pedidos_demo" }
      follow_redirect!
      assert_select "dialog#extension-offer" do
        assert_select "h2", text: "Atualizar “Demo pedidos_demo” · v1.0.0 → v1.1.0"
        assert_select "[data-offer-unlisted]", 0
        assert_select "[data-offer-place]", text: /\ADo catálogo, que aponta para o repositório #{REPO}\. commit \h{40} · impressão digital \h{12}\z/
        assert_select "[data-update-more] li:first-child", text: "Atenção, lê o que é mais seu: as transcrições das reuniões"
        assert_select "[data-update-more] li", text: "conectar-se a “outra.forno-demo.example”, só depois do seu “ok” em Ver a rede"
        assert_select "[data-update-less] li", text: "ler pessoas"
        assert_select "[data-update-stays]", text: /Ela continua ligada\. O que ela lê a mais/
        assert_select "[data-store-box]", 4
        assert_select "input[name=turn_on]", 0
        assert_select "button[type=submit]", text: /\AAtualizar/
      end

      press
      assert_redirected_to %r{/pedidos_demo/ligar/confirmar}
      assert_equal "“Demo pedidos_demo” atualizada, e continua ligada. Falta você ler o que ela pede a mais.", flash[:notice]
      follow_redirect!
      assert_select "[data-extension-reads-shown]", text: /as transcrições das reuniões/
      assert_equal [ true, "1.1.0", %w[ transcripts ] ], Extension.find_by!(name: "pedidos_demo").then { [ it.enabled, it.version, it.reads_to_accept ] }
      get LIST_PAGE
      assert_select "[data-extension=pedidos_demo] [data-command=extension-update]", 0
      get "/atividade"
      assert_select "body", text: /Atualizou uma extensão/
    end
  end

  test "reads his folder again from its card, says what becomes of his records, and that there is nothing new" do
    folder = his { write_records }
    in_store do
      read(folder)
      follow_redirect!
      press
      turn_on_package
      acting_as(:owner) { add_order({ "recado" => "sem sal" }) }
      get LIST_PAGE
      assert_select "[data-extension=pedidos_demo] button[data-command=extension-update]", text: "Ler a pasta de novo"
      post OFFERS, params: { newer: "pedidos_demo" }
      assert_response :unprocessable_entity
      assert_select "[data-extension=pedidos_demo] [data-update-refusal][role=alert]", text: "Nada a atualizar: o que há lá agora é o que você já tem."
      assert_select "[data-offer-refusal], #extension-source[aria-invalid]", 0

      his { write_records(records: records_with(fields: { "recado" => nil }, states: %w[ recebido producao pronto ], moves: RECORDS["pedido"]["moves"].except("entregar"), computed: nil), commands: COMMANDS.except("entregar")) }
      post OFFERS, params: { newer: "pedidos_demo" }
      follow_redirect!
      assert_select "[data-offer-unlisted]", 1
      assert_select "[data-update-nothing-more]", 1
      assert_select "[data-update-records] li .b-theirs", { count: 3 }, "the package's words, marked as somebody else's"
      assert_select "[data-update-records] li", text: "“Pedido”, de que você tem 1 registro. Deixa de mostrar “Recado”, e o que está escrito ali fica guardado. Etapas que deixam de existir: “Retirado”. Um registro que está em uma delas não sai mais dela."
      assert_select "[data-update-older]", text: /não é maior que o da sua, 1\.0\.0/
      press
      assert_redirected_to LIST_PAGE
      assert_equal "“Demo pedidos_demo” atualizada. Ela continua ligada.", flash[:notice]
      assert_equal "sem sal", ExtensionRecord.sole.document["recado"]
      get "/atividade"
      assert_no_match folder.to_s, response.body
    end
  end

  test "says first what agents may do without him with the new version, and that new codes begin another way" do
    folder = his { write_records(commands: COMMANDS.slice("create", "comecar", "entregar", "move")) }
    in_store do
      read(folder)
      follow_redirect!
      press
      turn_on_package
      acting_as(:owner) { add_order }
      free = RECORDS["pedido"]["moves"].merge("entregar" => { "from" => %w[ pronto ], "to" => "retirado" })
      his { write_records(records: { "pedido" => records_with(moves: free)["pedido"].merge("prefix" => "PDX") }, commands: COMMANDS.slice("create", "comecar", "entregar", "move", "show", "revise"), manifest: { "version" => "2.0.0" }) }
      leave_a_note
      post OFFERS, params: { newer: "pedidos_demo" }
      follow_redirect!
      assert_select "[data-update-more] li:first-child[data-update-freed]", text: "seus agentes podem mudar a etapa de “Pedido” sem o seu “ok”, onde hoje só você muda: de “Pronto” para “Retirado”."
      assert_select "[data-update-freed]", text: "seus agentes podem ler os registros de “Pedido”."
      assert_select "[data-update-freed]", text: /\Aseus agentes podem escrever em .*“Pago”.*, de “Pedido”, sem o seu “ok”\.\z/
      assert_select "[data-update-freed] .b-theirs", minimum: 6
      assert_select "[data-update-records] li", text: /O código dos novos passa a começar com PDX\. Os de antes continuam com PED, e o Ir para… ainda os acha\./
      assert_select "[data-store-aside]", 1

      Brain::Extensions.registry.forget("pedidos_demo")
      post OFFERS, params: { newer: "pedidos_demo" }
      follow_redirect!
      assert_select "[data-update-unknown] + [data-update-freed] li", text: "seus agentes podem criar registros de “Pedido” sem o seu “ok”."
    end
  end

  test "says what its page will show in part, or that it has no page any more, and not that each field goes" do
    folder = his { write_screens }
    in_store do
      read(folder)
      follow_redirect!
      press
      turn_on_package
      acting_as(:owner) { add_order({ "recado" => "sem sal", "pago" => false }) }
      own = "“Pedido”, de que você tem 1 registro."
      { SCREENS.slice("board").merge("detail" => { "fields" => %w[ cliente paes entrega canal tarefa ] }) =>
          "#{own} Deixa de mostrar “Total”, e o que está escrito ali fica guardado. Deixa de mostrar por inteiro “Recado” e “Pago”: pode aparecer só uma parte, ou nada, e o que está escrito ali fica guardado.",
        {} => "#{own} Esta versão não tem mais uma página para eles." }.each do |screens, words|
        his { write_screens(screens:, commands: COMMANDS, manifest: { "version" => "2.0.0" }) }
        post OFFERS, params: { newer: "pedidos_demo" }
        follow_redirect!
        assert_select "[data-update-records] li", { count: 1, text: words }
        assert_select "[data-records-export=update]", 1
      end
      his { write_screens(records: records_with(fields: { "recado" => nil }), screens: {}, commands: COMMANDS, manifest: { "version" => "2.0.0" }) }
      post OFFERS, params: { newer: "pedidos_demo" }
      follow_redirect!
      assert_select "[data-update-records] li", text: "#{own} Esta versão não tem mais uma página para eles. Deixa de mostrar “Recado”, e o que está escrito ali fica guardado."
    end
  end

  # What he had did not load, so it is off for now though he left it on.
  { "on" => [ true, [], "Ela está parada agora, porque o Brain não conseguiu carregá-la, mas você a deixou ligada: com esta versão ela volta a funcionar, ligada.", "“Demo pedidos_demo” atualizada. Ela voltou a funcionar, ligada, como você a deixou." ],
    "on, and it asks more" => [ true, %w[ tasks ], "Ela está parada agora, porque o Brain não conseguiu carregá-la, mas você a deixou ligada: com esta versão ela volta a funcionar, ligada.", "“Demo pedidos_demo” atualizada. Ela voltou a funcionar, ligada, como você a deixou. Falta você ler o que ela pede a mais." ],
    "off" => [ false, [], "Ela continua desligada.", "“Demo pedidos_demo” atualizada. Ela continua desligada." ] }.each do |switch, (left_on, reads, stays, notice)|
    test "an update of one that did not load says that it works again as he left it: #{switch}" do
      folder = his { write_records }
      in_store do
        read(folder)
        follow_redirect!
        press
        left_on ? turn_on_package : acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").turn_off }
        Brain::Extensions.registry.forget("pedidos_demo")
        his { write_records(manifest: { "version" => "2.0.0", "reads" => reads }) }
        post OFFERS, params: { newer: "pedidos_demo" }
        follow_redirect!
        assert_select "[data-update-stays]", text: /\A#{Regexp.escape(stays)}/
        assert_select "[data-update-stays]", text: /continua ligada/, count: 0
        press
        assert_equal notice, flash[:notice]
        assert_equal left_on, Brain::Extensions.on?("pedidos_demo")
      end
    end
  end

  # Each way one comes in and is updated: how he has the first version, how the next one gets there, and what his press asks.
  { "the store" => [ ->(write) { admit(&write) && (Extension.exists?(name: "pedidos_demo") || install(@index["pedidos_demo"])) }, { newer: "pedidos_demo" }, LIST_PAGE ],
    "his folder" => [ ->(write) { his(&write).then { read(it) unless Extension.exists?(name: "pedidos_demo") } }, { newer: "pedidos_demo" }, LIST_PAGE ],
    "a Git address" => [ ->(write) { commit_package(away(&write), repo: GIT) && serve(GIT) && (read(GIT) unless Extension.exists?(name: "pedidos_demo")) }, { newer: "pedidos_demo" }, LIST_PAGE ],
    "a draft of his agent's" => [ ->(write) { draft(&write) && (Extension.exists?(name: "pedidos_demo") || install_draft) }, { rascunho: "pedidos_demo" }, %r{/configuracoes/extensoes/criar} ] }.each do |way, (bring, asked, back)|
    test "offers the export of his records before an update from #{way} that has their type no more" do
      HostNames.leads["git.forno-demo.com"] = HostNames::PUBLIC
      with_drafts do
        instance_exec(-> { write_records }, &bring)
        follow_redirect! && press unless Extension.exists?(name: "pedidos_demo")
        turn_on_package
        acting_as(:owner) { 2.times { add_order({ "recado" => "sem sal" }) } }

        instance_exec(-> { write_records(records: { "fornada" => { **RECORDS["pedido"], "prefix" => "FOR" } }, commands: { "create" => { "act" => "create", "record" => "fornada" } }, manifest: { "version" => "2.0.0" }) }, &bring)
        post OFFERS, params: asked
        follow_redirect!
        assert_select "dialog#extension-offer form [data-records-export=update]" do
          assert_select "input[type=checkbox][name=export_records][checked]", 1
          assert_select "label", text: "Exportar os registros antes, em página HTML e em Markdown"
          assert_select "#export-records-about", text: /com tudo o que está escrito neles\. Se a exportação falhar, nada é atualizado\.\z/
        end
        assert_select "[data-update-records] li", text: /Os seus 2 registros continuam guardados inteiros, mas nenhuma tela os mostra/
        assert_equal 0, Export.count, "looking exports nothing"

        press(export_records: "1")
        assert_redirected_to back
        assert_equal "“Demo pedidos_demo” atualizada. Ela continua ligada. Registros exportados na pasta de exportação, em página HTML e em Markdown: brain-records-pedidos_demo.html.", flash[:notice]
        assert_equal [ "2.0.0", 2, 1 ], [ Extension.find_by!(name: "pedidos_demo").version, ExtensionRecord.count, Export.where(status: Export::DONE).count ]
      end
    end
  end

  test "an update whose export failed comes back with nothing changed, and one with the box taken off exports nothing" do
    folder = his { write_records }
    in_store do
      read(folder)
      follow_redirect!
      assert_select "[data-records-export]", 0
      press
      turn_on_package
      acting_as(:owner) { add_order({ "recado" => "sem sal" }) }
      his { write_records(records: records_with(fields: { "recado" => nil }), manifest: { "version" => "2.0.0" }) }
      post OFFERS, params: { newer: "pedidos_demo" }
      follow_redirect!
      assert_select "[data-records-export=update]", 1
      just_before(File, :link) { raise Errno::ENOSPC }
      press(export_records: "1")
      assert_redirected_to LIST_PAGE
      assert_match(/\AOs registros não foram exportados, e por isso nada mudou na extensão\./, flash[:alert])
      assert_equal "1.0.0", Extension.find_by!(name: "pedidos_demo").version

      just_after(Extension::Records, :export) { ExtensionRecord.sole.touch }
      press(export_records: "1")
      assert_match(/\ANada foi atualizado: os registros mudaram enquanto eram exportados.* Registros exportados .*brain-records-pedidos_demo\.html\.\z/, flash[:alert])
      assert_equal "1.0.0", Extension.find_by!(name: "pedidos_demo").version

      made = Export.count
      press
      assert_equal "“Demo pedidos_demo” atualizada. Ela continua ligada.", flash[:notice]
      assert_equal [ "2.0.0", made ], [ Extension.find_by!(name: "pedidos_demo").version, Export.count ]
    end
  end

  test "says before the press that his records are too many for a file, and updates all the same" do
    folder = his { write_records(manifest: { "title" => "Pedidos <b>fortes</b>" }) }
    in_store do
      read(folder)
      follow_redirect!
      press
      turn_on_package
      acting_as(:owner) { add_order({ "recado" => "sem sal" }) }
      his { write_records(records: records_with(fields: { "recado" => nil }, states: nil, moves: nil, computed: nil), commands: COMMANDS.slice("create"), manifest: { "version" => "2.0.0", "title" => "Outra coisa" }) }
      before = Extension::Records::MAX_BYTES
      silence_warnings { Extension::Records.const_set(:MAX_BYTES, 10) }
      post OFFERS, params: { newer: "pedidos_demo" }
      follow_redirect!
      assert_select "[data-records-export=update], input[name=export_records]", 0
      assert_select "[data-records-export=too-big]", text: /\ANão dá para exportar antes: os registros de “Pedidos <b>fortes<\/b>” passam de 0 MB.* Eles continuam guardados no Brain\.\z/
      assert_select "[data-update-records] li", text: /Os registros deixam de ter etapas: “Recebido”, “Producao”, “Pronto” e “Retirado”\. A etapa em que cada um está fica guardada, mas nenhuma tela a mostra\./
      press(export_records: "1")
      assert_match "passam de 0 MB", flash[:alert]
      assert_equal "1.0.0", Extension.find_by!(name: "pedidos_demo").version, "a box he was not shown still updates nothing without the export"
      press
      assert_equal "2.0.0", Extension.find_by!(name: "pedidos_demo").version
    ensure
      silence_warnings { Extension::Records.const_set(:MAX_BYTES, before) } if before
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
    def press(**more)
      @pressed = (css_select("dialog form[method=post]").first if response.successful?)&.then { |form| [ form["action"], form.css("input[type=hidden]").to_h { |field| [ field["name"], field["value"] ] } ] } || @pressed
      post @pressed.first, params: { **@pressed.last, **more }
    end

    # The one that is installed keeps `count` more orders, and is removed.
    def leave_orders(count)
      turn_on_package
      acting_as(:owner) { count.times { add_order } && Extension.find_by!(name: "pedidos_demo").remove }
    end
end
