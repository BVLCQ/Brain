require "test_helper"
require "support/package_fixtures"

# A declarative extension's record (P7-01c, spec/02 §7, ADR-0030 items 11 to 14): judged by the package's own fields, written
# with its event by a command of that package alone, and the owner's whatever becomes of the package.
class ExtensionRecordTest < ActiveSupport::TestCase
  include PackageFixtures

  setup { write_records }

  test "creates a record with its code and its event, whoever asks for it" do
    on do
      { owner: nil, relay: "ok", agent: nil }.each_with_index do |(who, quote), index|
        record = acting_as(who) { add_order({ "paes" => 3, "recado" => "" }, **provenance_of(who)) }
        event = record.events.sole

        assert_equal [ "PED-000#{index + 1}", { "cliente" => "Heitor", "paes" => 3 }, 1 ], [ record.code, record.document, record.schema_version ]
        assert_equal [ "extension_record_created", record.code, quote.present? ], [ event.action, event.code, event.quote.present? ], who
        assert_equal record.kept(:after), event.particulars.slice("extension", "record_type", "code", "schema_version", "after")
      end
    end
  end

  test "asks an agent for where a fact came from" do
    on do
      acting_as(:owner) { @record = add_order }
      [ {}, { prov: "observado" }, { source: "balcão" } ].each do |given|
        assert_unwritten(Brain::Error::Validation) { acting_as(:agent) { add_order(**given) } }
        assert_unwritten(Brain::Error::Validation) { acting_as(:agent) { change({ "paes" => 2 }, **given) } }
      end
    end
  end

  test "writes nothing while nobody is there, an undo included" do
    on do
      event = acting_as(:owner) { (@record = add_order).events.sole }
      provenance = { prov: "observado", source: "SRC-0001" }

      assert_unwritten(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { add_order(**provenance) } }
      assert_unwritten(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { change({ "paes" => 2 }, **provenance) } }
      mine = acting_as(:agent) { add_order(**provenance) }.events.sole
      [ event, mine ].each { |theirs| assert_unwritten(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { theirs.undo(**provenance) } } }
    end
  end

  test "is written by a command of its own extension, and by nothing else" do
    write_records("outra_demo", records: { "bolo" => RECORDS["pedido"].merge("prefix" => "BOLO") }, commands: { "create" => { "act" => "create", "record" => "bolo" } })
    on do
      turn_on_package "outra_demo"
      acting_as(:owner) do
        @record = add_order
        foreign = ->(&write) { Brain::Extensions.run("outra_demo.create", &write) }

        [ -> { ExtensionRecord.add(order_type, { "cliente" => "Sonia" }) }, -> { fresh.revise({ "paes" => 9 }) }, -> { fresh.remove }, -> { fresh.update!(state: "x") }, -> { fresh.destroy! } ].each_with_index do |write, index|
          assert_equal :write_outside_command, assert_unwritten(Brain::Extensions::Refused, index.to_s, &write).reason
          assert_equal :record_not_owned, assert_unwritten(Brain::Extensions::Refused, index.to_s) { foreign.call(&write) }.reason
        end
      end
    end
  end

  test "lets an agent take back what it created itself, and put it back" do
    provenance = { prov: "observado", source: "balcão" }
    on do
      acting_as(:agent) do
        @record = add_order(**provenance)
        @record.events.sole.undo(**provenance)
        assert_not ExtensionRecord.exists?(@record.id)
        Event.order(:id).last.undo(**provenance)
      end
      assert_equal @record.kept(:after), fresh.kept(:after)
    end
  end

  test "undoes a create and does it again on the same record, with the package gone too" do
    on { acting_as(:owner) { @record = add_order({ "recado" => "Sem açúcar" }) } }
    before = @record.reload.kept(:after)
    created = @record.events.sole

    acting_as(:owner) { created.undo }
    assert_not ExtensionRecord.exists?(@record.id)
    acting_as(:owner) { @record.events.order(:id).last.undo }

    assert_nil Brain::Extensions.registry.packages["pedidos_demo"]
    assert_equal before, ExtensionRecord.find(@record.id).kept(:after)
    on { assert_equal "PED-0002", acting_as(:owner) { add_order }.code, "a number is never given twice" }
  end

  test "changes fields, empties one, says which, and is undone and redone" do
    on do
      acting_as(:owner) do
        @record = add_order({ "paes" => 3, "recado" => "Sem açúcar" })
        assert_equal %w[ recado paes ].sort, change({ "paes" => 4, "recado" => nil, "cliente" => "Heitor" }).sort
        assert_equal({ "cliente" => "Heitor", "paes" => 4 }, @record.reload.document)
        assert_no_difference(-> { Event.count }) { assert_empty change({ "paes" => 4 }) }

        @record.events.order(:id).last.undo
        assert_equal({ "cliente" => "Heitor", "paes" => 3, "recado" => "Sem açúcar" }, @record.reload.document)
        @record.events.order(:id).last.undo
        assert_equal({ "cliente" => "Heitor", "paes" => 4 }, @record.reload.document)
      end
    end
  end

  test "keeps the owner's word on a field from an agent alone, by the command and by an undo" do
    on do
      acting_as(:owner) { @record = add_order({ "paes" => 3 }) }
      his = acting_as(:owner) { change({ "paes" => 4 }) && @record.events.order(:id).last }
      provenance = { prov: "observado", source: "SRC-0001" }

      assert_unwritten(Brain::Error::GateRequired) { acting_as(:agent) { change({ "paes" => 3 }, **provenance) } }
      assert_unwritten(Brain::Error::GateRequired) { acting_as(:agent) { change({ "paes" => nil }, **provenance) } }
      assert_unwritten(Brain::Error::GateRequired) { acting_as(:agent) { his.undo(**provenance) } }
      acting_as(:agent) { change({ "recado" => "Ligar antes" }, **provenance) }
      acting_as(:relay) { change({ "paes" => 3 }) }
      assert_equal 3, @record.reload.document["paes"]
    end
  end

  test "keeps a text as it was written, whatever is in it, and nothing for an empty one" do
    odd = "linha\u2028outra\u2029mais\u0085fim\tção 👩‍🍳 <script>alert(1)</script> \u202E\e[2J\u0000"
    on do
      acting_as(:owner) do
        assert_equal odd, add_order({ "recado" => odd }).reload.document["recado"]
        assert_equal "é" * 500, add_order({ "recado" => "é" * 500 }).reload.document["recado"]
        assert_unwritten(Brain::Error::Validation) { add_order({ "recado" => "é" * 501 }) }
        [ "", " ", "\u2028", nil ].each { |empty| assert_not add_order({ "recado" => empty }).document.key?("recado"), empty.inspect }
        [ "", "\u00A0", nil ].each { |empty| assert_equal "cliente", assert_unwritten(Brain::Error::Validation) { add_order({ "cliente" => empty }) }.details[:field].to_s }
        assert_unwritten(Brain::Error::Validation) { add_order({ "codigo" => "PED-0900" }) }
      end
    end
  end

  test "links to a record that is there, of the kind the field takes, and says when it goes away and when it is back" do
    on do
      acting_as(:owner) do
        @record = add_order({ "tarefa" => " a-0901 " })
        assert_equal "TASK-0901", @record.document["tarefa"]
        { "DEC-0901" => "TASK-", "TASK-9999" => "TASK-9999", "forno" => "TASK-" }.each { |code, said| assert_includes assert_unwritten(Brain::Error::Validation) { add_order({ "tarefa" => code }) }.message, said }
      end
    end

    write_records(records: records_with(fields: { "entregue" => { "type" => "link", "to" => "WIN" } }))
    on do
      acting_as(:owner) do
        win = Win.record(title: "Primeira feira", result: "Vendeu tudo")
        @record = add_order({ "entregue" => win.code })
        assert_empty @record.reading["gone"]
        win.withdraw
        assert_equal [ [ "entregue" ], win.code ], @record.reading.then { [ it["gone"], it.dig("fields", "entregue") ] }
        change({ "paes" => 2 }) # a link that lost its record is no reason to refuse another change
        assert_unwritten(Brain::Error::Validation) { add_order({ "entregue" => win.code }) }
        Event.where(action: "win_withdrawn").last.undo
        assert_empty @record.reload.reading["gone"]
      end
    end
  end

  test "links to records of its own and of an extension it requires, off or gone, and runs nothing of that one" do
    cake = { "bolo" => { "prefix" => "BOLO", "schema_version" => 1, "title" => "nome", "fields" => { "nome" => { "type" => "text", "required" => true } } } }
    write_records("bolos_demo", records: cake, commands: { "create" => { "act" => "create", "record" => "bolo" } })
    write_records(records: records_with(fields: { "bolo" => { "type" => "link", "to" => "BOLO" }, "outro" => { "type" => "link", "to" => "PED" } }), manifest: { "requires" => { "bolos_demo" => ">=1.0" } })

    on do |registry|
      acting_as(:owner) do
        Brain::Extensions.run("bolos_demo.create") { ExtensionRecord.add(registry.packages["bolos_demo"].types.sole, { "nome" => "Cenoura" }) }
        first = add_order
        @record = add_order({ "bolo" => "BOLO-1", "outro" => first.code })
        assert_equal [ [], "BOLO-0001" ], @record.reading.then { [ it["gone"], it.dig("fields", "bolo") ] }
        assert_unwritten(Brain::Error::Validation) { add_order({ "bolo" => first.code }) }
      end
      turn_off "pedidos_demo", "bolos_demo"
      assert_empty @record.reading["gone"]
    end
    assert_equal %w[ BOLO-0001 PED-0001 ].to_set, Brain::Extensions::Declarative::Links.standing(%w[ BOLO-0001 PED-0001 BOLO-0404 ])
  end

  # A link asks which codes are there, by the table's name: it holds no record of the Core, and could write none.
  test "finds each kind of record of the Core a link may name, and only reads" do
    codes = { "TASK" => tasks(:forno), "DEC" => decisions(:vespera_natal), "WIN" => wins(:farinha), "SRC" => originals(:manual_forno), "GOAL" => Goal.first, "PROJ" => projects(:reforma) }.transform_values(&:code)
    links = Brain::Extensions::Declarative::Links
    assert_equal links::CORE.keys, codes.keys

    ApplicationRecord.while_preventing_writes do
      codes.each_value { assert_equal [ it ].to_set, links.standing([ it, "#{it}999" ]) }
      assert_equal codes.values.to_set, links.standing(codes.values)
    end
    assert_empty links::CORE.values.grep(/[A-Z]/), "a table's name, never a model"
  end

  test "reads an older record with today's fields, keeps what left, and writes it only when it fits today's" do
    on { acting_as(:owner) { @record = add_order({ "paes" => 400, "canal" => "balcao", "recado" => "Sem açúcar" }) } }
    # `recado` leaves, `endereco` comes, `paes` takes less: what a newer package says of the same type.
    newer = records_with(schema_version: 2, fields: { "recado" => nil, "endereco" => { "type" => "text", "required" => true }, "paes" => { "type" => "integer", "min" => 1, "max" => 300 } })
    write_records(records: newer)

    on do
      assert_no_changes(-> { @record.reload.attributes }) { @reading = @record.reading }
      assert_equal [ { "cliente" => "Heitor", "paes" => 400, "canal" => "balcao" }, 1, false ], @reading.values_at("fields", "schema_version", "read_only")

      acting_as(:owner) do
        assert_match "'endereco'", assert_unwritten(Brain::Error::Validation) { change({ "paes" => 300 }) }.message
        assert_match "'paes'", assert_unwritten(Brain::Error::Validation) { change({ "endereco" => "Rua A" }) }.message
        change({ "endereco" => "Rua A", "paes" => 300 })
        assert_equal [ 2, "Sem açúcar" ], [ @record.reload.schema_version, @record.document["recado"] ]

        @record.events.order(:id).last.undo
        assert_equal [ 1, 400, "Sem açúcar", false ], [ @record.reload.schema_version, @record.document["paes"], @record.document["recado"], @record.document.key?("endereco") ]
        @record.events.order(:id).last.undo
        assert_equal [ 2, 300 ], [ @record.reload.schema_version, @record.document["paes"] ]
      end
    end
  end

  test "reads and never changes a record a newer version wrote, until that one is back, and one whose package is gone" do
    write_records(records: records_with(schema_version: 3))
    on { acting_as(:owner) { @record = add_order({ "paes" => 3 }) } }

    write_records
    on do
      assert_equal [ 3, true, 3 ], @record.reading.values_at("schema_version", "read_only").push(@record.fields["paes"])
      assert_match "versão 3", acting_as(:owner) { assert_unwritten(Brain::Error::Validation) { change({ "paes" => 4 }) } }.message
    end

    assert_nil @record.type
    assert_equal [ { "cliente" => "Heitor", "paes" => 3 }, true ], @record.reading.values_at("fields", "read_only")
    assert_nil @record.reading["title"]

    write_records(records: records_with(schema_version: 3))
    on { assert_equal [ "paes" ], acting_as(:owner) { change({ "paes" => 4 }) } }
  end

  # An undo is of what was written, so no version of the package stands in its way (ADR-0030 item 12).
  test "undoes and redoes, under an older package, what a newer one wrote, with the newer version" do
    write_records(records: records_with(schema_version: 3, fields: { "endereco" => { "type" => "text" } }))
    on do
      acting_as(:owner) do
        @untouched = add_order({ "endereco" => "Rua C" })
        @record = add_order({ "endereco" => "Rua A" })
        change({ "endereco" => "Rua B", "paes" => 4 })
      end
    end

    write_records
    on do
      acting_as(:owner) do
        2.times do |time|
          @record.events.order(:id).last.undo
          was = time.zero? ? { "cliente" => "Heitor", "endereco" => "Rua A" } : { "cliente" => "Heitor", "endereco" => "Rua B", "paes" => 4 }
          assert_equal [ was, 3, true ], [ @record.reload.document, @record.schema_version, @record.reading["read_only"] ]
        end

        @untouched.events.sole.undo
        assert_not ExtensionRecord.exists?(@untouched.id)
        Event.order(:id).last.undo
        assert_equal @untouched.kept(:after), ExtensionRecord.find(@untouched.id).kept(:after)
      end
    end
  end

  # What was his of a package that is gone is not the next one's, though it took the prefix; and the numbers go on.
  test "keeps a gone package's records from another that takes its prefix" do
    on { acting_as(:owner) { @record = add_order } }
    FileUtils.rm_rf(@packages.join("pedidos_demo"))
    write_records("outra_demo")

    with_packages do |registry|
      turn_on_package "outra_demo"
      type = registry.packages["outra_demo"].types.sole
      theirs = acting_as(:owner) { Brain::Extensions.run("outra_demo.create") { ExtensionRecord.add(type, { "cliente" => "Sonia" }) } }

      assert_equal [ "PED-0002", [ theirs ] ], [ theirs.code, ExtensionRecord.of(type).to_a ]
      assert_equal 1, Extension::RecordTable.of("outra_demo").sole.count
      assert_not Extension::RecordTable.of("outra_demo").sole.holds?(@record.code)
      assert_nil Brain::Extensions.registry.record_type_of("ExtensionRecord")
      assert_equal({ "cliente" => "Heitor" }, @record.reload.fields)
    end
  end

  test "is no record another extension or a document's link reads by code" do
    on do
      acting_as(:owner) do
        @record = add_order
        assert_nil Brain::Extensions.find_record(@record.code)
        assert_empty Brain::Extensions.records("pedidos_demo.pedido")
        assert_raises(Brain::Error::Validation) { DocLink.link(target: @record.code, kind: "outro", ref: "https://forno-demo.example/ficha") }
        assert_empty JumpMenu.new(@record.code).results.select { it.code == @record.code }
      end
    end
  end

  private
    def on(name = "pedidos_demo")
      with_packages do |registry|
        assert_empty registry.broken
        turn_on_package name unless Extension.exists?(name:, enabled: true)
        yield registry
      end
    end

    def change(values, **provenance)
      @record = fresh
      Brain::Extensions.run("pedidos_demo.revise") { @record.revise(values, **provenance) }
    end

    def fresh = ExtensionRecord.find(@record.id)

    def assert_unwritten(error, message = nil, &)
      raised = nil
      assert_no_difference([ -> { ExtensionRecord.count }, -> { Event.count } ]) do
        assert_no_changes(-> { ExtensionRecord.order(:id).map { it.kept(:after) } }) { raised = assert_raises(error, *message, &) }
      end
      raised
    end
end
