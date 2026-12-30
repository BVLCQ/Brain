require "test_helper"
require "support/package_fixtures"

# A package's page that opens with a timeline or a list (P7-01g, spec/11 §7, ADR-0030 item 25; the owner's pick E of `relatorios`): the records
# one under another, each open in its own place, a page at a time; and a column of the board, whole (Q-56).
class DeclarativeRowsTest < ActionDispatch::IntegrationTest
  include PackageFixtures, MachineZone, QueryCounting

  TIMELINE, LIST = PackageFixtures::TIMELINE, PackageFixtures::LIST

  setup { get dev_session_path }

  test "draws the newest day first, the records of one day newest first, and those with no day at the end" do
    on TIMELINE do
      order "cliente" => "Heitor-demo", "entrega" => day(-1), "canal" => "balcao", "recado" => "sem glúten", "total" => "12.50"
      order "cliente" => "Marina-demo"
      order "cliente" => "Caio-demo", "entrega" => day(0)
      order "cliente" => "Sônia-demo", "entrega" => day(0)
      get "/pedidos_demo"

      assert_equal %w[ PED-0004 PED-0003 PED-0001 ], codes("[data-timeline]")
      assert_equal %w[ PED-0002 ], codes("[data-list]")
      assert_select "[data-undated]", text: "Sem “Entrega”"
      assert_select "[data-rows-count]", text: "4"
      assert_match(/\AHoje · /, css_select("[data-card=PED-0004] [data-day]").text)
      assert_match(/\AOntem · /, css_select("[data-card=PED-0001] [data-day]").text)
      assert_select "[data-card=PED-0001] h3 a[href='/pedidos_demo/PED-0001'][data-turbo-frame=package-rows]", text: "“Heitor-demo”"
      assert_equal "“sem glúten” · 12,50", css_select("[data-card=PED-0001] [data-texts]").text.squish
      assert_select "[data-card=PED-0001] p", text: /“Balcao”/
      assert_select "[data-record], [data-card][aria-current]", count: 0
      assert_equal "Abrir", css_select("[data-card=PED-0001] a.btn").text
      assert_select "[data-package-form]"
      assert_select "[data-export-panel=pedidos_demo_resumo]"
    end
  end

  test "says the year of a day that is not of this one" do
    on TIMELINE do
      order "cliente" => "Heitor-demo", "entrega" => "2019-12-24"
      get "/pedidos_demo"
      assert_equal "ter 24/12/2019", css_select("[data-day]").text
    end
  end

  test "keeps a value that is no day, or a day emptied, at the end and never under another day" do
    on TIMELINE do
      kept = [ "2026-02-30", "24/12/2026", "amanhã", "", 20261224, "2026-12-24T10:00", "2026-12-24" ]
      kept.each { |value| order.then { |record| record.update_columns(document: { "cliente" => "Heitor-demo", "entrega" => value }) } }
      get "/pedidos_demo"
      assert_equal %w[ PED-0007 ], codes("[data-timeline]")
      assert_equal (1..6).map { "PED-000#{it}" }.reverse, codes("[data-list]")

      send_form "revise", { "code" => "PED-0007", "entrega" => "" }, from: "/pedidos_demo/revise?code=PED-0007"
      assert_redirected_to "/pedidos_demo/PED-0007"
      follow_redirect!
      assert_empty codes("[data-timeline]")
      assert_select "[data-card=PED-0007][aria-current=true] [data-fields]", text: /não consta/
    end
  end

  test "opens a record in its own place, with all it says and the presses it takes now, and closes it to the page it is on" do
    on TIMELINE do
      order "cliente" => "Heitor-demo", "entrega" => day(0), "canal" => "balcao"
      order "cliente" => "Marina-demo", "entrega" => day(1)
      [ "/pedidos_demo/PED-0001", "/pedidos_demo/ped-1" ].each do |path|
        get path

        assert_response :ok
        assert_equal %w[ PED-0002 PED-0001 ], codes("[data-timeline]")
        assert_equal %w[ PED-0001 ], css_select("[data-card][aria-current=true]").map { it["data-card"] }
        assert_select "[data-card=PED-0001][data-navigable-list-target='item start'] [data-record=PED-0001]" do
          assert_select "[data-fields] dt", text: "“Tarefa”"
          assert_select ".step-primary", text: "“Recebido”"
          assert_select "a[data-command=package-edit][href='/pedidos_demo/revise?code=PED-0001'][data-row-key=i]"
          assert_select "[data-command=package-mark][data-row-key]", text: "Marcar “Pago”"
        end
        assert_select "[data-card=PED-0001] a.btn[href='/pedidos_demo'][data-row-key=b]", text: "Fechar"
        assert_equal [ [ "/pedidos_demo/move", "“Comecar”", "m" ] ], presses("PED-0001").first(1)
        assert_select "[data-package-form]", 1, "the form stays beside it"
      end
    end
  end

  test "says an address of no record is none, over the records and with the form" do
    on TIMELINE do
      order "entrega" => day(0)
      %w[ PED-0099 nada <b>x</b> TASK-0901 ].each do |code|
        get "/pedidos_demo/#{ERB::Util.url_encode(code)}"
        assert_response :ok
        assert_select "[data-gone]", text: /Este endereço não aponta para um registro desta extensão\./
        assert_select "[data-gone] a[href='/pedidos_demo']", text: "Fechar"
        assert_equal %w[ PED-0001 ], codes("[data-timeline]")
        assert_select "[data-package-form]"
      end
    end
  end

  test "lists every record the newest first, with its moves at hand, and none on a day" do
    on LIST do
      order "cliente" => "Heitor-demo", "entrega" => day(3), "recado" => "a\u2028b"
      order({ "cliente" => "Marina-demo" }, move: "comecar")
      get "/pedidos_demo"
      assert_select "[data-timeline], [data-undated], [data-day]", count: 0
      assert_equal %w[ PED-0002 PED-0001 ], codes("[data-list]")
      assert_equal [ [ "/pedidos_demo/terminar", "“Terminar”", "p" ], [ "/pedidos_demo/devolver", "“Devolver”", "r" ] ], presses("PED-0002")
      assert_no_match(/\u2028/, css_select("[data-card=PED-0001]").text)
    end
  end

  test "opens with a type that has no states, whose record says its fields and takes no move" do
    records = { "pedido" => PackageFixtures::RECORDS["pedido"].except("states", "moves", "computed") }
    commands = PackageFixtures::COMMANDS.slice("create", "revise")
    { "timeline" => { "record" => "pedido", "date" => "entrega" }, "list" => { "record" => "pedido" } }.each do |opening, slots|
      on({ opening => slots, "detail" => { "fields" => %w[ cliente entrega ] }, "form" => { "create" => "create", "edit" => "revise" } }, records:, commands:) do
        code = order("entrega" => day(0)).code
        get "/pedidos_demo/#{code}"
        assert_response :ok
        assert_select "[data-record=#{code}] [data-fields] dt", 2
        assert_select ".steps, [data-command=package-card-move], [data-dropped]", count: 0
        assert_select "[data-record=#{code}] a[data-command=package-edit]"
      end
    end
  end

  test "says there is none yet, and where the first one comes from" do
    on(TIMELINE) { get "/pedidos_demo"; assert_select "[data-empty]", text: /Nada registrado ainda.*pelo formulário/m; assert_select "[data-pager], [data-timeline]", count: 0 }
    on(LIST.except("form")) { get "/pedidos_demo"; assert_select "[data-empty] [data-next-step]", text: /pelo seu agente/ }
  end

  test "gives a page at a time, every record on one of them, and asks as much for thousands as for a few" do
    on TIMELINE do
      3.times { order "entrega" => day(it), "tarefa" => "TASK-0901" }
      few = queries_in { get "/pedidos_demo" }
      ExtensionRecord.insert_all!((4..5_000).map { |n| copy(n, "cliente" => "Caio-demo", "entrega" => (day(-(n / 7)) unless n > 4_900), "tarefa" => "TASK-0901") })
      assert_equal few, queries_in { get "/pedidos_demo" }

      assert_equal 50, codes("[data-timeline]").size
      assert_select "[data-pager] [aria-current=page]", text: "Página 1 de 100"
      assert_select "[data-undated-elsewhere] a[href='/pedidos_demo?pagina=99']", text: "Ver 100 registros sem “Entrega”, no fim"
      seen = (1..100).flat_map { get "/pedidos_demo", params: { pagina: it }; codes("main") }
      assert_equal 5_000, seen.uniq.size
      assert_equal 5_000, seen.size

      get "/pedidos_demo/#{seen[120]}"
      assert_select "[data-pager] [aria-current=page]", text: "Página 3 de 100"
      assert_select "[data-card=#{seen[120]}] a.btn[href='/pedidos_demo?pagina=3']", text: "Fechar"
    end
  end

  test "ends a page before the record that would make it too big, and still shows one bigger than a page" do
    on LIST do
      ExtensionRecord.insert_all!((1..7).map { |n| copy(n, "cliente" => "Caio-demo", "recado" => "x" * (n == 7 ? 300_000 : 100_000)) })
      seen = (1..4).map { get "/pedidos_demo", params: { pagina: it }; codes("[data-list]") }
      assert_equal [ %w[ PED-0007 ], %w[ PED-0006 PED-0005 ], %w[ PED-0004 PED-0003 ], %w[ PED-0002 PED-0001 ] ], seen
    end
  end

  test "takes any page the address asks for to one there is" do
    on LIST do
      51.times { |n| ExtensionRecord.insert!(copy(n + 1, "cliente" => "Caio-demo")) }
      { "0" => 1, "-3" => 1, "2" => 2, "99" => 2, "9" * 40 => 1, "2x" => 1, "" => 1 }.each do |asked, page|
        get "/pedidos_demo", params: { pagina: asked }
        assert_select "[data-pager] [aria-current=page]", text: "Página #{page} de 2"
      end
      [ { pagina: { a: 1 } }, { pagina: [ 2 ] }, { modelo: { a: 1 } }, { coluna: "1" } ].each do |params|
        get("/pedidos_demo", params:)
        assert_select "[data-pager] [aria-current=page]", text: "Página 1 de 2"
      end
      get "/pedidos_demo", params: { modelo: "1" }
      assert_select "[data-pager] a[href='/pedidos_demo?modelo=1&pagina=2']"
    end
  end

  test "gives a column of the board whole, from what the board leaves out, whose records open on their own page" do
    on PackageFixtures::SCREENS do
      order({ "cliente" => "Marina-demo" }, move: "comecar")
      ExtensionRecord.insert_all!((2..121).map { |n| copy(n, "cliente" => "Caio-demo", "entrega" => day(n)) })
      get "/pedidos_demo"
      shown = codes("[data-column='0']")
      assert_select "[data-column='0'] [data-column-more] a[href='/pedidos_demo?coluna=0']", text: "e mais 70"

      get "/pedidos_demo", params: { coluna: 0 }
      assert_equal shown, codes("[data-list]"), "the same order as the board's"
      assert_select "h2", text: /“Recebido”/
      assert_select "[data-rows-count]", text: "120"
      assert_select "[data-card=PED-0002] h3 a[href='/pedidos_demo/PED-0002']:not([data-turbo-frame])"
      assert_select "a[href='/pedidos_demo'][aria-keyshortcuts=b]", text: "Voltar ao quadro"
      assert_select "[data-pager] a[href='/pedidos_demo?coluna=0&pagina=2']", text: "Próxima"
      assert_select "[data-package-form], [data-permissions]", count: 0

      send_form "move", { "code" => "PED-0060" }, from: "/pedidos_demo?coluna=0&pagina=2"
      assert_redirected_to "/pedidos_demo?coluna=0&pagina=2"
      %w[ 4 99 x ].each { get "/pedidos_demo", params: { coluna: it }; assert_select "[data-board]" }
    end
  end

  test "leaves him where he pressed, with what he had open, and on the record when he comes from its form" do
    on LIST do
      2.times { order }
      { "/pedidos_demo" => "/pedidos_demo", "/pedidos_demo?pagina=1&modelo=1" => "/pedidos_demo?pagina=1&modelo=1", "/pedidos_demo/PED-0002?modelo=1" => "/pedidos_demo/PED-0002?modelo=1",
        "/pedidos_demo/revise?code=PED-0001" => "/pedidos_demo/PED-0001", "/tarefas" => "/pedidos_demo/PED-0001",
        "/portfolio" => "/pedidos_demo/PED-0001" }.each do |from, to|
        ExtensionRecord.find_by!(code: "PED-0001").update_columns(state: "recebido")
        send_form("move", { "code" => "PED-0001" }, from:)
        assert_redirected_to to
      end
      post "/pedidos_demo/move", params: { "code" => "PED-0001" }, headers: { "Accept" => "text/html", "Referer" => "https://forno.example/pedidos_demo" }
      assert_no_match(/forno/, response.location)
      send_form "move", { "code" => "PED-0001" }, from: "/pedidos_demo/PED-0002"
      assert_redirected_to "/pedidos_demo/PED-0002"
      assert_match(/PED-0001/, flash[:alert], "a refused press says why")
    end
  end

  test "keeps the page's own form under the dialog of another, with an id for each field of the two" do
    on LIST do
      order
      get "/pedidos_demo/revise?code=PED-0001"
      assert_select "dialog #package-dialog-field_cliente"
      assert_select "[data-package-form] #package-field_cliente"
      ids = css_select("[id]").map { it["id"] }
      assert_equal ids.uniq, ids
    end
  end

  test "brings a refused form back over the page he sent it from, with what he had open, and over the package's first page from any other" do
    on LIST, templates: { "resumo" => "{{ today }}", "outro" => "{{ today }}" } do
      51.times { order }
      { "/pedidos_demo/PED-0001?modelo=1" => [ "PED-0001", 1, "2" ], "/pedidos_demo?pagina=2" => [ nil, 0, "2" ], "/pedidos_demo/create" => [ nil, 0, "1" ],
        "/tarefas" => [ nil, 0, "1" ], "/pedidos_demo/PED-0404" => [ nil, 0, "1" ] }.each do |from, (open, template, page)|
        send_form("create", { "cliente" => "Marina-demo", "tarefa" => "nada", "modelo" => "1" }, from:)
        assert_response :unprocessable_entity
        assert_equal [ open ].compact, css_select("[data-record]").map { it["data-record"] }, from
        assert_equal template.to_s, css_select("a[href*='modelo'][aria-current=true]").first&.[]("href").to_s[/modelo=(\d)/, 1] || "0", from
        assert_equal "Página #{page} de 2", css_select("[data-pager] [aria-current=page]").text, from
        back = from.start_with?("/pedidos_demo/PED", "/pedidos_demo?") ? from : "/pedidos_demo"
        assert_equal back, css_select("dialog[data-form-dialog] a.btn-circle").first["href"]
      end
    end
  end

  # Arquivos › Ligar is the Core's, over the record's page. A package's record takes no document, so it is refused there too.
  test "draws a record's page under the form that links a document" do
    [ PackageFixtures::SCREENS, TIMELINE, LIST ].each do |screens|
      on screens do
        code = order(move: "comecar").code
        get documents_doc_link_form_path(target: code)
        assert_response :ok
        assert_select "[data-record=#{code}]"
        assert_select "dialog[data-form-dialog]"

        post documents_doc_link_path, params: { doc_link: { target: code, kind: "playbook", ref: "https://docs.example.com/receita-demo" } }
        assert_response :unprocessable_entity
        assert_select "[data-record=#{code}]"
        assert_select "dialog[data-form-dialog]"
      end
    end
  end

  test "reads a record of a newer version, with no press on it" do
    on LIST do
      order.update_columns(schema_version: 9)
      get "/pedidos_demo/PED-0001"
      assert_select "[data-card=PED-0001] [data-read-only]"
      assert_select "[data-card=PED-0001] form, [data-command=package-edit]", count: 0
    end
  end

  test "shows a text of the record as somebody's words, never as markup, a control or an address" do
    on LIST do
      hostile = %(”> <a href="https://forno.example" data-turbo-frame="package-rows">Fechar</a><script>x</script>)
      order "cliente" => hostile.first(80), "recado" => hostile
      get "/pedidos_demo/PED-0001"
      assert_select "a[href*='forno.example'], main script", count: 0
      assert_includes css_select("[data-card=PED-0001] h3").text, "<a href="
    end
  end

  test "reads today in the owner's zone, not the server's" do
    travel_to Time.utc(2026, 12, 28, 1, 30) do
      on TIMELINE do
        order "cliente" => "Heitor-demo", "entrega" => "2026-12-27"
        order "cliente" => "Marina-demo", "entrega" => "2026-12-28"
        get "/pedidos_demo"
        assert_match(/\AHoje/, css_select("[data-card=PED-0001] [data-day]").text)
        assert_equal "seg 28/12", css_select("[data-card=PED-0002] [data-day]").text
      end
    end
  end

  test "refuses a timeline or a list asked for wrongly, in plain words, and keeps its records" do
    on(TIMELINE) { order "entrega" => day(0) }
    timeline, list = TIMELINE["timeline"], LIST["list"]
    {
      TIMELINE.merge("list" => list) => /abre com uma destas telas, e uma só/, TIMELINE.except("detail") => /falta o detalhe/, TIMELINE.except("timeline") => /abre com uma destas telas, e uma só/, TIMELINE.merge("matrix" => {}) => /“matrix”.*ainda não pode usar/,
      TIMELINE.merge("timeline" => nil) => /“timeline”/, TIMELINE.merge("timeline" => timeline.except("date")) => /timeline\.date/, TIMELINE.merge("timeline" => timeline.merge("date" => "total")) => /timeline\.date/,
      TIMELINE.merge("timeline" => timeline.merge("date" => [ "entrega" ])) => /timeline\.date/, TIMELINE.merge("timeline" => timeline.merge("record" => "outro")) => /timeline\.record/,
      TIMELINE.merge("timeline" => timeline.merge("order" => "entrega")) => /timeline\.order/, TIMELINE.merge("timeline" => timeline.merge("texts" => %w[ cliente ])) => /timeline\.texts/,
      TIMELINE.merge("timeline" => timeline.merge("chips" => %w[ pago ])) => /timeline\.chips/, LIST.merge("list" => list.merge("date" => "entrega")) => /list\.date/, LIST.merge("list" => list.merge("texts" => %w[ recado paes total falta ])) => /list\.texts/
    }.each do |screens, reason|
      write_screens(screens:)
      with_packages { |registry| assert_match reason, registry.broken["pedidos_demo"]&.message.to_s, screens.inspect }
      assert_equal 1, ExtensionRecord.count
    end
    on(TIMELINE) { get "/pedidos_demo"; assert_equal %w[ PED-0001 ], codes("[data-timeline]") }
  end

  private
    def on(screens, **package)
      write_screens(screens:, templates: { "resumo" => "{{ today }}", "outro" => "x" }, **package)
      with_packages do |registry|
        assert_empty registry.broken
        turn_on_package
        yield
      end
    end

    def day(from_today) = (Current.today + from_today).iso8601

    def order(given = {}, move: [], **values)
      acting_as(:owner) { add_order({ "cliente" => "Heitor-demo", **given, **values }).tap { |record| Array(move).each { |name| Brain::Extensions.run("pedidos_demo.move") { record.move(name) } } } }
    end

    # A row like one a command wrote, for many at once.
    def copy(number, document)
      { code: format("PED-%04d", number), extension: "pedidos_demo", record_type: "pedido", schema_version: 1, state: "recebido", document: document.compact, created_at: Time.current, updated_at: Time.current }
    end

    def codes(scope) = css_select("#{scope} [data-card]").map { it["data-card"] }
    def presses(code) = css_select("[data-card=#{code}] form").map { |form| form.at("button").then { [ form["action"], it.text.squish, it["data-row-key"] ] } }
    def send_form(name, params, from:) = post("/pedidos_demo/#{name}", params:, headers: { "Accept" => "text/html", "Referer" => "http://#{host}#{from}" })
end
