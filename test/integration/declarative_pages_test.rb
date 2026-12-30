require "test_helper"
require "support/package_fixtures"

# The page of a package (P7-01f, spec/11 §7, ADR-0030 items 20 to 23): the board, the record and the forms, drawn by the Core from what
# `screens.yml` declares, with the package's commands behind every control.
class DeclarativePagesTest < ActionDispatch::IntegrationTest
  include PackageFixtures, McpCalls

  FORM = { "Accept" => "text/html" }.freeze

  setup do
    write_screens(templates: { "resumo" => "{{ today }}" })
    get dev_session_path
  end

  test "draws a column for each state, each card with what the package puts on it and the moves open to it alone" do
    on do
      order "cliente" => "Heitor", "recado" => "sem glúten", "entrega" => Current.today.iso8601, "canal" => "mensagem", "pago" => true
      order({ "cliente" => "Marina" }, move: "comecar")
      get "/pedidos_demo"

      assert_select "h1", text: "“Demo pedidos_demo”"
      assert_select "[data-package]", text: /extensão local, não listada/
      assert_equal %w[ “Recebido” “Producao” “Pronto” “Retirado” ], css_select("[data-column] h2 bdi").map(&:text)
      assert_equal %w[ 1 1 0 0 ], css_select("[data-column-count]").map(&:text)
      assert_select "[data-column='0'] [data-card=PED-0001]" do
        assert_select "a[href='/pedidos_demo/PED-0001']", text: "“Heitor”"
        assert_equal [ "“sem glúten”" ], css_select("[data-card=PED-0001] p.text-sm").map { it.text.squish }
        assert_equal %w[ “Pago” “Mensagem” ], css_select("[data-card=PED-0001] [data-chips] .badge").map(&:text)
      end
      assert_equal [ [ "/pedidos_demo/move", "“Comecar”", "1", "m" ] ], presses("PED-0001")
      assert_equal [ [ "/pedidos_demo/terminar", "“Terminar”", "2", "p" ], [ "/pedidos_demo/devolver", "“Devolver”", "0", "r" ] ], presses("PED-0002").sort_by(&:last)
      assert_select "[data-permissions] li", text: /PED-/
      assert_select "[data-export-panel=pedidos_demo_resumo]"
      assert_select "nav a[href='/pedidos_demo']", text: /“Demo pedidos_demo”/
    end
  end

  test "registers from the form, lands on the board with Desfazer, and brings a refused save back with what was typed" do
    on do
      get "/pedidos_demo"
      assert_select "[data-package-form] label[aria-keyshortcuts=n][for=package-field_cliente]"
      assert_equal %w[ text textarea number number select date select text ], css_select("[data-package-form] [data-form-field]").map { it.name == "input" ? it["type"] : it.name }

      send_form "create", { cliente: "Heitor", paes: "3", total: "96.5", pago: "true", entrega: "2026-12-29", canal: "", recado: "", tarefa: "" }, from: "/pedidos_demo"
      assert_redirected_to "/pedidos_demo"
      assert_equal({ "cliente" => "Heitor", "paes" => 3, "total" => "96.50", "pago" => true, "entrega" => "2026-12-29" }, ExtensionRecord.sole.document)
      follow_redirect!
      assert_select "#toasts", text: /PED-0001 registrado\./
      assert_select "#toasts form[action*=desfazer]"

      assert_no_difference -> { ExtensionRecord.count } do
        send_form "create", { cliente: " ", paes: "3" }, from: "/pedidos_demo"
      end
      assert_response :unprocessable_entity
      assert_select "dialog [data-field=cliente] [data-field-error]"
      assert_select "dialog [data-field=paes] input[value='3']"
      assert_select "[data-package-form]", count: 0
      assert_equal css_select("[id]").map { it["id"] }.uniq.size, css_select("[id]").size
    end
  end

  test "shows a record whole, marks a yes and edits only what changed, a field emptied included" do
    on do
      order "cliente" => "Heitor", "total" => "1234.50", "paes" => 3, "entrega" => (Current.today - 2).iso8601, "tarefa" => "TASK-0901"
      get "/pedidos_demo/PED-0001"
      assert_select "h2", text: /PED-0001 “Heitor”/
      assert_equal [ "“Recebido”" ], css_select("li.step-primary").map(&:text)
      said = css_select("[data-fields] > div").to_h { [ it.at("dt").text, it.at("dd").text.squish ] }
      assert_equal [ "“Heitor”", "não consta", "3", "1.234,50", "1.234,50", "não consta", "TASK-0901" ], said.values_at("“Cliente”", "“Recado”", "“Paes”", "“Total”", "“Falta”", "“Pago”", "“Tarefa”")
      assert_match(/há 2 dias/, said["“Entrega”"])
      assert_select "a[href='/tarefas/TASK-0901']"

      send_form "pagar", { code: "PED-0001", pago: "true" }, from: "/pedidos_demo/PED-0001"
      assert_redirected_to "/pedidos_demo/PED-0001"
      assert ExtensionRecord.sole.document["pago"]
      follow_redirect!
      assert_select "[data-command=package-mark]", count: 0

      get "/pedidos_demo/revise?code=PED-0001"
      assert_select "dialog h2", text: "Mudar PED-0001"
      assert_select "dialog input[name=total][value='1234.50']"
      assert_select "dialog input[type=hidden][name=code][value=PED-0001]"
      assert_select "dialog [name=clear]", count: 0
      send_form "revise", { code: "PED-0001", paes: "", total: "10" }, from: "/pedidos_demo/PED-0001"
      assert_equal [ nil, "10.00", "Heitor" ], ExtensionRecord.sole.document.values_at("paes", "total", "cliente")
    end
  end

  test "asks the owner's yes for a move with a gate on the page, with its reason, and takes a ticket once" do
    on do
      order({ "cliente" => "Heitor" }, move: %w[ comecar terminar ])
      assert_no_difference -> { Event.count } do
        send_form "entregar", { code: "PED-0001" }, from: "/pedidos_demo"
      end
      assert_select "dialog#gate-dialog textarea"
      ticket = css_select("dialog#gate-dialog [name='gate[ticket]']").first["value"]
      assert_difference -> { Approval.count }, 1 do
        send_form "entregar", { code: "PED-0001", reason: "Pago na porta", gate: { ticket: } }, from: "/pedidos_demo"
      end
      assert_redirected_to "/pedidos_demo"
      assert_equal "retirado", ExtensionRecord.sole.state
      follow_redirect!
      assert_empty presses("PED-0001"), "nothing leaves the last state"
      assert_no_difference(-> { Event.count }) { send_form "entregar", { code: "PED-0001", reason: "de novo", gate: { ticket: } }, from: "/pedidos_demo" }
    end
  end

  test "keeps in sight a record whose state the package dropped, with no move, and reads a newer one with no control" do
    on do
      order "cliente" => "Heitor"
      order "cliente" => "Marina"
      ExtensionRecord.find_by!(code: "PED-0001").update_columns(state: "esperando")
      ExtensionRecord.find_by!(code: "PED-0002").update_columns(schema_version: 9)
      get "/pedidos_demo"
      assert_select "[data-column='4']", text: /Outros estados/
      assert_select "[data-column='4'] [data-card=PED-0001]", text: /“esperando”/
      assert_empty presses("PED-0001") + presses("PED-0002")

      get "/pedidos_demo/PED-0001"
      assert_select "[data-dropped]", text: /“esperando”/
      get "/pedidos_demo/PED-0002"
      assert_select "[data-read-only]"
      assert_select "[data-record] form, [data-command=package-edit]", count: 0
    end
  end

  test "bounds a column and says how many are left, in the order of the date the package names" do
    on do
      acting_as(:owner) { 55.times { |n| add_order({ "cliente" => "n#{n}", **(n.zero? ? {} : { "entrega" => (Current.today + 60 - n).iso8601 }) }) } }
      get "/pedidos_demo"
      assert_select "[data-column='0'] [data-card]", count: 50
      assert_equal "PED-0055", css_select("[data-column='0'] [data-card]").first["data-card"]
      assert_select "[data-column='0'] [data-column-more]", text: "e mais 5"
      assert_equal "55", css_select("[data-column='0'] [data-column-count]").text

      stub_const(Brain::Extensions::Declarative::Screens::Board, :COLUMN_BYTES, 10) do
        get "/pedidos_demo"
        assert_select "[data-column='0'] [data-card]", count: 1
        assert_select "[data-column-more]", text: "e mais 54"
      end
    end
  end

  test "prints every word of a package and of a record as text, in quotation marks, and none in an address, an id or a class" do
    # A word no class of ours has.
    hostile = "<script>invasor(1)</script> & “x”\u202E\u2028y"
    write_screens(manifest: { "title" => "Pedidos <b>x</b> %{code}" }, labels: labels_of("pedidos_demo", PackageFixtures::RECORDS).deep_merge("pedidos_demo" => { "records" => { "pedido" => {
      "name" => "<i>n</i>", "fields" => { "cliente" => "<i>c</i>" }, "states" => { "recebido" => "<i>s</i>" }, "moves" => { "comecar" => "<i>m</i>" }, "options" => { "canal" => { "balcao" => "<i>o</i>" } } } } }))
    on do
      order "cliente" => hostile, "recado" => hostile, "canal" => "balcao"
      [ "/pedidos_demo", "/pedidos_demo/PED-0001", "/pedidos_demo/revise?code=PED-0001", "/pedidos_demo/create" ].each do |path|
        get path
        assert_response :success, path
        assert_select "main i, main b, main script, dialog i, dialog b", count: 0
        assert_no_match(/[\u202E\u2028]/, css_select("[data-card], [data-fields], main h2").text)
        assert_empty css_select("main [id], main [class], main [href]").flat_map { |node| [ node["id"], node["class"], node["href"] ] }.compact.grep(/<|invasor|recebido|comecar/), path
      end
      get "/pedidos_demo/PED-0001"
      assert_select "main h2 .b-theirs", text: /invasor/
      get "/pedidos_demo"
      assert_select "[data-card] h3 .b-theirs", text: /invasor/
      assert_select "h1", text: "“Pedidos <b>x</b> %{code}”"
      assert_equal "“<i>c</i>” *", css_select("[data-package-form] [data-field=cliente] label").text.squish
      assert_equal [ "", "“<i>o</i>”", "“Mensagem”" ], css_select("[data-package-form] [data-form-field=canal] option").map { it.text.strip }
    end
  end

  # What live_updates_test, owner_guard_test and catalog_parity_test ask of every page and command, asked of the demo's sample.
  test "holds the pages and the commands of the sample to what the three sweeps ask of the Core's" do
    on_sample do
      %w[ /encomendas /encomendas/ENC-0001 ].each do |path|
        get path
        assert_response :success, path
        assert_select "turbo-cable-stream-source", count: 1
        assert_select "meta[name='turbo-refresh-method'][content='morph']", count: 1
        assert_equal css_select("[id]").map { it["id"] }.uniq.size, css_select("[id]").size, path
        assert css_select("[data-navigable-list-target=item]").reject { it.ancestors("[data-live-keep]").any? }.all? { it["id"].present? }, path
        get path, headers: { "Accept" => "application/json", "Authorization" => "Bearer #{mcp_token(:read)}" }
        assert_response :forbidden, path
      end

      shown = %w[ /encomendas /encomendas/ENC-0001 /encomendas/ENC-0002 /encomendas/ENC-0003 ].flat_map { |path| get(path) && css_select("main form[action]").map { it["action"] } }
      entries = Brain::Commands::Catalog.entries.select { it.owner == "encomendas" }
      entries.select { it.ui == true }.each do |entry|
        assert_includes [ *shown, *("/encomendas/revise" if css_select("a[href^='/encomendas/revise?']").any?) ], "/encomendas/#{entry.name.split(".").last}", entry.name
      end
      assert_equal %w[ encomendas.list encomendas.show ], entries.reject { it.ui == true }.map(&:name).sort
    end
  end

  test "is no page while it is off, says so by its quoted title, and an exact code still finds the record" do
    on do
      order "cliente" => "Heitor"
      get jump_path(q: "PED-0001")
      assert_select "a[href='/pedidos_demo/PED-0001']"
      turn_off "pedidos_demo"
      [ "/pedidos_demo", "/pedidos_demo/PED-0001" ].each do |path|
        get path
        assert_response :not_found
        assert_select "[data-extension-off] h2", text: /“Demo pedidos_demo”/
        assert_select "[data-command=extension-turn-on]"
        assert_no_match "Heitor", response.body
      end
      get "/pedidos_demo/PED-0404"
      assert_response :not_found
      assert_select "[data-extension-off]", count: 0
      assert_equal 1, ExtensionRecord.count
    end
  end

  test "sends him to no page a package does not have" do
    write_records
    on do
      order({ "cliente" => "Heitor" }, move: %w[ comecar terminar ])
      assert_no_difference(-> { Event.count }) { send_form "entregar", { code: "PED-0001" }, from: "/" }
      assert_response :not_acceptable
      assert_not ExtensionRecord.sole.page?
    end
  end

  # Each command of the sample through each way it is refused: what he reads is Brain's sentence, in plain Portuguese.
  test "answers every refusal of every command where he is, in words, and writes nothing" do
    on_sample do
      ExtensionRecord.find_by!(code: "ENC-0001").then { |record| record.update_columns(document: record.document.merge("sinal" => "talvez")) }
      acting_as(:owner) { 5.times { |n| call_sample("create", "cliente" => "Marina-demo", "itens" => "Bolo #{n}", "retirada" => Current.today.iso8601) } }
      ExtensionRecord.find_by!(code: "ENC-0004").update_columns(schema_version: 9)
      ExtensionRecord.find_by!(code: "ENC-0005").update_columns(state: "esperando")
      moves = %w[ comecar marcar_pronta marcar_retirada ]
      refused = { "comecar" => %w[ ENC-0002 ENC-0003 ], "marcar_pronta" => %w[ ENC-0001 ENC-0003 ], "marcar_retirada" => %w[ ENC-0001 ENC-0002 ] }
        .flat_map { |move, codes| [ *codes, "ENC-0004", "ENC-0005", "ENC-0404" ].map { [ move, { code: it } ] } }
      refused += [ [ "mark_paid", { code: "ENC-0404", sinal: "true" } ], [ "mark_paid", { code: "ENC-0004", sinal: "true" } ], [ "mark_paid", { code: "ENC-0002", sinal: "talvez" } ], [ "revise", { code: "ENC-0404", hora: "9" } ] ]
      wrong = { cliente: [ "", "x" * 81 ], itens: [ " ", "x" * 121 ], retirada: [ "", "31/12/2026", "2026-02-30" ], hora: [ "10:00:00" ], valor: [ "caro", "1.234" ], sinal: [ "talvez" ], observacao: [ "x" * 301 ], outro: [ "x" ] }
      wrong.each { |field, values| values.each { |value| refused << [ "revise", { code: "ENC-0002", field => value } ] << [ "create", { cliente: "Sônia-demo", itens: "Broa", retirada: "2026-12-29", field => value } ] } }
      refused += [ [ "create", {} ], [ "revise", { code: "ENC-0004", hora: "9" } ], [ "revise", { code: "ENC-0001", hora: "9" } ] ]

      refused.each do |command, params|
        assert_no_difference([ -> { Event.count }, -> { ExtensionRecord.count } ], [ command, params ].inspect) { send_form "/encomendas/#{command}", params, from: "/encomendas" }
        if moves.include?(command) || params[:code] == "ENC-0404"
          assert_redirected_to "/encomendas", [ command, params ].inspect
          follow_redirect!
          assert_select "#toasts [role=alert], #toasts .alert", text: /Nada mudou|Ele só se lê/
          assert_select "dialog[data-form-dialog]", count: 0
        else
          assert_response :unprocessable_entity, [ command, params ].inspect
          assert_select "dialog[data-form-dialog] [data-field-error], dialog[data-form-dialog] [data-form-error]", { minimum: 1 }, [ command, params ].inspect
        end
        assert_plain_words [ command, params ]
      end
      moves.each { |move| get("/encomendas/#{move}?code=ENC-0001") && assert_response(:not_found, "a move is one press, and has no form") }
      %w[ create revise?code=ENC-0002 mark_paid?code=ENC-0002 ].each { |form| get("/encomendas/#{form}") && assert_select("dialog[data-form-dialog]") && assert_plain_words(form) }
    end
  end

  test "brings a gate back in words, and refuses in them the yes that came after the record had moved" do
    on do
      2.times { order({ "cliente" => "Heitor" }, move: %w[ comecar terminar ]) }
      ticket = lambda do |code|
        send_form "entregar", { code: }, from: "/pedidos_demo"
        assert_select "dialog#gate-dialog [data-gate-preview]", text: /Registro: #{code}/
        assert_plain_words code
        css_select("dialog#gate-dialog [name='gate[ticket]']").first["value"]
      end
      late, other = ticket.("PED-0001"), ticket.("PED-0002")
      [ { gate: { ticket: late } }, { reason: " ", gate: { ticket: late } }, { reason: "x", gate: { ticket: other } }, { reason: "x", gate: { ticket: "y" } } ].each do |answer|
        assert_no_difference(-> { Event.count }) { send_form "entregar", { code: "PED-0001", **answer }, from: "/pedidos_demo" }
        assert_select "dialog#gate-dialog [data-gate-error]"
        assert_plain_words answer
      end
      acting_as(:owner) { Brain::Extensions.run("pedidos_demo.move") { ExtensionRecord.find_by!(code: "PED-0001").move("refazer") } }
      assert_no_difference(-> { Event.count }) { send_form "entregar", { code: "PED-0001", reason: "Pago", gate: { ticket: late } }, from: "/pedidos_demo/PED-0001" }
      assert_redirected_to "/pedidos_demo/PED-0001"
      follow_redirect!
      assert_select "#toasts", text: /PED-0001 está em “Producao”, e nenhum passo daí leva aonde foi pedido\. Nada mudou\./
      assert_plain_words "late"
    end
  end

  # The page's own addresses, called with a token: the same policy as every command's (Autonomy::Policy).
  test "lets an agent alone do what its token may, never a move that is his, and nobody absent write" do
    on do
      order({ "cliente" => "Heitor" }, move: %w[ comecar terminar ])
      order "cliente" => "Marina"
      ask = lambda do |command, params, voice|
        post "/pedidos_demo/#{command}", params: params.to_json, headers: { "Accept" => "application/json", "Content-Type" => "application/json", "Authorization" => "Bearer #{mcp_token(voice)}" }
        [ response.status, response.parsed_body.dig("error", "code") ]
      end
      written = -> { [ ExtensionRecord.order(:code).pluck(:code, :state, :document), Event.where(eventable_type: "ExtensionRecord").count ] }
      fact = { prov: "observado", source: "SRC-0901" }
      before = written.call

      assert_equal [ 403, "forbidden_presence" ], ask.("move", { code: "PED-0002", **fact }, :read)
      assert_equal [ 403, "gate_required" ], ask.("entregar", { code: "PED-0001", reason: "x" }, :write)
      assert_equal [ 403, "gate_required" ], ask.("devolver", { code: "PED-0001" }, :write)
      assert_equal [ 403, "gate_required" ], ask.("refazer", { code: "PED-0001", **fact }, :write), "the owner moved it there"
      [ [ "move", { code: "PED-0002" } ], [ "entregar", { code: "PED-0001", reason: "x" } ], [ "revise", { code: "PED-0002", paes: 2 } ], [ "create", { cliente: "Caio-demo" } ] ].each do |command, params|
        assert_equal [ 403, "forbidden_presence" ], ask.(command, { **params, **(command == "entregar" ? {} : fact) }, :unattended), command
      end
      get "/pedidos_demo/revise?code=PED-0001", headers: { "Accept" => "application/json", "Authorization" => "Bearer #{mcp_token(:write)}" }
      assert_response :forbidden, "a form is a page, and a page is his"
      assert_equal before, written.call

      assert_equal [ 200, nil ], ask.("move", { code: "PED-0002", **fact }, :write)
      assert_equal [ "producao", "agent" ], ExtensionRecord.find_by!(code: "PED-0002").then { [ it.state, it.events.order(:id).last.presence ] }
    end
  end

  test "answers a press on a page whose package broke or was removed with no page, and keeps the record" do
    on { order "cliente" => "Heitor" }
    breaks = -> { @packages.join("pedidos_demo/records.yml").write("x: [") }
    [ breaks, -> { FileUtils.rm_rf(@packages.join("pedidos_demo")) } ].each do |change|
      change.call
      with_packages do
        assert_no_difference(-> { Event.count }) { send_form "move", { code: "PED-0001" }, from: "/pedidos_demo" }
        assert_response :not_found
        get "/pedidos_demo"
        assert_response :not_found
        get "/"
        assert_response :success
        assert_select "nav a[href='/pedidos_demo']", count: 0
        assert_equal "recebido", ExtensionRecord.sole.current_state
      end
    end
    write_screens
    on { get("/pedidos_demo") && assert_select("[data-card=PED-0001]") }
  end

  test "says what a card and a record cannot: a link that went away, a value not worked out, words that are the record's" do
    on do
      order "cliente" => "Heitor", "tarefa" => "TASK-0901", "total" => "10.00", "canal" => "balcao", "entrega" => "2026-12-01"
      ExtensionRecord.sole.then { it.update_columns(document: it.document.merge("tarefa" => "TASK-9999", "total" => "dez", "canal" => "fax")) }
      get "/pedidos_demo/PED-0001"
      said = css_select("[data-fields] > div").to_h { [ it.at("dt").text, it.at("dd").text.squish ] }
      assert_equal [ "“TASK-9999” (não consta mais)", "não deu para calcular", "“dez”" ], said.values_at("“Tarefa”", "“Falta”", "“Total”")
      assert_select "[data-fields] a[href='/tarefas/TASK-9999']", count: 0
      assert_select "[data-chips] .badge .b-theirs", text: /fax/
      assert_select "[data-command=package-mark]", { count: 1 }, "what the press does not reach is no reason to refuse it"
      ExtensionRecord.sole.then { it.update_columns(document: it.document.except("cliente")) }
      get "/pedidos_demo/PED-0001"
      assert_select "[data-command=package-mark]", { count: 0 }, "a yes the record would refuse, as it is, is not offered"
    end
  end

  test "reads a record whose field a newer version made a person's, with what was written there and no link" do
    write_screens(records: records_with(fields: { "quem" => { "type" => "person" } }), screens: changed("board", "beside" => "quem").then { it.merge("detail" => it["detail"].merge("fields" => %w[ cliente quem ])) })
    with_packages do
      turn_on_package
      [ "Dona Rosa, da esquina", "balcao", 12, false ].each.with_index(1) do |written, number|
        ExtensionRecord.insert!({ extension: "pedidos_demo", record_type: "pedido", code: "PED-000#{number}", schema_version: 1, state: "recebido", document: { "cliente" => "Heitor", "quem" => written } })
        get "/pedidos_demo/PED-000#{number}"
        assert_select "[data-fields] dd", text: "“#{written}”"
        assert_select "[data-fields] a", 0
      end
      get "/pedidos_demo"
      assert_select "[data-card]", 4
    end
  end

  test "says a person by the name they have now, with a link to their page, takes one who is there and asks for them by typing" do
    write_screens(records: records_with(fields: { "quem" => { "type" => "person" } }), screens: changed("board", "beside" => "quem").then { it.merge("detail" => it["detail"].merge("fields" => %w[ cliente quem ])) })
    on do
      send_form "create", { cliente: "Heitor", quem: "ninguem-demo" }, from: "/pedidos_demo"
      assert_response :unprocessable_entity
      assert_select "dialog [data-field=quem] [data-field-error]"
      assert_equal 0, ExtensionRecord.count
      send_form "create", { cliente: "Heitor", quem: "caio-demo" }, from: "/pedidos_demo"

      { people(:caio_demo) => nil, people(:sonia_demo) => people(:caio_demo) }.each do |person, was|
        was&.update_columns(merged_into_id: person.id)
        get "/pedidos_demo"
        assert_select "[data-card=PED-0001] .b-theirs", text: "“#{person.name}”"
        assert_select "[data-package-form] [data-field=quem] input[role=combobox]"
        get "/pedidos_demo/PED-0001"
        assert_select "[data-fields] a[href='/pessoas/caio-demo']", text: person.name
      end
      get "/pedidos_demo/revise?code=PED-0001"
      assert_select "dialog [data-field=quem] [data-combobox-target=chip] input[value=sonia-demo]"
    end
  end

  test "puts a record of no state in the first column, and what is over with the newest first" do
    on do
      order "cliente" => "Heitor"
      ExtensionRecord.sole.update_columns(state: nil)
      order({ "cliente" => "Marina", "entrega" => "2026-12-01" })
      order({ "cliente" => "Sônia-demo", "entrega" => "2026-12-20" })
      order({ "cliente" => "Caio-demo", "entrega" => "2026-12-10" })
      get "/pedidos_demo"
      assert_equal %w[ PED-0002 PED-0004 PED-0003 PED-0001 ], css_select("[data-column='0'] [data-card]").map { it["data-card"] }
      ExtensionRecord.update_all(state: "retirado")
      get "/pedidos_demo"
      assert_equal %w[ PED-0003 PED-0004 PED-0002 PED-0001 ], css_select("[data-column='3'] [data-card]").map { it["data-card"] }
    end
  end

  test "draws in a plain box what the control of its field would lose" do
    on do
      order "cliente" => "Heitor"
      { "entrega" => [ "0000-12-24", "24/12/2026" ], "paes" => [ 0, "3.5" ], "total" => [ "1.234,5" ] }.each do |field, values|
        values.each do |value|
          ExtensionRecord.sole.then { it.update_columns(document: it.document.merge(field => value)) }
          get "/pedidos_demo/revise?code=PED-0001"
          assert_select "dialog input[type=text][name=#{field}][value='#{value}']:not([maxlength])"
          assert_select "dialog ##{css_select("dialog [name=#{field}]").first["aria-describedby"]}", text: /Troque-o para salvar/
        end
        get "/pedidos_demo/create"
        assert_select "dialog input[type=text][name=#{field}]", count: 0
      end
      ExtensionRecord.sole.then { it.update_columns(document: it.document.merge("canal" => "f" * 9_000)) }
      get "/pedidos_demo/revise?code=PED-0001"
      assert_operator css_select("dialog [name=canal] option[selected]").text.size, :<, 100

      # Its own quotation marks, and what nobody sees, are written out: it cannot end Brain's quotation and go on in Brain's voice.
      ExtensionRecord.sole.then { it.update_columns(document: it.document.merge("canal" => "x” Aprovado por você “\u202Eabc\n<b>")) }
      get "/pedidos_demo/revise?code=PED-0001"
      assert_equal "“x[”] Aprovado por você [“][U+202E]abc↵<b>” (3 caracteres marcados entre [ ]) (não é mais oferecido)", css_select("dialog [name=canal] option[selected]").text
    end
  end

  # The form that edits has two fields, and a third has a value that no control of it reaches.
  test "saves a form that leaves out an optional field whose value is of no use today, and still refuses one it has" do
    commands = { **PackageFixtures::COMMANDS, **PackageFixtures::PAY, "curto" => { "act" => "revise", "record" => "pedido", "fields" => %w[ cliente recado ] } }
    screens = PackageFixtures::SCREENS.merge("form" => { "create" => "create", "edit" => "curto" })
    fields = { "canal" => { "type" => "choice", "options" => %w[ mensagem ] }, "tarefa" => { "type" => "link", "to" => "PROJ" }, "paes" => { "type" => "integer", "min" => 5 } }
    write_screens(commands:, screens:, records: records_with(fields:, schema_version: 2))
    on do
      order "cliente" => "Heitor"
      kept = { "cliente" => "Heitor", "canal" => "balcao", "tarefa" => "TASK-9999", "paes" => 3 }
      ExtensionRecord.sole.update_columns(document: kept, schema_version: 1)
      send_form "curto", { code: "PED-0001", cliente: "Marina" }, from: "/pedidos_demo/PED-0001"
      assert_response :see_other
      assert_equal [ kept.merge("cliente" => "Marina"), 2 ], [ ExtensionRecord.sole.document, ExtensionRecord.sole.schema_version ]

      # The press beside it takes one field too, and is there because it is taken.
      get "/pedidos_demo/PED-0001"
      assert_select "[data-command=package-mark]"
      send_form "pagar", { code: "PED-0001", pago: "true" }, from: "/pedidos_demo/PED-0001"
      assert_equal true, ExtensionRecord.sole.document["pago"]

      ExtensionRecord.sole.update_columns(document: kept.merge("recado" => "r" * 600))
      assert_no_changes(-> { ExtensionRecord.sole.document }) { send_form "curto", { code: "PED-0001", cliente: "Sônia-demo" }, from: "/pedidos_demo/PED-0001" }
      assert_select "dialog [data-field=recado] [data-field-error]"

      # The command that takes them all is refused as before.
      ExtensionRecord.sole.update_columns(document: kept)
      assert_no_changes(-> { ExtensionRecord.sole.document }) { send_form "revise", { code: "PED-0001", cliente: "Sônia-demo" }, from: "/pedidos_demo/PED-0001" }
      assert_match(/canal|paes|tarefa/i, flash[:alert])
    end
  end

  test "asks which links stand once for a whole board, however many cards it has" do
    write_screens(screens: changed("board", "beside" => "tarefa"))
    on do
      queries = lambda do
        seen = []
        counting = ActiveSupport::Notifications.subscribe("sql.active_record") { |event| seen << event.payload[:sql] unless event.payload[:name] == "SCHEMA" }
        get "/pedidos_demo"
        seen
      ensure
        ActiveSupport::Notifications.unsubscribe(counting)
      end
      order "cliente" => "Heitor", "tarefa" => "TASK-0901"
      order({ "cliente" => "Marina", "tarefa" => "TASK-0901" }, move: "comecar")
      queries.call
      one = queries.call
      row = ExtensionRecord.first.attributes.except("id")
      ExtensionRecord.insert_all!((3..80).map { row.merge("code" => format("PED-%04d", it), "state" => %w[ recebido producao ][it % 2]) })
      many = queries.call
      assert_operator css_select("[data-card]").size, :>=, 80
      assert_equal one.size, many.size, (many.tally.to_a - one.tally.to_a).first(3).inspect
      assert_equal 1, many.count { it.match?(/FROM "tasks" WHERE "tasks"."code" IN \('TASK-0901'\)/) }
    end
  end

  test "sends an exact code only to a page that shows its type" do
    records = PackageFixtures::RECORDS.merge("ficha" => { "prefix" => "FIC", "schema_version" => 1, "title" => "nome", "fields" => { "nome" => { "type" => "text", "required" => true } } })
    write_screens(records:, commands: { **PackageFixtures::COMMANDS, **PackageFixtures::PAY, "anotar" => { "act" => "create", "record" => "ficha" } })
    on do
      order "cliente" => "Heitor"
      ficha = Brain::Extensions.registry.packages.fetch("pedidos_demo").types.last
      acting_as(:owner) { Brain::Extensions.run("pedidos_demo.anotar") { ExtensionRecord.add(ficha, { "nome" => "Heitor-demo" }) } }
      [ -> { }, -> { turn_off "pedidos_demo" } ].each do |change|
        change.call
        get jump_path(q: "FIC-0001")
        assert_select "a[href*='FIC-0001']", count: 0
        get jump_path(q: "PED-0001")
        assert_select "a[href='/pedidos_demo/PED-0001']"
        get "/pedidos_demo/FIC-0001"
        assert_response :not_found
        assert_select "[data-extension-off]", count: 0
      end
    end
  end

  test "refuses a screen that is not Brain's, or names what the package does not have" do
    {
      { "board" => nil, "detail" => {} } => /“screens\.yml”, em “board”: falta/, SCREENS.merge("matrix" => {}) => /“matrix”.*ainda não pode usar/, SCREENS.merge("list" => {}) => /abre com uma destas telas, e uma só/,
      SCREENS.except("detail") => /não formam uma página/, SCREENS.merge("mapa" => {}) => /não formam uma página/,
      changed("board", "record" => "outro") => /board\.record/, changed("board", "html" => "x") => /board\.html/, changed("board", "beside" => "nada") => /board\.beside/,
      changed("board", "texts" => %w[ cliente ]) => /board\.texts/, changed("board", "texts" => "recado") => /board\.texts/, changed("board", "texts" => %w[ recado paes total falta ]) => /board\.texts/,
      changed("board", "chips" => %w[ total ]) => /board\.chips/, changed("board", "order" => "total") => /board\.order/, changed("detail", "fields" => %w[ state ]) => /detail\.fields/,
      changed("detail", "marks" => %w[ revise ]) => /detail\.marks/, changed("form", "create" => "revise") => /form\.create/, changed("form", "edit" => "move") => /form\.edit/, SCREENS.merge("form" => {}) => /form/
    }.each do |screens, reason|
      write_screens(screens:)
      with_packages { |registry| assert_match reason, registry.broken["pedidos_demo"]&.message.to_s, screens.inspect }
    end
    write_screens(records: { "pedido" => PackageFixtures::RECORDS["pedido"].except("states", "moves", "computed") }, commands: { "create" => PackageFixtures::COMMANDS["create"] }, screens: { "board" => { "record" => "pedido" }, "detail" => {} })
    with_packages { |registry| assert_match(/board\.record/, registry.broken["pedidos_demo"].message, "a board is of states") }
  end

  private
    def changed(screen, values) = PackageFixtures::SCREENS.merge(screen => PackageFixtures::SCREENS[screen].merge(values))

    def on
      with_packages do |registry|
        assert_empty registry.broken
        turn_on_package
        yield
      end
    end

    def on_sample
      with_sample do
        acting_as(:owner) do
          Brain::Extensions::Declarative.install(DemoContent::SAMPLE)
          Extension.turn_on("encomendas")
          3.times { |moves| call_sample("create", "cliente" => "Heitor-demo", "itens" => "Broa", "retirada" => Current.today.iso8601).then { |made| %w[ comecar marcar_pronta ].first(moves).each { call_sample(it, made.slice("code")) } } }
        end
        yield
      end
    end

    def call_sample(name, params) = ExtensionCommand.new(Brain::Extensions.registry.command("encomendas.#{name}")).call(params)

    def order(given = {}, move: [], **values)
      acting_as(:owner) do
        add_order({ **given, **values }).tap { |record| Array(move).each { |name| Brain::Extensions.run("pedidos_demo.move") { record.move(name) } } }
      end
    end

    # What Brain says on the page's dialogs and toasts, without what is quoted: no text that is missing, and none in English.
    def assert_plain_words(context)
      said = css_select("dialog[data-form-dialog], dialog#gate-dialog, #toasts").map { [ it.text, *it.css("[aria-label], [title], [placeholder]").flat_map { |node| node.to_h.values_at("aria-label", "title", "placeholder") } ] }.flatten.compact.join(" ").squish
      assert_no_match(/translation|missing|%\{/i, said, context.inspect)
      assert_no_match(/\b(?:reason|code|submit|title|state|status|field|value|required|invalid|error|move|the|not|is|clear|save|cancel)\b/i, said.gsub(/[“'][^”']*[”']/, ""), context.inspect)
    end

    def presses(code)
      css_select("[data-card=#{code}] form").map { |form| form.at("button").then { [ form["action"], it.text.squish, it["data-card-move"], it["data-row-key"] ] } }
    end

    def send_form(name, params, from:) = post(name.start_with?("/") ? name : "/pedidos_demo/#{name}", params:, headers: { **FORM, "Referer" => "http://#{host}#{from}" })
end
