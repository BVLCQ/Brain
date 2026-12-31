require "test_helper"
require "support/package_fixtures"

# A package's commands on the two faces an agent has (P7-01c, spec/03, ADR-0030 item 13): served by the Core's one command
# layer from what the package declares, judged by the same checks, and no command while the extension is off or gone.
class DeclarativeCommandsTest < ActionDispatch::IntegrationTest
  include McpCalls, PackageFixtures

  setup { write_records(manifest: { "requires" => {} }) }

  test "creates, changes, shows and lists over JSON, in every presence, with nobody writing while no one is there" do
    on do
      { agent: false, relay: true, nil => false }.each_with_index do |(who, his), index|
        code = "PED-000#{index + 1}"
        data = call :post, "create", { cliente: "Heitor", paes: 3 }, who
        assert_equal [ code, "Heitor", { "cliente" => "Heitor", "paes" => 3 } ], data.values_at("code", "title", "fields")
        event = Event.where(code:).sole
        assert_equal [ "extension", "pedidos_demo", his || who.nil? ], [ event.actor_kind, event.actor_name, event.by_owner? ], who.to_s

        assert_equal [ [ "paes" ], { "cliente" => "Heitor", "paes" => 4 } ], call(:post, "revise", { code:, paes: 4 }, who).values_at("changed", "fields")
        assert_equal({ "cliente" => "Heitor" }, call(:post, "revise", { code:, clear: [ "paes" ] }, who)["fields"])
        assert_equal code, call(:get, "show", { code: }, who)["code"]
      end

      assert_equal [ %w[ PED-0001 PED-0002 ], 3, "PED-0002" ], call(:get, "list", { limit: 2 }, :agent).then { [ it["records"].pluck("code"), it["total"], it["next"] ] }
      assert_equal [ %w[ PED-0003 ], nil ], call(:get, "list", { after: "PED-0002" }, :unattended).then { [ it["records"].pluck("code"), it["next"] ] }
      assert_no_difference([ -> { ExtensionRecord.count }, -> { Event.count } ]) do
        assert_equal "forbidden_presence", refused(:post, "create", { cliente: "Heitor" }, :unattended)
        assert_equal "forbidden_presence", refused(:post, "revise", { code: "PED-0001", paes: 2 }, :unattended)
      end
    end
  end

  test "judges the params by the fields the package declares, and takes nothing Brain computes" do
    on do
      call :post, "create", { cliente: "Heitor" }, :agent
      assert_no_difference([ -> { ExtensionRecord.count }, -> { Event.count } ]) do
        [ {}, { cliente: "a" * 81 }, { cliente: "x", paes: "3" }, { cliente: "x", canal: "fax" }, { cliente: "x", code: "PED-0009" }, { cliente: "x", schema_version: 9 }, { cliente: "x", state: "pronto" }, { cliente: "x", falta: "1.00" } ]
          .each { |params| assert_equal "usage", refused(:post, "create", params, :agent), params.inspect }
        [ { cliente: " " }, { cliente: "x", total: "42" }, { cliente: "x", tarefa: "TASK-9999" } ].each { |params| assert_equal "validation", refused(:post, "create", params, :agent), params.inspect }
        [ { clear: [ "code" ] }, { clear: [ "falta" ] }, { falta: "1.00" }, { state: "pronto" } ].each { |params| assert_equal "usage", refused(:post, "revise", { code: "PED-0001", **params }, :agent), params.inspect }
        assert_equal "validation", refused(:post, "revise", { code: "PED-0001", clear: [ "cliente" ] }, :agent)
        assert_equal "validation", refused(:post, "create", { cliente: "x", prov: nil, source: nil }.compact, :agent, sourced: false)
        assert_equal "not_found", refused(:post, "revise", { code: "TASK-0901", paes: 2 }, :agent)
        assert_equal "not_found", refused(:get, "show", { code: "PED-0404" }, :agent)
      end
    end
  end

  test "moves a record by a command of its own, whose gate is the package's and whose yes is the owner's" do
    on do
      call :post, "create", { cliente: "Heitor" }, :agent
      assert_equal [ "producao", %w[ pedidos_demo.terminar pedidos_demo.devolver ] ], call(:post, "move", { code: "PED-0001" }, :agent).values_at("state", "moves")
      assert_equal "validation", refused(:post, "move", { code: "PED-0001" }, :agent)
      assert_equal "usage", refused(:post, "terminar", { code: "PED-0001", to: "retirado" }, :agent)
      assert_equal "forbidden_presence", refused(:post, "terminar", { code: "PED-0001" }, :unattended)
      assert_equal "pronto", call(:post, "terminar", { code: "PED-0001" }, :relay)["state"]

      assert_no_difference([ -> { Approval.count }, -> { Event.count } ]) do
        assert_equal "gate_required", refused(:post, "devolver", { code: "PED-0001" }, :agent, sourced: false)
        assert_equal "gate_required", refused(:post, "entregar", { code: "PED-0001", reason: "Pago" }, :agent, sourced: false)
        # Who can do it, and how, is said to an agent.
        assert_match(/é do dono.*“ok”.*motivo/, response.parsed_body.dig("error", "message"))
        assert_equal "gate_required", refused(:post, "entregar", { code: "PED-0001", reason: "Pago" }, nil)
        assert_equal "forbidden_presence", refused(:post, "entregar", { code: "PED-0001", reason: "Pago" }, :unattended, sourced: false)
      end
      # His words are asked as any gate of the Core asks them: an "ok", and the reason.
      say = ->(quote, **given) { post "/pedidos_demo/entregar.json", params: { code: "PED-0001", quote:, **given }.to_json, headers: headers_of(:relay); response.parsed_body }
      assert_equal "gate_required", say.("pode ser", reason: "Pago").dig("error", "code")
      assert_not say.("ok")["ok"]
      assert_difference(-> { Approval.count }, 1) { assert_equal "retirado", say.("ok", reason: "Pago").dig("data", "state"), response.body }
      assert_equal [ "extension_record_settled", "Pago" ], Event.where(code: "PED-0001").order(:id).last.then { [ it.action, it.particulars["reason"] ] }
    end
  end

  # The commands with a control on the package's page are the same commands: over JSON nothing of them changes, in any presence.
  test "answers an agent the same with a page as with none, and says which commands have a control" do
    write_screens
    on do
      call :post, "create", { cliente: "Heitor" }, :agent
      assert_equal true, call(:post, "pagar", { code: "PED-0001", pago: true }, :relay).dig("fields", "pago")
      %w[ create revise pagar move ].each { |name| assert_equal "forbidden_presence", refused(:post, name, { code: ("PED-0001" unless name == "create"), cliente: ("x" if name == "create"), pago: (true if name == "pagar") }.compact, :unattended), name }
      assert_equal "producao", call(:post, "move", { code: "PED-0001" }, nil)["state"]
      controls = Brain::Commands::Catalog.entries.select { it.owner == "pedidos_demo" }.to_h { [ it.name.delete_prefix("pedidos_demo."), it.ui == true ] }
      assert_equal %w[ list show ], controls.reject { |_, shown| shown }.keys.sort
      assert_match(/não têm um botão/, Brain::Commands::Catalog.find("pedidos_demo.list").ui)
    end
  end

  test "keeps a whole number as one, however it was sent" do
    on do
      call :post, "create", { cliente: "Heitor", paes: 3.0 }, :agent
      assert_kind_of Integer, ExtensionRecord.sole.document["paes"]
    end
  end

  test "says a move in the catalog by what it is" do
    on do
      fact, mine, gated = %w[ move devolver entregar ].map { Brain::Commands::Catalog.find("pedidos_demo.#{it}") }
      assert_equal "Faz “Comecar” em um “Pedido”, que passa a “Producao”, da extensão pedidos_demo", fact.summary
      assert_equal [ %w[ fact none ], %w[ owner_act none ], %w[ owner_act reason ] ], [ fact, mine, gated ].map { [ it.kind, it.gate ] }
      assert_equal [ %w[ code prov source ], %w[ code ], %w[ code reason ] ], [ fact, mine, gated ].map { it.schema["properties"].keys.sort - %w[ quote ] }
    end
  end

  test "is in the catalog and is a tool of its own while the extension is on, in Brain's words" do
    on do
      entry = Brain::Commands::Catalog.find("pedidos_demo.create")
      assert_equal [ "Registra um “Pedido”, da extensão pedidos_demo", "fact", "none", "events.undo" ], [ entry.summary, entry.kind, entry.gate, entry.inverse ]
      assert_equal %w[ allowed allowed allowed forbidden_presence ], entry.presence.values_at("owner", "relay", "agent", "unattended")
      Brain::Commands::Catalog.entries.select { it.owner == "pedidos_demo" }.each do |served|
        assert JSONSchemer.schema(served.schema).valid?(served.example), served.name
        assert_no_match(/translation missing/i, [ served.summary, served.ui ].join)
      end

      token = mcp_token(:write)
      mcp_initialize(token:)
      assert_includes mcp_tools(token:).pluck("name"), "brain_pedidos_demo"
      made, failed = mcp_call("brain_pedidos_demo", { action: "create", params: { cliente: "Heitor", recado: "a\u2028b\u202E\u0085<b>", prov: "observado", source: "balcão" } }, token:)
      assert_equal [ false, "a\u2028b\u202E\u0085<b>" ], [ failed, made.dig("data", "fields", "recado") ]
      # What a reader could not see is written out in the answer itself.
      assert_no_match(/[\u2028\u202E\u0085]/, response.parsed_body.dig("result", "content", 0, "text"))
    end
  end

  test "is no command while the extension is off, or its package is gone, and the records stay" do
    on do
      call :post, "create", { cliente: "Heitor" }, :agent
      turn_off "pedidos_demo"
      assert_equal "not_found", refused(:get, "show", { code: "PED-0001" }, :agent)
      assert_nil Brain::Commands::Catalog.find("pedidos_demo.show")
    end

    get "/pedidos_demo/show.json", params: { code: "PED-0001" }, headers: headers_of(:agent)
    assert_response :not_found
    assert_equal({ "cliente" => "Heitor" }, ExtensionRecord.sole.fields)
  end

  test "is undone and redone by the Core's own undo, by its page too, which shows the text as text" do
    on do
      call :post, "create", { cliente: "<script>alert(1)</script>", recado: "\u202E" }, :agent
      event = Event.order(:id).last
      get dev_session_path
      get "/atividade"
      assert_select "script", text: /alert/, count: 0
      assert_match "PED-0001", response.body

      assert_difference(-> { ExtensionRecord.count }, -1) { post "/eventos/#{event.id}/desfazer.json", params: {}.to_json, headers: { "Content-Type" => "application/json" } }
      assert_difference(-> { ExtensionRecord.count }, 1) { post "/eventos/#{Event.order(:id).last.id}/desfazer.json", params: {}.to_json, headers: { "Content-Type" => "application/json" } }
      assert_equal "<script>alert(1)</script>", ExtensionRecord.sole.document["cliente"]
    end
  end

  test "answers a list by its size too, says there is more, and goes on to the end" do
    long = "é\"\n" * 3_000
    write_records(records: records_with(fields: { "recado" => { "type" => "text", "max" => 10_000 } }))
    on do
      acting_as(:owner) { 60.times { add_order({ "recado" => long }) } }
      after, codes, pages = nil, [], 0
      loop do
        page = call(:get, "list", { after: }.compact, :agent)
        assert_operator response.body.bytesize, :<, 400.kilobytes
        assert_equal [ 60, page["next"].present? ], page.values_at("total", "more")
        codes += page["records"].pluck("code")
        pages += 1
        after = page["next"] or break
      end
      assert_equal (1..60).map { "PED-%04d" % it }, codes
      assert_operator pages, :>, 2
    end
  end

  test "answers a record larger than a page by itself" do
    on do
      stub_const(Brain::Extensions::Declarative::Command, :PAGE_BYTES, 10) do
        acting_as(:owner) { 2.times { add_order } }
        assert_equal [ [ "PED-0001" ], true, "PED-0001" ], call(:get, "list", {}, :agent).then { [ it["records"].pluck("code"), it["more"], it["next"] ] }
      end
    end
  end

  # With no page there is nowhere to land after the act, so the form's face is refused before it.
  test "refuses the page's face before it writes, while the package has no page" do
    on do
      get dev_session_path
      assert_no_difference([ -> { ExtensionRecord.count }, -> { Event.count } ]) do
        post "/pedidos_demo/create", params: { cliente: "Heitor" }
        assert_response :not_acceptable
      end
    end
  end

  test "keeps what is written in a record out of the log, whatever the package calls it, over JSON and MCP" do
    on do
      log = StringIO.new
      logged(log) do
        call :post, "create", { cliente: "sentinela-demo", recado: "sentinela-demo" }, :agent
        token = mcp_token(:write)
        mcp_initialize(token:)
        assert_equal false, mcp_call("brain_pedidos_demo", { action: "create", params: { cliente: "sentinela-demo", prov: "observado", source: "balcão" } }, token:).last
      end
      assert_equal 2, log.string.scan("Processing by ExtensionCommandsController#call").size
      assert_match(/Parameters: \{.*\[FILTERED\]/, log.string)
      assert_not_includes log.string, "sentinela-demo"
    end
  end

  # A command that takes some fields takes no other, and one that writes the whole says what it must.
  test "limits a command to the fields it names" do
    write_records(commands: { "abrir" => { "act" => "create", "record" => "pedido", "fields" => %w[ cliente ] }, "pagar" => { "act" => "revise", "record" => "pedido", "fields" => %w[ pago ] }, "revise" => COMMANDS["revise"] })
    on do
      call :post, "abrir", { cliente: "Heitor" }, :agent
      assert_equal "usage", refused(:post, "abrir", { cliente: "Heitor", pago: true }, :agent)
      assert_equal "usage", refused(:post, "pagar", { code: "PED-0001", clear: [ "cliente" ] }, :agent)
      assert_equal [ "pago" ], call(:post, "pagar", { code: "PED-0001", pago: true }, :agent)["changed"]
    end
  end

  private
    # What production writes, at its level.
    def logged(io)
      logger = ActiveSupport::Logger.new(io, level: :info)
      previous = [ ActionController::Base.logger, Rails.logger ]
      ActionController::Base.logger = Rails.logger = logger
      yield
    ensure
      ActionController::Base.logger, Rails.logger = previous
    end

    def on(&)
      with_packages do |registry|
        assert_empty registry.broken
        turn_on_package
        let_agents_bring_all
        @tokens = { agent: mcp_token(:write), relay: mcp_token(:relay), unattended: mcp_token(:unattended) }
        yield
      end
    end

    def headers_of(who) = { "Content-Type" => "application/json", "Authorization" => ("Bearer #{@tokens.fetch(who)}" if who) }.compact

    # The owner speaks from his own session (no token). An agent says where a fact came from; a relay passes his words.
    def ask(verb, name, params, who, sourced: true)
      reset!
      get dev_session_path if who.nil?
      path = "/pedidos_demo/#{name}.json"
      return get(path, params:, headers: headers_of(who).except("Content-Type")) if verb == :get

      extra = who.nil? || !sourced ? {} : { prov: "observado", source: "balcão", quote: ("pode anotar" if who == :relay) }.compact
      post path, params: { **params, **extra }.to_json, headers: headers_of(who)
    end

    def call(...)
      ask(...)
      assert_response :success, response.body
      response.parsed_body.fetch("data")
    end

    def refused(...)
      ask(...)
      response.parsed_body.dig("error", "code")
    end
end
