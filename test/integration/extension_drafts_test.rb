require "test_helper"
require "support/mcp_calls"
require "support/draft_fixtures"

# Criar com seu agente at a draft of the agent's (P7-06d, P7-06f; the owner's pick A of `ext-criar`): what its files say now, its preview, its install
# by the one way there is, publishing explained, and taking it away.
class ExtensionDraftsTest < ActionDispatch::IntegrationTest
  include DraftFixtures, McpCalls

  PAGE = "/configuracoes/extensoes/criar"

  setup { get dev_session_path }

  test "opens at the last draft that changed, by its own address, with what its files say now and when they were read" do
    with_drafts do
      get PAGE
      assert_response :success
      assert_select "[data-step=ask][aria-current=step]"
      assert_select "[data-drafts]", 0

      draft
      travel_to Current.today.in_time_zone(Current.zone).change(hour: 14, min: 32, sec: 5) do
        get PAGE
        assert_redirected_to at("pedidos_demo")
        follow_redirect!
      end
      assert_select "[data-drafts]", 0
      assert_select "li[aria-current=step]", 1
      assert_select "[data-step=validate][aria-current=step] [data-draft-reading=ok]" do
        assert_select "p", text: /“Demo pedidos_demo” v1\.0\.0 · pedidos_demo/
        assert_equal [ "“Demo pedidos_demo”", "“Os pedidos da padaria.”" ], css_select("[data-draft-reading] .b-theirs").map(&:text), "a stranger's words are marked as such"
        assert_select "li", 5
        assert_select "[data-draft-read-at]", text: /Conferido às 14:32:05, nos arquivos daquele momento/
      end
      assert_select "[data-step=preview] button[aria-keyshortcuts=p]", text: "Abrir prévia"
      assert_select "[data-step=install] button[aria-keyshortcuts=i]", text: "Instalar como local"
      assert_select "[data-step=install] a[aria-keyshortcuts=n]", text: "Pedir outra"
      assert_select "[data-step=install] a[aria-keyshortcuts=d]", text: "Apagar o rascunho…"
      assert_select "a[aria-keyshortcuts=u]", 0
      assert_no_match drafts.to_s, response.body
      assert_no_match(/--\w|extensions-drafts/, css_select("main").text)
    end
  end

  test "stays at the draft he is at when another changes, lists both, and goes back to the request with Pedir outra" do
    with_drafts do
      draft
      draft("encomendas_demo") { write_package("encomendas_demo") }
      get at("pedidos_demo")
      assert_select "[data-drafts] a", 2
      assert_select "[data-drafts] a[aria-current=page]", text: "pedidos_demo"
      assert_select "[data-draft-reading]", text: /pedidos_demo/

      get "#{PAGE}?pedir=outra"
      assert_select "[data-step=ask][aria-current=step] textarea", text: /skill brain-extension/
      assert_select "[data-drafts] a", 2
      assert_select "[data-drafts] a[aria-current]", 0

      get at("sumiu_demo")
      assert_select "[data-draft-gone]", text: "O rascunho sumiu_demo não está mais aqui."
      get "#{PAGE}?rascunho=../#{@packages.basename}"
      assert_response :success
      assert_select "[data-draft-reading], [data-draft-gone]", 0
    end
  end

  test "says the first problem of one that does not validate, as text, and gives neither preview nor install" do
    with_drafts do
      draft { write_records(files: { "<img src=x onerror=1>.txt" => "x" }) }
      get at("pedidos_demo")
      assert_select "[data-step=validate][aria-current=step] [data-draft-refusal]", text: /<img src=x/
      assert_select "main img", 0
      assert_select "[data-step=validate] li", 0
      assert_select "button[aria-keyshortcuts=p], button[aria-keyshortcuts=i]", 0
      assert_select "a[aria-keyshortcuts=d]"

      write_records and read_packages
      draft
      get at("pedidos_demo")
      assert_select "[data-draft-refusal]", text: /O nome “pedidos_demo” já é do Brain ou de outra extensão/
    end
  end

  test "is asked whether to draw itself again, by what the disk and the preview say, and writes nothing" do
    with_drafts do
      draft
      get at("pedidos_demo")
      root = css_select("[data-controller~=update-job]").first
      assert_equal [ "true", signature ], [ root["data-update-job-live-value"], root["data-update-job-signature-value"] ]
      before = signature
      assert_equal before, signature
      edit_draft { it.sub("1.0.0", "1.1.0") }
      after = signature
      assert_not_equal before, after
      demo_ready
      assert_not_equal after, signature
      assert_no_difference(-> { Event.count }) { get at("pedidos_demo") }
    end
  end

  test "watches what was there before it read: a file changed meanwhile is another signature than the page's" do
    with_drafts do
      draft
      before = signature
      just_before(Brain::Extensions::Declarative::Package, :read) { edit_draft { it.sub("1.0.0", "1.1.0") } }
      get at("pedidos_demo")
      assert_select "[data-draft-refusal]", text: /mudaram enquanto o Brain os lia/
      assert_equal before, css_select("[data-controller~=update-job]").first["data-update-job-signature-value"]
      assert_not_equal before, signature
    end
  end

  test "looks at the disk once an ask for all of the drafts, and once more for the one he is at" do
    with_drafts do
      draft
      draft("encomendas_demo") { write_package("encomendas_demo") }
      looks, count = [], ->(folder, *) { looks << folder.basename.to_s; just_before(Extension::Draft::Stamp, :look, &count) }
      just_before(Extension::Draft::Stamp, :look, &count)
      get "#{PAGE}.json", params: { rascunho: "pedidos_demo" }
      assert_equal %w[ encomendas_demo pedidos_demo pedidos_demo ], looks.sort
    ensure
      DiskFixtures::Seam::HOOKS.delete([ Extension::Draft::Stamp, :look, false ])
    end
  end

  test "says that the drafts' folder cannot be read, and shows what a removal that never ended left" do
    skip "root reads a closed folder" if Process.uid.zero?

    with_drafts do
      draft
      drafts.chmod(0o000)
      [ PAGE, at("pedidos_demo") ].each do |page|
        get page
        assert_response :success
        assert_select "[data-drafts-closed]", text: /não consegue ler a pasta dos rascunhos/
        assert_select "[data-draft-gone], [data-drafts]", 0
      end
      get "#{PAGE}.json"
      assert_equal [], response.parsed_body.dig("data", "drafts")
      drafts.chmod(0o700)

      drafts.join("pedidos_demo").rename(drafts.join(".leaving-pedidos_demo-#{"0" * 16}"))
      get "#{PAGE}?pedir=outra"
      assert_select "[data-drafts] a", text: "pedidos_demo"
      assert_select "[data-drafts-closed]", 0
    ensure
      drafts.chmod(0o700)
    end
  end

  test "says before a removal that there are more files than it looked at" do
    with_drafts do
      crowd = draft.path.join("node_modules").tap(&:mkdir)
      get "#{PAGE}/rascunhos/pedidos_demo/apagar/confirmar"
      assert_select "dialog#draft-removal [data-draft-more]", 0
      200.times { crowd.join("#{it}.js").write("") }
      get "#{PAGE}/rascunhos/pedidos_demo/apagar/confirmar"
      assert_select "dialog#draft-removal [data-draft-more]", text: /Há mais arquivos do que o Brain olhou/
    end
  end

  test "says of an installed draft that is refused no more than it knows, and who opens the preview" do
    with_drafts do
      draft
      install_draft
      edit_draft { "nada" }
      get at("pedidos_demo")
      assert_select "[data-draft-refused]", text: "Você já instalou a versão 1.0.0 a partir deste rascunho, e a instalada fica como está."
      assert_no_match(/não é igual a ele/, response.body)
      get "#{PAGE}?pedir=outra"
      assert_select "[data-step=preview] p", text: /\AO seu agente abre um Brain descartável.+você também abre a prévia por aqui/
    end
  end

  test "installs the draft by the dialog and the second press of any folder, over this page, and comes back to it" do
    with_drafts do
      draft
      post "/configuracoes/extensoes/de-fora", params: { rascunho: "pedidos_demo" }
      assert_match %r{/configuracoes/extensoes/de-fora/\h{32}\?rascunho=pedidos_demo\z}, response.location
      assert_not Extension.exists?(name: "pedidos_demo")
      follow_redirect!
      assert_select "[data-step=validate]"
      assert_select "dialog#extension-offer a[href=?]", at("pedidos_demo"), minimum: 2
      assert_select "dialog#extension-offer [data-offer-unlisted]", text: /ninguém conferiu esta extensão/
      edit_draft { it.sub("1.0.0", "1.1.0") }
      press_dialog
      assert_redirected_to at("pedidos_demo")
      assert_equal "“Demo pedidos_demo” instalada e ligada.", flash[:notice]
      assert_equal "1.0.0", Extension.find_by!(name: "pedidos_demo").version, "what he was shown, whatever the agent wrote since"

      get at("pedidos_demo")
      assert_select "[data-draft-changed]", text: /Você já instalou a versão 1\.0\.0/
      post "/configuracoes/extensoes/de-fora", params: { rascunho: "pedidos_demo" }
      follow_redirect!
      assert_select "dialog#extension-offer [data-update-difference]"
      press_dialog
      get at("pedidos_demo")
      assert_select "[data-step=install][aria-current=step] [data-draft-installed]", text: /na versão 1\.1\.0/
      assert_select "button[aria-keyshortcuts=i]", 0
      assert_select "a[aria-keyshortcuts=u]", text: "Publicar no catálogo…"

      FileUtils.rm_rf(@packages.join("pedidos_demo"))
      get at("pedidos_demo")
      assert_select "[data-draft-broken]", text: /sumiu ou foi mudada/
      assert_select "button[aria-keyshortcuts=i]", text: "Instalar de novo"
    end
  end

  test "says a refusal of the install on this page, and refuses a changed fingerprint and a draft that went" do
    with_drafts do
      draft
      edit_draft { "nada" }
      post "/configuracoes/extensoes/de-fora", params: { rascunho: "pedidos_demo" }
      assert_response :unprocessable_entity
      assert_select "[data-step=install] [data-offer-refusal]"
      post "/configuracoes/extensoes/de-fora", params: { rascunho: "sumiu_demo" }
      assert_select "[data-draft-gone]"
      [ "../fora", "/etc", "" ].each do |name|
        post "/configuracoes/extensoes/de-fora", params: { rascunho: name }
        assert_response :unprocessable_entity
        assert_select "[data-offer-refusal]", text: /Esse rascunho não está mais aqui/
      end

      draft
      post "/configuracoes/extensoes/de-fora", params: { rascunho: "pedidos_demo" }
      token = response.location[/\h{32}/]
      post "/configuracoes/extensoes/de-fora/#{token}/instalar", params: { rascunho: "pedidos_demo", shown: "0" * 64 }
      assert_redirected_to at("pedidos_demo")
      assert_not Extension.exists?(name: "pedidos_demo")
    end
  end

  test "opens one preview of it, says where it stands, that it is of an earlier state, and closes it" do
    with_drafts do
      draft
      2.times { open_preview }
      assert_redirected_to at("pedidos_demo")
      assert_equal %w[ preview ], @spawned
      get at("pedidos_demo")
      assert_select "[data-step=preview][aria-current=step] [data-draft-preview=preparing] button[aria-keyshortcuts=x]", text: "Cancelar"
      demo_says(state: "preparing", step: "package")
      get at("pedidos_demo")
      assert_select "[data-draft-preview]", text: /colocando a extensão da prévia/
      get "/configuracao/inicio"
      assert_select "#demo-standing", text: /colocando a extensão da prévia/

      demo_ready
      get at("pedidos_demo")
      assert_select "[data-draft-preview=ready] form[target=_blank] button[aria-keyshortcuts=p]", text: "Entrar na prévia"
      assert_select "[data-draft-preview-before]", 0
      edit_draft { it.sub("1.0.0", "1.1.0") }
      get at("pedidos_demo")
      assert_select "[data-draft-preview-before]", text: /mudou depois que você abriu esta prévia/
      edit_draft { "nada" }
      get at("pedidos_demo")
      assert_select "[data-draft-reading=refused]"
      assert_select "[data-draft-preview=ready] [data-draft-preview-before]"

      draft("encomendas_demo") { write_package("encomendas_demo") }
      get at("encomendas_demo")
      assert_select "[data-draft-preview=another]", text: /só uma abre por vez/
      assert_select "button[aria-keyshortcuts=x]", text: "Fechar e apagar"
      demo_says(state: "preparing", step: "content")
      get at("encomendas_demo")
      assert_select "[data-draft-preview=another] button[aria-keyshortcuts=x]", text: "Fechar e apagar"
      demo_ready
      open_preview("encomendas_demo")
      assert_match(/só uma abre por vez/, flash[:alert])
      get new_settings_extension_draft_removal_path("encomendas_demo")
      assert_select "[data-draft-preview-goes]", 0
      get new_settings_extension_draft_removal_path("pedidos_demo")
      assert_select "[data-draft-preview-goes]", text: "A prévia dele, que está aberta, fecha junto."
      delete preview_of("encomendas_demo")
      assert_equal "closing", Demo.current.state
      get at("encomendas_demo")
      assert_select "button[aria-keyshortcuts=x]", 0
    end
  end

  test "says why there is no preview, how one ended, and comes back here when it is entered too late" do
    with_drafts do
      draft
      Demo.availability = -> { false }
      get at("pedidos_demo")
      assert_select "[data-draft-preview=none]", text: /falta a parte dela que vem com a instalação/
      assert_select "button[aria-keyshortcuts=p]", 0

      Demo.availability = -> { true }
      { { state: "preparing", step: "package" } => [ "failed", "Tentar de novo" ], { state: "ready", port: 20_123, ends_at: 1.hour.from_now.to_i } => [ "ended", "Abrir outra prévia" ] }.each do |said, (state, button)|
        open_preview
        demo_says(**said)
        let_go
        get at("pedidos_demo")
        assert_select "[data-draft-preview=#{state}] button[aria-keyshortcuts=p]", text: button
        demo_folders.each { FileUtils.rm_rf(it.path) }
      end
      post setup_demo_entry_path, params: { return_to: at("pedidos_demo") }
      assert_redirected_to at("pedidos_demo")
      post setup_demo_entry_path, params: { return_to: "https://forno-demo.example/" }
      assert_redirected_to "/configuracao/inicio"
    end
  end

  test "opens the files the page said were sound, and says so when they are others by then" do
    with_drafts do
      draft
      get at("pedidos_demo")
      shown = css_select("[data-step=preview] input[name=shown]").sole["value"]
      edit_draft { it.sub("1.0.0", "1.1.0") }
      [ shown, nil ].each do |digest|
        post preview_of("pedidos_demo"), params: { shown: digest }.compact
        assert_redirected_to at("pedidos_demo")
        assert_match(/mudou depois que esta página o conferiu, então a prévia não abriu/, flash[:alert])
      end
      assert_empty @spawned
    end
  end

  test "keeps the preview at hand when its draft is gone from the disk, and closes it" do
    with_drafts do
      draft
      open_preview
      demo_ready
      FileUtils.rm_rf(drafts.join("pedidos_demo"))
      [ at("pedidos_demo"), "#{PAGE}?pedir=outra" ].each do |page|
        get page
        assert_select "[data-draft-preview=ready]", text: /O rascunho pedidos_demo não está mais aqui. Esta é a prévia dele, como ele era/
        assert_select "button[aria-keyshortcuts=p]", text: "Entrar na prévia"
        assert_select "button[aria-keyshortcuts=x]", text: "Fechar e apagar"
        assert_select "[data-command=draft-preview]", 0
      end
      delete preview_of("pedidos_demo")
      assert_redirected_to at("pedidos_demo")
      assert_equal "closing", Demo.current.state
    end
  end

  test "explains publishing and gives the request to copy, and asks nothing of anybody" do
    with_drafts do
      draft
      get "#{PAGE}/rascunhos/pedidos_demo/publicar/confirmar"
      assert_select "dialog#draft-publication" do
        assert_select "li", text: /O Brain não publica nada e não abre conta nenhuma/
        assert_select "textarea[readonly][data-clipboard-target=source]", text: /extensão pedidos_demo.*Peça o meu sim antes/m
        assert_select "button[data-action~='clipboard#copy'][aria-keyshortcuts=c]"
        assert_select "form", 0
      end
      assert_not_requested :any, /./
      get "#{PAGE}/rascunhos/sumiu_demo/publicar/confirmar"
      assert_select "dialog#draft-publication textarea", 0
    end
  end

  test "takes the draft away after a dialog of what goes, and refuses when its files are others than it showed" do
    with_drafts do
      draft
      install_draft
      get "#{PAGE}/rascunhos/pedidos_demo/apagar/confirmar"
      assert_select "dialog#draft-removal", text: /Não dá para desfazer/
      assert_select "dialog#draft-removal [data-draft-stays]"
      shown = css_select("dialog#draft-removal input[name=shown]").first["value"]
      edit_draft { "#{it} " }
      post "#{PAGE}/rascunhos/pedidos_demo/apagar", params: { shown: }
      assert_match(/mudou depois que você abriu a tela/, flash[:alert])

      post "#{PAGE}/rascunhos/pedidos_demo/apagar", params: { shown: Extension::Draft.find("pedidos_demo").stamp }
      assert_redirected_to PAGE
      assert_equal "Rascunho pedidos_demo apagado.", flash[:notice]
      assert_empty drafts.children
      assert Extension.exists?(name: "pedidos_demo")
    end
  end

  test "does none of it for a token, whoever speaks through it" do
    with_drafts do
      draft
      reset!
      [ [ :write, nil ], [ :relay, "pode instalar" ] ].each do |scope, quote|
        headers = { "Authorization" => "Bearer #{mcp_token(scope)}", "Accept" => "application/json" }
        [ [ :post, preview_of("pedidos_demo") ], [ :delete, preview_of("pedidos_demo") ], [ :post, "#{PAGE}/rascunhos/pedidos_demo/apagar" ], [ :post, "/configuracoes/extensoes/de-fora" ] ].each do |verb, path|
          public_send(verb, "#{path}.json", params: { rascunho: "pedidos_demo", quote: }.compact, headers:, as: :json)
          assert_includes [ 401, 403, 404 ], response.status, "#{verb} #{path}"
        end
      end
      assert_predicate drafts.join("pedidos_demo"), :directory?
      assert_empty @spawned
      assert_not Extension.exists?(name: "pedidos_demo")

      demo_ready
      %i[ write relay ].each do |scope|
        delete "#{preview_of("pedidos_demo")}.json", headers: { "Authorization" => "Bearer #{mcp_token(scope)}", "Accept" => "application/json" }
        assert_includes [ 401, 403, 404 ], response.status
      end
      assert_equal "ready", Demo.current.state, "nor closes the one he opened"
    end
  end

  private
    def at(name) = "#{PAGE}?rascunho=#{name}"
    def open_preview(name = "pedidos_demo") = post(preview_of(name), params: { shown: Extension::Draft.find(name).reading.package.digest })
    def preview_of(name) = "#{PAGE}/rascunhos/#{name}/previa"

    def signature
      get "#{PAGE}.json", params: { rascunho: "pedidos_demo" }
      response.parsed_body.dig("data", "signature")
    end

    def press_dialog
      form = css_select("dialog form").first
      post form["action"], params: form.css("input[name]").to_h { [ it["name"], it["value"] ] }
    end
end
