require "test_helper"
require "support/package_fixtures"
require "support/export_fixtures"
require "support/disk_fixtures"

# The export of all an extension's records (P7-06e, J-03, R14, ADR-0030 item 71): everything of them, readable without Brain, and his alone.
class Extension::RecordsTest < ActiveSupport::TestCase
  include PackageFixtures, ExportFixtures, DiskFixtures

  # Every kind of line's end, a formula, what Markdown and HTML would read as theirs, and what nobody sees.
  HARD = "=SOMA(A1:A9)\n| um | dois |\u2028```\u2029</pre><script>x</script>\u0085fim\u200B \u{1F950}"
  # The type he had before, with a field and a type that today's version does not have.
  BEFORE = { **PackageFixtures::RECORDS, "fornada" => { "prefix" => "FOR", "schema_version" => 1, "title" => "pao", "fields" => { "pao" => { "type" => "text", "required" => true } } } }.freeze

  test "has every field of every record as it is kept, whatever an older version had, in both files, with the hard characters exact" do
    loaded do
      older_records
      write_records(records: records_with(fields: { "recado" => nil }))
      read_packages

      files = exported
      data = whole_of(files["md"])
      assert_equal ExtensionRecord.order(:id).map { it.attributes.slice("code", "record_type", "state", "schema_version", "document") }, data["records"].map { it.except("created_at", "updated_at") }
      assert_equal [ "Heitor", HARD ], data["records"].first["document"].values_at("cliente", "recado")
      assert_equal data, JSON.parse(Nokogiri::HTML5(files["html"]).at_css("[data-whole] pre").text)

      assert_no_match(/[\u2028\u2029\u0085\u200B]/, files["md"])
      assert_includes files["md"], '\u2028'
      assert_empty Nokogiri::HTML5(files["html"]).css("script").map(&:text).grep(/\Ax\z/), "no text of a record is markup"
    end
  end

  test "is read as a table of each type, in the package's words, with the codes and the lines of a text kept" do
    loaded do
      older_records
      page = Nokogiri::HTML5(exported["html"])
      assert_equal [ "Fornada (1)", "Pedido (2)" ], page.css("main section h2").map(&:text)
      orders = page.css("main section").last
      assert_equal %w[ Código Estado Cliente Recado Paes Total Pago Entrega Canal Tarefa ], orders.css("th").first(10).map(&:text)
      cells = orders.css("tbody tr").first.css("td").map(&:text)
      assert_equal [ "PED-0001", "Recebido", "Heitor" ], cells.first(3)
      assert_match(/\A=SOMA\(A1:A9\)\n/, cells[3])
      assert_equal [ "12", "42.50", "sim", "08/01/2027", "Balcao", "TASK-0901" ], cells[4..9]
      assert_includes exported["md"].lines.grep(/PED-0001/).first, "=SOMA(A1:A9)<br>\\| um \\| dois \\|"
    end
  end

  test "works for one that is off, broken or gone, with the names the fields were written by, and says that" do
    loaded do
      older_records
      acting_as(:owner) { row.turn_off }
      assert_equal 3, whole_of(exported["md"])["records"].size

      @packages.join("pedidos_demo/extension.yml").write("isto não é um manifesto")
      read_packages
      assert_not Brain::Extensions.registry.packages.key?("pedidos_demo")
      text = exported["md"]
      assert_equal 3, whole_of(text)["records"].size
      assert_match "Ela não estava carregada no Brain", text
      assert_match "| Código | Estado | cliente | recado |", text
      assert_match(/^## fornada \(1\)$/, text)
    end
  end

  test "says plainly that they are too many for one file, and writes nothing" do
    loaded do
      older_records
      redefine(Extension::Records, :MAX_BYTES, 10) do
        assert Extension::Records.new("pedidos_demo").too_big?
        error = assert_raises(Brain::Extensions::Refused) { in_person { Extension::Records.export(%w[ pedidos_demo ]) } }
        assert_match(/não foram exportados, e por isso nada mudou.*passam de/, error.message)
      end
      assert_equal 0, Export.count
      assert_empty folder.glob("brain-records*")
    end
  end

  test "only he exports them, on the page, and never to Drive" do
    loaded do
      older_records
      %i[ owner agent relay unattended ].each do |who| # the owner too, anywhere but on the page
        assert_raises(Brain::Error, who.to_s) { acting_as(who) { Export.write(kind: "records", subject: "pedidos_demo") } }
      end
      assert_equal :records_stay, assert_raises(Export::Refused) { in_person { Export.write(kind: "records", subject: "pedidos_demo", drive: "https://drive.google.com/drive/folders/pasta-demo-123") } }.reason
      assert_equal :subject_unknown, assert_raises(Export::Refused) { in_person { Export.write(kind: "records", subject: "outra_demo") } }.reason
      assert_equal 0, Export.count
    end
  end

  test "a file is his alone, a new export keeps the one before, and Desfazer brings it back" do
    loaded do
      older_records
      first = in_person { Extension::Records.export(%w[ pedidos_demo ]) }.sole
      file = folder.join("brain-records-pedidos_demo.md")
      assert_equal 0o600, file.stat.mode & 0o777
      before = file.read
      assert_not first.drive.changed?

      acting_as(:owner) { add_order({ "cliente" => "Marina" }) }
      assert Export.find(first.id).drive.changed?
      second = in_person { Extension::Records.export(%w[ pedidos_demo ]) }.sole
      assert_equal 4, whole_of(file.read)["records"].size
      in_person { undo(exported_event(second)) }
      assert_equal before, file.read
    end
  end

  private
    def loaded
      with_packages do
        write_records(records: BEFORE, commands: { **PackageFixtures::COMMANDS, "assar" => { "act" => "create", "record" => "fornada" } })
        read_packages
        turn_on_package
        yield
      end
    end

    def older_records
      acting_as(:owner) do
        add_order({ "recado" => HARD, "paes" => 12, "total" => "42.50", "pago" => true, "entrega" => "2027-01-08", "canal" => "balcao", "tarefa" => "TASK-0901" })
        add_order({ "cliente" => "Sônia" })
        Brain::Extensions.run("pedidos_demo.assar") { ExtensionRecord.add(Brain::Extensions.registry.packages["pedidos_demo"].types.find { it.name == "fornada" }, { "pao" => "Centeio" }) }
      end
    end

    def row = Extension.find_by!(name: "pedidos_demo")
    def exported = Export::Kind.find("records").files("pedidos_demo")
    def exported_event(export) = export.events.find_by!(action: "export_exported")
    def whole_of(markdown) = JSON.parse(markdown[/^```json\n(.*)^```$/m, 1])

    def redefine(owner, name, value)
      before = owner.const_get(name)
      silence_warnings { owner.const_set(name, value) }
      yield
    ensure
      silence_warnings { owner.const_set(name, before) }
    end
end
