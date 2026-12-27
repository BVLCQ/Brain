require "test_helper"
require "support/package_fixtures"
require "support/map_export_fixtures"

# The kind of export a package brings (P7-01e, ADR-0030 item 18), by the Core's own command, shelf, undo and Drive, with the
# package there, off, gone and changed.
class DeclarativeExportsTest < ActionDispatch::IntegrationTest
  include DiskFixtures, FakeDocs, McpCalls, PackageFixtures

  KIND = "pedidos_demo_resumo"
  TITLE = "“Resumo”, da extensão “Demo pedidos_demo”"
  TEMPLATE = "## Pedidos\n{% for pedido in records.pedido %}\n- {{ pedido.cliente }}: {{ pedido.recado }}\n{% endfor %}"

  setup do
    @before = loaded_now
    bring
    turn_on_package
    acting_as(:owner) { add_order({ "cliente" => "heitor-demo", "recado" => "Broa" }) }
    host! "127.0.0.1:3000"
    get dev_session_path
  end

  teardown { put_back(@before) }

  test "is exported by the Core's command, in his words and by MCP, with its files, its name and its undo" do
    post exports_path(format: :json), params: { export: { kind: KIND } }, as: :json
    assert_response :created
    first = Export.sole
    assert_equal "#{first.code}: #{TITLE} em Markdown e em página HTML, na pasta de exportação.", response.parsed_body["summary"]
    assert_equal "# Resumo\n\nExportado em #{first.exported_on.strftime("%d/%m/%Y")}. Mostra como estava nesse dia.\n\nMontado com um modelo da extensão “Demo pedidos\\_demo”, que não é do Brain.\n\n## Pedidos\n\n- heitor-demo: Broa\n", file.read

    revise("recado" => "Sonho")
    body, failed = mcp_call("brain_doors", { action: "export", params: { kind: KIND }, quote: "exporta os pedidos" }, token: mcp_token(:relay))
    assert_not failed, body.inspect
    assert_includes file.read, "Sonho"
    undo(exported(Export.last))
    assert_includes file.read, "Broa"

    refused, = mcp_call("brain_doors", { action: "export", params: { kind: KIND, subject: "GOAL-91" }, quote: "exporta" }, token: mcp_token(:relay))
    assert_equal "#{TITLE} não é de um registro só: exporte sem dizer qual. Nada foi gravado.", refused.dig("error", "message")
  end

  test "keeps the export's name, text and undo with its package off, gone or changed" do
    export = acting_as(:owner) { Export.write(kind: KIND) }
    text = file.read
    changes = {
      "off" => -> { acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").turn_off } },
      "gone" => -> { FileUtils.rm_rf(@packages.join("pedidos_demo")); read_packages },
      "changed" => -> { bring(templates: { "resumo" => "outro texto" }, word: "Outra coisa") },
      "with no template" => -> { bring(templates: {}) }
    }
    changes.each do |why, change|
      change.call
      get export_path(export)
      assert_response :success, why
      assert_select "dd", { text: TITLE }, why
      assert_equal [ TITLE, text ], [ Export.find(export.id).kind_title, export.kept_text("md").force_encoding("UTF-8") ], why
      undo(exported(export))
      assert_not file.exist?, why
      undo(export.events.where(action: "export_undone").last)
      assert_equal text, file.read, why
    end

    refused = assert_raises(Export::Refused) { acting_as(:owner) { Export.write(kind: KIND) } }
    assert_equal :kind_unknown, refused.reason
    bring
    refused = assert_raises(Export::Refused) { acting_as(:owner) { Export.write(kind: KIND) } }
    assert_equal "A extensão pedidos_demo está desligada: #{TITLE} não pode ser exportado. Nada foi gravado.", refused.message
  end

  test "waits for his yes to go to Drive, and says there when it is too long, as any other" do
    open_the_drive
    acting_as(:owner) { Export.write(kind: KIND, drive: FakeDocs::LINK) }
    assert_equal "waiting", fresh(Export.last).standing
    get reviews_path
    assert_select "main", text: /Enviar ao Drive: .*“Resumo”, da extensão “Demo pedidos_demo”/

    400.times { |time| ExtensionRecord.insert!({ extension: "pedidos_demo", record_type: "pedido", code: "PED-#{100 + time}", schema_version: 1, state: "recebido", document: { cliente: "caio-demo", recado: "é" * 500 }, created_at: Time.current, updated_at: Time.current }) }
    acting_as(:owner) { Export.write(kind: KIND, drive: FakeDocs::LINK) }
    assert_equal "held", fresh(Export.last).standing
    get export_path(Export.last)
    assert_select "[data-standing]", text: /longo demais/
  end

  # Whether the record changed is told by what the export was made from, and no page renders a template to know it.
  test "says on its page and in Revisão that the record changed, and renders no template there" do
    open_the_drive
    bring(templates: { "resumo" => "{{ today }}\n#{TEMPLATE}" })
    export = acting_as(:owner) { Export.write(kind: KIND, drive: FakeDocs::LINK) }
    without_rendering do
      assert_equal false, fresh(export).changed?
      travel(3.days) { assert_equal false, fresh(export).changed?, "another day is no change of the record" }

      revise("recado" => "Sonho")
      assert_equal true, fresh(export).changed?
      get export_path(export)
      assert_select "[data-changed]", 1
      get reviews_path(tipo: "exportacoes", item: export.code)
      assert_select "main", text: /O registro mudou desde esta exportação/
      revise("recado" => "Broa")
      assert_equal false, fresh(export).changed?, "back to what it said"

      { "its template" => { templates: { "resumo" => TEMPLATE } }, "a word of it" => { word: "Outra coisa" } }.each do |why, package|
        bring(**{ templates: { "resumo" => "{{ today }}\n#{TEMPLATE}" }, **package })
        assert_equal true, fresh(export).changed?, why
      end
      bring(templates: {})
      assert_nil fresh(export).changed?, "nothing to compare it with"
    end
  end

  test "breaks no page and no list when it stops, and writes nothing" do
    open_the_drive
    export = acting_as(:owner) { Export.write(kind: KIND, drive: FakeDocs::LINK) }
    bring(templates: { "resumo" => "{% for a in records.pedido %}{% for b in records.pedido %}{% for c in records.pedido %}{% for d in records.pedido %}{% endfor %}{% endfor %}{% endfor %}{% endfor %}" })
    40.times { |time| ExtensionRecord.insert!({ extension: "pedidos_demo", record_type: "pedido", code: "PED-#{100 + time}", schema_version: 1, state: "recebido", document: { cliente: "caio-demo" }, created_at: Time.current, updated_at: Time.current }) }
    before = everything

    post exports_path, params: { export: { kind: KIND, local: "true" } }
    assert_match "passa do que o Brain monta de uma vez", flash[:alert]
    assert_equal "waiting", fresh(export).standing
    without_rendering do
      [ export_path(export), reviews_path, reviews_path(tipo: "exportacoes", item: export.code), settings_extensions_path, settings_health_path, root_path ].each { |path| get path; assert_response :success, path }
      get export_path(export, format: :json)
      assert_response :success
    end
    assert_equal [ 1, before ], [ Export.count, everything ]
  end

  # `a_b` and `c`, `a` and `b_c`: one name for two things. An extension with code may have it too.
  test "leaves out the later of two packages whose template or routine has one name, and the round goes on" do
    write_records("um_demo", records: other("um", "UMA"), commands: { "list" => { "act" => "list", "record" => "um" } }, templates: { "fim_resumo" => "x" })
    write_records("um_demo_fim", records: other("dois", "DOIS"), commands: { "list" => { "act" => "list", "record" => "dois" } }, templates: { "resumo" => "x" })
    write_records("tres_demo", records: other("tres", "TRES"), commands: { "list" => { "act" => "list", "record" => "tres" } }, routines: { "fim_ver" => "list" })
    write_records("tres_demo_fim", records: other("quatro", "QUATRO"), commands: { "list" => { "act" => "list", "record" => "quatro" } }, routines: { "ver" => "list" })
    registry = read_packages

    assert_equal %w[ pedidos_demo tres_demo um_demo ], registry.packages.keys.sort
    assert_equal "O modelo “um_demo_fim_resumo” já existe em outra extensão. O pacote precisa de outro nome para ele.", registry.broken["um_demo_fim"].message
    assert_equal "A rotina “tres_demo_fim_ver” já existe em outra extensão. O pacote precisa de outro nome para ela.", registry.broken["tres_demo_fim"].message
    assert_includes Run.kinds.fetch("auto_sync").steps.map(&:key), "tres_demo_fim_ver"
  end

  # An extension with code (`loja_demo`) is loaded before any package.
  test "leaves out a package whose template or routine has the name of one of an extension with code" do
    write_records("loja_demo_fim", records: other("um", "UMA"), commands: { "list" => { "act" => "list", "record" => "um" } }, templates: { "resumo" => "x" }, routines: { "ver" => "list" })
    { "O modelo “loja_demo_fim_resumo”" => [ [], "loja_demo_fim_resumo" ], "A rotina “loja_demo_fim_ver”" => [ [ { "name" => "fim_ver", "in" => "auto_sync" } ], "loja_demo_outro" ], "" => [ [], "loja_demo_outro" ] }.each do |taken, (routines, kind)|
      registry = Brain::Extensions::Registry.new
      registry.add(Brain::Extensions::Manifest.parse({ "name" => "loja_demo", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "routines" => routines }))
      registry.register(:export_kind, extension: "loja_demo", key: kind, label: "x", build: "X")
      Brain::Extensions::Declarative::Loader.new(registry, @packages).load
      assert_equal taken, registry.broken["loja_demo_fim"]&.message.to_s.split(" já existe em outra extensão.").first.to_s
    end
  end

  test "takes a kind with the longest name there may be" do
    name, template = "a" * 40, "b" * 40
    write_records(name, records: other("longo", "LONGO"), commands: { "list" => { "act" => "list", "record" => "longo" } }, templates: { template => "Oi" })
    read_packages
    turn_on_package(name)

    post exports_path(format: :json), params: { export: { kind: "#{name}_#{template}" } }, as: :json
    assert_response :created, response.body
  end

  private
    def file = folder.join("#{Export.file_name(KIND, nil)}.md")
    def revise(values) = acting_as(:owner) { Brain::Extensions.run("pedidos_demo.revise") { ExtensionRecord.find_by!(code: "PED-0001").revise(values) } }

    def without_rendering
      template = Brain::Extensions::Declarative::Template
      original = template.instance_method(:call)
      template.define_method(:call) { raise Minitest::Assertion, "a page rendered the template" }
      yield
    ensure
      template.define_method(:call, original)
    end

    def other(type, prefix) = { type => RECORDS["pedido"].merge("prefix" => prefix) }

    def bring(templates: { "resumo" => TEMPLATE }, word: "Resumo")
      labels = labels_of("pedidos_demo", RECORDS, templates:)
      labels["pedidos_demo"]["templates"] = { "resumo" => word } if templates.any?
      write_records(templates:, labels:)
      read_packages.tap { assert_empty it.broken }
    end
end
