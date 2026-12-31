require "test_helper"

# Documentos and the reader (spec/04 §4, E-16, E-17, O-08; the owner's picks B of `documentos` and C of `leitor`) on the
# bakery: the inbox, every original by kind and date, one row per document (L-05), the reader's Original and Resumo
# tabs with what came out of the original, and "Mostrar na pasta", which only shows a file, says when it is gone and
# refuses one that runs. Agent text and the original's own text are escaped, never run.
class DocumentsPagesTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, PdfReading, QueryCounting

  setup do
    @launched = []
    @launcher = Original::InFolder.launcher
    Original::InFolder.launcher = ->(command) { @launched << command }
  end

  teardown { Original::InFolder.launcher = @launcher }

  test "asks for the owner's session before showing documents or a file" do
    [ documents_path, document_path("SRC-0901"), document_download_path("SRC-0901") ].each do |path|
      get path

      assert_response :unauthorized, path
    end

    post document_reveal_path("SRC-0901")
    assert_response :unauthorized
    assert_empty @launched
  end

  test "refuses an agent's token, whatever its scopes, before it reads a page, sends a file or shows one" do
    token = "agente-#{SecureRandom.hex(8)}"
    bearer = { "Authorization" => "Bearer #{token}" }
    json = bearer.merge("Accept" => "application/json")

    Brain::BearerAuth.with_tokens(token => { scopes: %w[ read write ] }) do
      [
        -> { get document_download_path("SRC-0901", format: :json), headers: bearer },
        -> { get document_download_path("SRC-0901"), headers: json },
        -> { post document_reveal_path("SRC-0901", format: :json), headers: bearer },
        -> { post document_reveal_path("SRC-0901"), headers: json },
        -> { post document_rereading_path("SRC-0901"), headers: json },
        -> { get documents_path(format: :json), headers: bearer },
        -> { get document_path("SRC-0901"), headers: json }
      ].each do |request|
        request.call

        assert_response :forbidden, request.inspect
        assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
        assert_not_includes response.body, "Caio-demo"
      end
    end

    assert_empty @launched
  end

  test "opens on the inbox, the newest first, each with where it stands" do
    sign_in_as_owner
    get documents_path

    assert_response :success
    assert_select "h1", count: 1, text: "Documentos"
    assert_select "header p", text: "2 na caixa de entrada · 5 originais · 5 novos. Cada original tem um código SRC e abre no leitor."
    assert_select "nav a.tab-active[aria-current=page]", text: /Caixa de entrada\s+2/
    assert_select "nav a[href=?]", "/documentos?aba=todos", text: /Todos os originais\s+5/
    assert_equal %w[ SRC-0904 SRC-0905 ], css_select("[data-inbox] [data-document]").map { it["data-document"] }
    assert_select "[data-document=SRC-0904]" do
      assert_select ".badge", text: "Slack"
      assert_select "a[href=?]", "/documentos/SRC-0904", text: "slack-forno-e-farinha.md"
      assert_select "span", text: "esperando o agente"
      assert_select "span", text: "hoje"
    end
    assert_no_broken_text
  end

  test "says the inbox is empty when the agent has read everything" do
    acting_as(:owner) { originals(:slack_forno, :manual_forno).each { it.discard(reason: "Enviei por engano") } }
    sign_in_as_owner
    get documents_path

    assert_select "[data-inbox-empty]", text: "✓ Caixa vazia: tudo o que chegou já foi lido pelo agente."
  end

  test "lists every original, the newest first, one row per document with its summary's title (L-05)" do
    decisions(:forno_misto).update!(source: "SRC-0901")
    tasks(:orcamento_forno).update!(source: "SRC-0901")
    sign_in_as_owner
    get documents_path(aba: "todos")

    assert_response :success
    assert_equal %w[ SRC-0904 SRC-0905 SRC-0901 SRC-0903 SRC-0902 ], css_select("[data-originals] [data-document]").map { it["data-document"] }
    assert_select "[data-originals] [data-document=SRC-0901]", count: 1
    assert_select "[data-originals] a", text: "reuniao-da-obra.md", count: 0
    assert_select "[data-document=SRC-0901]" do
      assert_select "td .badge", text: "reunião"
      assert_select "a[href=?]", "/documentos/SRC-0901", text: "Reunião da obra"
      assert_select "td", text: "qui 10/12"
      assert_select "a[href=?]", "/documentos/SRC-0901/mostrar-na-pasta", count: 0
      assert_select "a.b-code[href=?]", "/planejamento/PROJ-91", text: "PROJ-91"
      assert_select "button", text: "Mostrar na pasta"
    end
    assert_equal [ "qui 10/12", "2", "2" ], css_select("[data-document=SRC-0901] td.text-sm").map { it.text.strip }
    assert_select "[data-document=SRC-0904] .badge", text: "na caixa de entrada"
  end

  test "lists only the newest originals, and says how many there are in all" do
    sign_in_as_owner
    get documents_path(aba: "todos")
    assert_select "[data-originals-limited]", count: 0

    with_listing_limit(2) { get documents_path(aba: "todos") }
    assert_equal %w[ SRC-0904 SRC-0905 ], css_select("[data-originals] [data-document]").map { it["data-document"] }
    assert_select "[data-originals-limited]",
      text: "Mostrando os 2 mais novos de 5. Para os outros, filtre por tipo ou abra o código em Ir para."
  end

  # The news are drawn beside the inbox alone; the other tab says only how many there are (P10-04).
  test "reads no document for the news on the tab that does not show them" do
    get dev_session_path
    asked = []
    counter = ->(*, payload) { asked << payload[:sql] if payload[:sql].start_with?(%(SELECT "originals".*)) }

    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get documents_path(aba: "todos") }

    assert_select "header p", text: /5 novos/
    assert_equal 1, asked.size
  end

  test "filters the originals by the kinds there are" do
    sign_in_as_owner
    get documents_path(aba: "todos", tipo: "documents")

    assert_equal [ "Todos", "Slack", "reunião", "documento" ], css_select("[role=group] a").map { it.text.strip }
    assert_select "[role=group] a.btn-active[aria-current=true]", text: "documento"
    assert_equal %w[ SRC-0905 SRC-0903 SRC-0902 ], css_select("[data-originals] [data-document]").map { it["data-document"] }

    get documents_path(aba: "todos", tipo: "images")
    assert_select "[data-originals-empty]", text: "Nenhum original deste tipo. Ver todos os originais" do
      assert_select "[data-next-step] a[href=?]", "/documentos?aba=todos"
    end
  end

  test "teaches where originals come from before there is any" do
    Evidence.update_all(original_id: nil)
    [ ArtifactPerson, Artifact, ActiveStorage::Attachment, Original ].each(&:delete_all)
    sign_in_as_owner
    get documents_path

    assert_select "[data-documents-empty] h2", text: "Nenhum original ainda"
    assert_select "nav.tabs", count: 0
  end

  test "reads a processed document on its summary, beside what came out of it and what it is linked to" do
    decisions(:forno_misto).update!(source: "SRC-0901")
    tasks(:orcamento_forno).update!(source: "SRC-0901")
    sign_in_as_owner
    get document_path("SRC-0901")

    assert_response :success
    assert_select "h1", count: 1, text: "SRC-0901 · Reunião da obra"
    assert_select "header p", text: "reunião · qui 10/12 · 2 pessoas · enviado por você"
    assert_select "nav a.tab-active[href=?]", "/documentos/SRC-0901?aba=resumo", text: "Resumo"
    assert_select "nav a[href=?]", "/documentos/SRC-0901?aba=original", text: "Original"
    assert_select "[data-reader-tab=resumo]" do
      assert_select "p", text: "Escrito pelo agente · tratado como texto não confiável"
      assert_select "[data-summary] strong", count: 0
      assert_select "[data-summary]", text: /Caio-demo mostrou o \*\*cronograma\*\*/
    end
    assert_select "[data-facts]" do
      assert_select "[data-facts-kind=decisions] [data-fact=DEC-0902]", text: /Usar um forno misto/
      assert_select "[data-facts-kind=tasks] [data-fact=TASK-0903] .badge", text: "[observado]"
      assert_select "p", text: "Cada um aponta para SRC-0901."
    end
    assert_select "[data-links]" do
      assert_equal %w[ Caio-demo Marina-demo ], css_select("a.badge").map(&:text)
      assert_select "a.b-code[href=?]", "/planejamento/PROJ-91", text: "PROJ-91"
    end
    assert_select "form[action=?] button[aria-keyshortcuts=p]", "/documentos/SRC-0901/mostrar-na-pasta", text: "Mostrar na pasta"
    assert_select "a[href=?][aria-keyshortcuts=b][download]", "/documentos/SRC-0901/baixar", text: "Baixar"
  end

  test "reads the original's own text on the Original tab, and opens an inbox original there" do
    sign_in_as_owner
    get document_path("SRC-0901", aba: "original")

    assert_select "[data-reader-tab=original] [data-original-text]", text: /Caio-demo apresentou o cronograma da reforma da cozinha\./

    get document_path("SRC-0904")
    assert_select "header p", text: "Slack · seg 14/12 · 0 pessoas · instantâneo, pelo agente · na caixa de entrada"
    assert_select "[data-reader-tab=original] [data-original-text]", text: /a massa madre está pronta para amanhã/
    assert_select "[data-facts] p", text: "Nada extraído ainda: o agente ainda não leu este original."

    get document_path("SRC-0904", aba: "resumo")
    assert_select "[data-summary-empty]", text: /Ainda sem resumo/
  end

  test "escapes the agent's summary and the original's text, and never renders a web page or a script" do
    artifacts(:obra).update!(summary: "## Resumo\n<script>alert('resumo')</script> e <img src=x onerror=alert(1)> SRC-0902")
    page = capture("<script>alert('original')</script>\n<b>negrito</b>", filename: "pagina.html")
    note = capture("<script>alert('nota')</script>\n\e[31mvermelho\e[0m \u202Eao contrário", filename: "nota.md")
    sign_in_as_owner

    get document_path("SRC-0901")
    assert_select "[data-summary] script", count: 0
    assert_select "[data-summary] img", count: 0
    assert_includes response.body, "&lt;script&gt;alert(&#39;resumo&#39;)&lt;/script&gt;"
    assert_select "[data-summary] a.b-code[href=?]", "/documentos/SRC-0902", text: /SRC-0902/

    get document_path(page.code)
    assert_select "[data-original-text]", count: 0
    assert_select "[data-original-empty]", text: /não tem texto extraído/
    assert_no_match(/alert\('original'\)|negrito/, response.body)

    get document_path(note.code)
    assert_select "[data-original-text] script", count: 0
    assert_includes response.body, "&lt;script&gt;alert(&#39;nota&#39;)&lt;/script&gt;"
    assert_select "[data-original-text]", text: /vermelho ao contrário/
    assert_no_match(/\e|\u202E/, response.body)
  end

  test "answers 404 for an original Brain does not hold or a code of another kind" do
    sign_in_as_owner

    [ "/documentos/SRC-9999", "/documentos/TASK-0901", "/documentos/SRC-9999/baixar" ].each do |path|
      get path

      assert_response :not_found, path
    end

    post "/documentos/SRC-9999/mostrar-na-pasta"
    assert_response :not_found
    assert_empty @launched
  end

  test "Mostrar na pasta shows the file selected in its folder, inert, and says so" do
    sign_in_as_owner
    path = Original::InFolder.new(originals(:reuniao_obra)).path

    Brain::Platform.as("apple_silicon") { post document_reveal_path("SRC-0901"), headers: { "Referer" => document_url("SRC-0901") } }
    assert_redirected_to document_url("SRC-0901")
    assert_equal [ [ "open", "-R", path ] ], @launched

    Brain::Platform.as("linux") { post document_reveal_path("SRC-0901") }
    assert_equal [ "xdg-open", File.dirname(path) ], @launched.last

    follow_redirect!
    assert_select "#toasts .alert", text: /A pasta abriu com SRC-0901\. O Brain só mostra o arquivo; nunca o abre nem o executa\./
  end

  test "Mostrar na pasta says the file is missing when it left its folder" do
    File.delete(Original::InFolder.new(originals(:manual_forno)).path)
    sign_in_as_owner

    get document_path("SRC-0905")
    assert_select "[data-reveal=missing]" do
      assert_select "button[disabled]", text: "Mostrar na pasta"
      assert_select ".badge", text: "o arquivo não está na pasta"
    end
    assert_select "[data-original-empty]", text: /não está mais na pasta/
    assert_select "a", text: "Baixar", count: 0

    get documents_path(aba: "todos")
    assert_select "[data-document=SRC-0905] [data-reveal=missing]", text: /o arquivo não está na pasta/
    assert_select "[data-document=SRC-0901] [data-reveal]", count: 0

    post document_reveal_path("SRC-0905")
    assert_empty @launched
    follow_redirect!
    assert_select "#toasts .alert-error", text: /O arquivo de SRC-0905 não está mais na pasta/
  end

  test "says why a PDF was not read, and reads it again only when he asks" do
    with_a_cache_that_outlives_a_restart do
      pdf = capture(BakeryPdf.bytes(BakeryPdf::BUDGET), filename: "orcamento.pdf")
      sign_in_as_owner
      get document_path(pdf)
      assert_select "[data-command=reread]", 0, "nobody tried to read it"

      with_a_reader("Process.kill(:XCPU, $$); sleep") do
        assert_equal :pdf_time, Original::Text.new(pdf).tap(&:slice).missing_reason, "the kernel's processor signal, not the wall's"
      end
      get document_path(pdf)
      assert_select "[data-original-empty]", text: /passou de 30 segundos de processamento/
      assert_select "button[data-command=reread][aria-keyshortcuts=l]", text: "Ler de novo"

      with_a_reader("print 'memory'") { post document_rereading_path(pdf) }
      follow_redirect!
      assert_select "#toasts .alert-error", text: /ainda não deu para ler/
      assert_select "[data-original-empty]", text: /pediu mais de 256 MB de memória/

      begin
        Original::PdfText::TURN.push(true)
        post document_rereading_path(pdf)
        follow_redirect!
        assert_select "#toasts .alert-error", text: /está lendo outro PDF/
        assert_select "[data-command=reread]", 1, "and what was known of it stays"
      ensure
        Original::PdfText::TURN.clear
      end

      post document_rereading_path(pdf)
      follow_redirect!
      assert_select "#toasts", text: /o Brain leu o PDF desta vez/
      assert_select "[data-command=reread]", 0
      assert_match "Orçamento da reforma", Original::Text.new(pdf).slice.text
    end
  end

  test "reads a PDF again for the owner alone, and starts nothing for a token" do
    pdf = capture(BakeryPdf.bytes(BakeryPdf::BUDGET), filename: "orcamento.pdf")
    started = File.join(Dir.tmpdir, "leitor-comecou-#{$PROCESS_ID}")
    with_a_reader("File.write(#{started.dump}, $$.to_s); sleep") do
      Brain::BearerAuth.with_tokens({ "agente-escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
          "rotina" => { client_id: "auto-sync", scopes: %w[ read write ] } }) do
        [ "agente-escrita", "rotina" ].each do |token|
          post document_rereading_path(pdf, format: :json), headers: { "Authorization" => "Bearer #{token}" }

          assert_response :forbidden, token
          assert_equal "forbidden_presence", response.parsed_body.dig("error", "code"), token
        end
      end
      assert_not File.exist?(started), "no reader started for what a token asked"
      # And no command carries it: an agent would ask without end (ADR-0026 item 7, the owner in person alone).
      assert_empty Brain::Commands::Catalog.declarations.select { it.controller_path == "documents/rereadings" }
    end
  ensure
    FileUtils.rm_f(started)
  end

  test "does not read a PDF again that the agent already transcribed, and says so" do
    pdf = capture(BakeryPdf.bytes(BakeryPdf::SCAN), filename: "cardapio.pdf")
    Brain::BearerAuth.with_tokens("agente-escrita" => { client_id: "claude-code", scopes: %w[ read write ] }) do
      post document_artifact_path(pdf, format: :json), headers: { "Authorization" => "Bearer agente-escrita", "Content-Type" => "application/json" },
        params: { kind: "documento", title: "Cardápio", text: "Panetone de fermentação natural.", prov: "doc" }.to_json
      assert_response :created
    end
    sign_in_as_owner

    post document_rereading_path(pdf)
    follow_redirect!
    assert_select "#toasts", text: /o agente já transcreveu este arquivo/
    assert_equal "Panetone de fermentação natural.", pdf.reload.extracted_text, "the agent's words stand, and nothing was read"
  end

  test "refuses to hand the system a file that runs, and still gives a copy of it" do
    script = capture("#!/bin/sh\necho oi\n", filename: "instalar.command")
    sign_in_as_owner

    get document_path(script.code)
    assert_select "[data-reveal=executable]" do
      assert_select "button[disabled]", text: "Mostrar na pasta"
      assert_select ".badge", text: "arquivo que roda: use Baixar"
    end
    assert_select "[data-original-empty]", text: /é um arquivo que roda .* Use Baixar para ter uma cópia\./
    assert_select "[data-original-empty]", text: /Mostrar na pasta/, count: 0

    get documents_path(aba: "todos")
    assert_select "[data-document=#{script.code}] [data-reveal=executable]" do
      assert_select "button[disabled]", text: "Mostrar na pasta"
    end

    post document_reveal_path(script.code)
    assert_empty @launched
    follow_redirect!
    assert_select "#toasts .alert-error", text: /#{script.code} é um arquivo que roda .* o Brain não o entrega ao sistema/

    get document_download_path(script.code)
    assert_response :success
    assert_equal "application/octet-stream", response.media_type
    assert_equal "#!/bin/sh\necho oi\n", response.body
  end

  test "Baixar sends a copy as an attachment of no type a browser would render or run" do
    page = capture("<script>alert(1)</script>", filename: "pagina.html")
    sign_in_as_owner

    get document_download_path("SRC-0901")
    assert_response :success
    assert_equal "application/octet-stream", response.media_type
    assert_match(/\Aattachment; filename="reuniao-da-obra.md"/, response.headers["Content-Disposition"])
    assert_equal file_fixture("reuniao-da-obra.md").binread, response.body.b

    get document_download_path(page.code)
    assert_equal "application/octet-stream", response.media_type
    assert_match(/\Aattachment/, response.headers["Content-Disposition"])

    File.delete(Original::InFolder.new(originals(:manual_forno)).path)
    get document_download_path("SRC-0905")
    assert_redirected_to document_url("SRC-0905")
  end

  test "renders the lists and the reader in the same number of queries however many originals there are" do
    sign_in_as_owner
    paths = [ documents_path, documents_path(aba: "todos"), document_path("SRC-0901") ]
    # The shell reads the memory setup once per change, so each page is read once before it is counted.
    measure = -> { paths.map { |path| get(path) && queries_in { get path } } }

    add = ->(original, decisions) do
      capture("Ata #{original} da obra", filename: "ata-#{original}.md", kind: "meetings")
      acting_as(:agent) do
        Artifact.write(original:, kind: "documento", title: "Lido", people: [ "marina-demo" ], projects: [ "PROJ-91" ], **provenance_of(:agent))
        decisions.each { Decision.make(title: it, decided_by: [ "eu" ], **provenance_of(:agent).merge(source: "SRC-0901")) }
      end
    end

    add.call("SRC-0904", [ "Panetone só por encomenda" ])
    before = measure.call
    add.call("SRC-0905", [ "Rabanada todo sábado", "Pão de mel na vitrine" ])
    2.times { capture("Orçamento #{it} da reforma", filename: "orcamento-#{it}.md") }

    assert_equal before, measure.call
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def with_listing_limit(limit)
      listing = Original::Listing.method(:new)
      Original::Listing.define_singleton_method(:new) { |**options| listing.call(**options, limit:) }
      yield
    ensure
      Original::Listing.singleton_class.remove_method(:new)
    end

    def capture(content, filename:, **options)
      acting_as(:owner) { Original.capture(io: StringIO.new(content), filename:, **options) }
    end
end
