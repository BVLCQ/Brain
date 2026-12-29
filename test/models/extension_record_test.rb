require "test_helper"
require "support/package_fixtures"

# A declarative extension's record (P7-01c, spec/02 §7, ADR-0030 items 11 to 14): judged by the package's own fields, written
# with its event by a command of that package alone, and the owner's whatever becomes of the package.
class ExtensionRecordTest < ActiveSupport::TestCase
  include PackageFixtures

  SOURCED = { prov: "observado", source: "balcão" }.freeze

  setup { write_records }

  test "creates a record with its code and its event, whoever asks for it" do
    on do
      { owner: nil, relay: "ok", agent: nil }.each_with_index do |(who, quote), index|
        record = acting_as(who) { add_order({ "paes" => 3, "recado" => "" }, **provenance_of(who)) }
        event = record.events.sole

        assert_equal [ "PED-000#{index + 1}", { "cliente" => "Heitor", "paes" => 3 }, 1 ], [ record.code, record.document, record.schema_version ]
        assert_equal [ "extension_record_created", record.code, quote.present? ], [ event.action, event.code, event.quote.present? ], who
        assert_equal record.kept(:after), event.particulars.slice("extension", "record_type", "code", "schema_version", "state", "after")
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
        assert_match "“Endereco”", assert_unwritten(Brain::Error::Validation) { change({ "paes" => 300 }) }.message
        assert_match "“Paes”", assert_unwritten(Brain::Error::Validation) { change({ "endereco" => "Rua A" }) }.message
        change({ "endereco" => "Rua A", "paes" => 300 })
        assert_equal [ 2, "Sem açúcar" ], [ @record.reload.schema_version, @record.document["recado"] ]

        @record.events.order(:id).last.undo
        assert_equal [ 1, 400, "Sem açúcar", false ], [ @record.reload.schema_version, @record.document["paes"], @record.document["recado"], @record.document.key?("endereco") ]
        @record.events.order(:id).last.undo
        assert_equal [ 2, 300 ], [ @record.reload.schema_version, @record.document["paes"] ]
      end
    end
  end

  test "judges what the writer reaches, and of the rest only what a record cannot be without" do
    on { acting_as(:owner) { @record = add_order({ "canal" => "balcao", "paes" => 3 }) } }
    write_records(records: records_with(schema_version: 2, fields: { "canal" => { "type" => "choice", "options" => %w[ mensagem ] }, "paes" => { "type" => "integer", "min" => 5, "required" => true } }))

    on do
      acting_as(:owner) do
        assert_match "“Paes”", assert_unwritten(Brain::Error::Validation) { change({ "cliente" => "Marina" }, taken: %w[ cliente ]) }.message
        assert_match "“Canal”", assert_unwritten(Brain::Error::Validation) { change({ "paes" => 6 }) }.message
        assert_match "“Canal”", assert_unwritten(Brain::Error::Validation) { change({ "canal" => "carta", "paes" => 6 }, taken: %w[ paes ]) }.message
        change({ "paes" => 6 }, taken: %w[ paes ])
        assert_equal({ "cliente" => "Heitor", "canal" => "balcao", "paes" => 6 }, @record.reload.document)
      end
    end
  end

  # A package that had such a field before the name was kept is left out, with the reason, and every value stays.
  test "keeps a record whose package has a field named after a form's own, and has it back once the field has another name" do
    on { acting_as(:owner) { @record = add_order } }
    @record.update_columns(document: kept = { "cliente" => "Heitor", "elements" => "farinha, sal" })
    write_records(records: records_with(fields: { "elements" => { "type" => "text" } }))
    with_packages do |registry|
      assert_match "elements", registry.broken.fetch("pedidos_demo").message
      assert_equal [ kept, true ], fresh.reading.values_at("fields", "read_only")
    end

    write_records(records: records_with(schema_version: 2, fields: { "ingredientes" => { "type" => "text" } }))
    on do
      acting_as(:owner) { change({ "ingredientes" => "farinha, sal" }) }
      assert_equal kept.merge("ingredientes" => "farinha, sal"), @record.reload.document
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

  test "starts in the first state, and goes on by the moves of its package alone" do
    on do
      acting_as(:owner) do
        @record = add_order
        assert_equal [ "recebido", [ "pedidos_demo.move" ] ], @record.reading.values_at("state", "moves")

        %w[ terminar refazer entregar devolver sumido ].each { |name| assert_match "Recebido", assert_unwritten(Brain::Error::Validation) { move(name) }.message }
        assert_no_changes(-> { fresh.slice("document", "schema_version") }) { move "comecar" }
        assert_equal [ "producao", { "extension" => "pedidos_demo", "record_type" => "pedido", "move" => "comecar", "before" => { "state" => "recebido" }, "after" => { "state" => "producao" } } ],
          [ fresh.state, @record.events.order(:id).last.particulars ]
        assert_equal %w[ pedidos_demo.terminar pedidos_demo.devolver ], fresh.open_moves
      end
    end
  end

  test "asks an agent for where a move came from, and lets nobody move it while no one is there" do
    on do
      acting_as(:owner) { @record = add_order }
      assert_unwritten(Brain::Error::Validation) { acting_as(:agent) { move("comecar") } }
      assert_unwritten(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { move("comecar", **SOURCED) } }
      acting_as(:agent) { move("comecar", **SOURCED) }
      acting_as(:relay) { move("terminar") }
      assert_equal %w[ extension_record_created extension_record_moved extension_record_moved ], @record.events.order(:id).pluck(:action)
    end
  end

  test "keeps a move with a gate for the owner, in person or with his words, and asks why where it says" do
    on do
      acting_as(:owner) { @record = add_order; move("comecar"); move("terminar") }

      { "devolver" => {}, "entregar" => { reason: "Pago" } }.each do |name, given|
        assert_equal @record.code, assert_unwritten(Brain::Error::GateRequired) { acting_as(:agent) { move(name, **given, **SOURCED) } }.details[:review_code]
        assert_unwritten(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { move(name, **given, **SOURCED) } }
      end
      [ nil, "", " \u2028" ].each { |reason| assert_equal "reason", assert_unwritten(Brain::Error::Validation) { acting_as(:owner) { move("entregar", reason:) } }.details[:field] }

      acting_as(:relay) { move("entregar", reason: " Pago na\nhora ") }
      event = @record.events.order(:id).last
      assert_equal [ "extension_record_settled", "Pago na hora", true ], [ event.action, event.particulars["reason"], event.quote.present? ]
    end
  end

  # Both read the record in the same state; the second finds what the first left.
  test "makes one of two moves at once" do
    on do
      acting_as(:owner) do
        @record = add_order
        one, other = fresh, fresh
        Brain::Extensions.run("pedidos_demo.move") { one.move("comecar") }
        assert_unwritten(Brain::Error::Validation) { Brain::Extensions.run("pedidos_demo.move") { other.move("comecar") } }
      end
    end
  end

  test "undoes and redoes a move, whoever may make it, with the package gone too" do
    on do
      acting_as(:owner) { @record = add_order }
      acting_as(:agent) { move("comecar", **SOURCED); move("terminar", **SOURCED); 2.times { last_event.undo(**SOURCED) } }
      assert_equal [ "pronto", %w[ recebido producao pronto producao pronto ] ], [ fresh.state, states ]

      acting_as(:owner) { move("entregar", reason: "Pago") }
    end

    settled = last_event
    assert_unwritten(Brain::Error::GateRequired) { acting_as(:agent) { settled.undo(**SOURCED) } }
    acting_as(:relay) { settled.undo }
    assert_equal [ "pronto", "extension_record_settled" ], [ fresh.state, last_event.action ]
    assert_unwritten(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { last_event.undo(**SOURCED) } }
    acting_as(:owner) { last_event.undo }
    assert_equal "retirado", fresh.state
  end

  # The way back is his (`devolver`): an agent that may go there by no command does not by an undo, even of its own move.
  test "never goes around a gate by an undo" do
    on do
      acting_as(:owner) { @record = add_order }
      acting_as(:agent) { move("comecar", **SOURCED) }
      assert_unwritten(Brain::Error::GateRequired) { acting_as(:agent) { last_event.undo(**SOURCED) } }
      acting_as(:relay) { last_event.undo }
      assert_equal [ "recebido", "extension_record_settled" ], [ fresh.state, last_event.action ]
      assert_unwritten(Brain::Error::GateRequired) { acting_as(:agent) { last_event.undo(**SOURCED) } }
      acting_as(:relay) { move("comecar") }
      acting_as(:agent) { move("terminar", **SOURCED) }
    end

    # No package is there to say whose the way back is.
    assert_unwritten(Brain::Error::GateRequired) { acting_as(:agent) { last_event.undo(**SOURCED) } }
    acting_as(:owner) { last_event.undo }
    assert_equal "producao", fresh.state
  end

  test "keeps a record in a state its package has no more, and one from before there were states" do
    write_records(records: records_with(states: nil, moves: nil, computed: nil), commands: COMMANDS.slice("create", "revise"))
    on { acting_as(:owner) { @record = add_order } }
    assert_nil fresh.state

    write_records
    on do
      assert_equal [ "recebido", [ "pedidos_demo.move" ] ], fresh.reading.values_at("state", "moves")
      acting_as(:owner) { move("comecar"); last_event.undo; last_event.undo }
    end

    moves = { "entregar" => { "from" => %w[ recebido ], "to" => "retirado" } }
    write_records(records: records_with(states: %w[ recebido retirado ], moves:), commands: COMMANDS.slice("create", "revise", "entregar"))
    on do
      assert_equal [ "producao", [], false ], fresh.reading.values_at("state", "moves", "read_only")
      acting_as(:owner) do
        assert_match "“producao”", assert_unwritten(Brain::Error::Validation) { move("entregar", by: "entregar") }.message
        change({ "paes" => 4 })
        assert_equal "producao", fresh.state
        [ last_event, @record.events.where(action: "extension_record_moved").order(:id).last ].each(&:undo)
      end
      assert_equal "recebido", fresh.state
    end
  end

  test "moves nothing a newer version wrote, or whose package is gone" do
    write_records(records: records_with(schema_version: 3))
    on { acting_as(:owner) { @record = add_order } }
    write_records
    on do
      assert_empty fresh.open_moves
      assert_match "versão 3", acting_as(:owner) { assert_unwritten(Brain::Error::Validation) { move("comecar") } }.message
    end
    assert_equal [ "recebido", [], {}, {} ], fresh.reading.values_at("state", "moves", "computed", "failed")
  end

  test "keeps the state through a removal and its undo" do
    on do
      acting_as(:owner) do
        @record = add_order
        move("comecar")
        Brain::Extensions.run("pedidos_demo.create") { fresh.remove }
        Event.where(action: "extension_record_removed").sole.undo
        assert_equal "producao", fresh.state
      end
    end
  end

  # A field that was a text and is a date now, among sound records: the list is read whole.
  test "reads a list whose records kept what today's fields refuse" do
    write_records(records: records_with(fields: { "entrega" => { "type" => "text", "max" => 10_000 }, "paes" => { "type" => "text" } }, computed: nil))
    on do
      acting_as(:owner) do
        [ "2026-12-01 ou 2027-01-20, a confirmar", "#{"9" * 9_000}-12-01", "2026-12-01" ].each { |entrega| @record = add_order({ "entrega" => entrega, "paes" => "3 dúzias" }) }
      end
    end

    write_records(records: records_with(schema_version: 2, computed: RECORDS["pedido"]["computed"].merge("prazo" => { "type" => "date", "formula" => "entrega" }, "dobro" => { "type" => "number", "formula" => "paes * 2" })))
    on do
      bad, year, good = ExtensionRecord.readings(ExtensionRecord.order(:id).to_a)
      [ bad, year ].each { |reading| assert_equal [ nil, nil, { "atrasado" => "unfit", "prazo" => "unfit", "dobro" => "unfit" } ], [ *reading["computed"].values_at("prazo", "atrasado"), reading["failed"] ] }
      assert_equal [ "2026-12-01", { "dobro" => "unfit" } ], [ good.dig("computed", "prazo"), good["failed"] ]
    end
  end

  test "lists only the moves a command of the package makes, by that command" do
    write_records(commands: COMMANDS.slice("create", "revise").merge("anotar" => { "act" => "move", "record" => "pedido", "move" => "terminar" }, "comecar" => { "act" => "move", "record" => "pedido", "move" => "comecar" }))
    on do
      acting_as(:owner) { @record = add_order }
      assert_equal [ "pedidos_demo.comecar" ], fresh.open_moves
      acting_as(:owner) { move("comecar", by: "comecar") }
      assert_equal [ "pedidos_demo.anotar" ], fresh.open_moves
    end
  end

  test "works out its computed values each time it is read, and keeps none" do
    on do
      acting_as(:owner) do
        @record = add_order({ "total" => "42.50", "entrega" => "2026-12-24" })
        travel_to(Time.utc(2026, 12, 24, 15)) { assert_equal({ "falta" => "42.50", "atrasado" => false }, fresh.reading["computed"]) }
        travel_to(Time.utc(2026, 12, 25, 15)) { assert_equal true, fresh.reading.dig("computed", "atrasado") }
        change({ "pago" => true })
        assert_equal "0.00", fresh.reading.dig("computed", "falta")
        assert_equal %w[ cliente entrega pago total ], fresh.document.keys.sort
        assert_unwritten(Brain::Error::Validation) { change({ "falta" => "1.00" }) }
        assert_unwritten(Brain::Error::Validation) { add_order({ "falta" => "1.00" }) }
      end
    end
  end

  private
    def move(name, by: "move", **given) = Brain::Extensions.run("pedidos_demo.#{by}") { fresh.move(name, **given) }
    def last_event = Event.where(eventable: @record).order(:id).last
    # Where it started, and where each move left it.
    def states = [ "recebido", *@record.events.where(action: "extension_record_moved").order(:id).map { it.particulars.dig("after", "state") } ]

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
