require "test_helper"
require "support/package_fixtures"

# What a package says of its records, its commands and its words (P7-01c, ADR-0030 items 11 to 13), judged whole before
# anything of it is loaded: one rule broken leaves the package out, and says which and where.
class Brain::Extensions::Declarative::RecordsTest < ActiveSupport::TestCase
  include PackageFixtures

  test "reads a sound package: its types, its words and its commands" do
    package = read(write_records)
    type = package.types.sole

    assert_equal [ "pedido", "PED", 1, "cliente", "Pedido", [ "TASK" ] ], [ type.name, type.prefix, type.schema_version, type.title, type.label, type.links.map(&:to) ]
    assert_equal %w[ text text integer money boolean date choice link ], type.fields.values.map(&:type)
    assert_equal COMMANDS.keys.map { "pedidos_demo.#{it}" }, package.commands.map(&:key)
    assert_equal [ "recebido", "Retirado", %w[ terminar refazer devolver entregar ], %w[ falta atrasado ] ], [ type.moves.start, type.state_label("retirado"), type.moves.names - %w[ comecar ], type.computed.keys ]
    assert_empty read(write_package("so_skill_demo")).types
  end

  test "refuses parts that are not what the manifest lists, on either side" do
    { "nothing listed" => { "declarative" => {} }, "another type" => { "declarative" => { "records" => %w[ outro ], "commands" => COMMANDS.keys } },
      "one command less" => { "declarative" => { "records" => %w[ pedido ], "commands" => %w[ create ] } } }
      .each { |why, manifest| assert_refused(:package_parts_differ, write_records(manifest:), why) }

    %w[ records.yml commands.yml locales/pt-BR.yml ].each { |file| assert_refused(:package_parts_differ, write_records.tap { it.join(file).delete }, file) }
    assert_refused(:package_parts_differ, write_package(files: { "locales/pt-BR.yml" => { "pedidos_demo" => {} }.to_yaml }), "words and no records")
  end

  test "refuses a type that says what Brain does not know" do
    { "prefix" => [ nil, "P", "ped", "PEDIDOSDEMO", 7, "PED\n" ], "schema_version" => [ nil, 0, -1, "1", 1.5, true ], "title" => [ nil, "recado", "sumido", "paes", 3 ], "fields" => [ nil, [], {}, "cliente" ] }.each do |key, values|
      values.each { |value| assert_part "pedido.#{key}", write_records(records: { "pedido" => RECORDS["pedido"].merge(key => value) }), "#{key}: #{value.inspect}" }
    end

    assert_refused(:package_part_key, write_records(records: records_with(formula: "1")))
    [ "Pedido", "../pedido", "pedido_html", "html", "a" * 41 ].each { |name| assert_refused(:package_part, write_records(records: { name => RECORDS["pedido"] }), name) }
    assert_refused(:package_part, write_records(records: (1..17).to_h { [ "tipo#{it}", RECORDS["pedido"] ] }), "too many types")
    assert_part "pedido.fields", write_records(records: records_with(fields: (1..40).to_h { [ "campo#{it}", { "type" => "text" } ] })), "too many fields"
  end

  test "refuses a field of a shape it does not know, naming the place" do
    { "type" => [ nil, "float", "formula", "Text" ], "max" => [ 0, 10_001, "9", 1.5, nil ], "required" => [ nil, "yes", 1 ] }.each do |key, values|
      values.each { |value| assert_refused_field({ "type" => "text", key => value }, "#{key}: #{value.inspect}") }
    end
    [ { "type" => "integer", "min" => nil }, { "type" => "integer", "max" => nil }, { "type" => "choice", "options" => nil }, { "type" => "link", "to" => nil }, { "type" => "integer", "min" => 5, "max" => 4 }, { "type" => "integer", "min" => "1" }, { "type" => "integer", "max" => 10**12 }, { "type" => "choice" },
      { "type" => "choice", "options" => [] }, { "type" => "choice", "options" => %w[ um um ] }, { "type" => "choice", "options" => [ 1 ] }, { "type" => "choice", "options" => [ "Um dois" ] },
      { "type" => "link" }, { "type" => "link", "to" => "task" }, { "type" => "link", "to" => [ "TASK" ] }, "text", nil.to_a ].each { |field| assert_refused_field(field, field.inspect) }

    { "text" => "options", "money" => "max", "boolean" => "formula", "link" => "max" }
      .each { |type, key| assert_refused(:package_part_key, write_records(records: records_with(fields: { "novo" => { "type" => type, key => 1 } })), "#{type}.#{key}") }
  end

  test "refuses states and moves that are no whole machine, naming the place" do
    states, moves = RECORDS["pedido"].values_at("states", "moves")
    { "none" => nil, "one" => %w[ recebido ], "twice" => %w[ recebido recebido ], "no list" => "recebido", "a number" => [ "recebido", 1 ], "a sentence" => [ "recebido", "Em produção" ], "too many" => (1..21).map { "estado#{it}" } }
      .each { |why, value| assert_part "pedido.states", write_records(records: records_with(states: value)), why }
    [ nil, {}, [], "comecar" ].each { |value| assert_part "pedido.moves", write_records(records: records_with(moves: value)), value.inspect }

    { "to" => [ nil, "sumido", "recebido", [ "pronto" ] ], "from" => [ nil, [], "recebido", %w[ sumido ], %w[ recebido recebido ], [ nil ] ], "gate" => [ nil, "none", "ok", "typed", true, "Reason" ] }.each do |key, values|
      values.each { |value| assert_part "pedido.moves.comecar.#{key == "to" && value == "recebido" ? "from" : key}", write_records(records: records_with(moves: moves.merge("comecar" => moves["comecar"].merge(key => value)))), "#{key}: #{value.inspect}" }
    end
    # The one with no gate would be the way around the other's.
    assert_part "pedido.moves.atalho.from", write_records(records: records_with(moves: moves.merge("atalho" => { "from" => %w[ recebido pronto ], "to" => "retirado" }))), "around a gate"
    %w[ presence kind undo ].each { |key| assert_refused(:package_part_key, write_records(records: records_with(moves: moves.merge("comecar" => moves["comecar"].merge(key => "agent")))), key) }
    assert_equal states, read(write_records).types.sole.moves.states
  end

  test "refuses a command of a move that is not there, and a move on another act" do
    [ nil, "sumido", 1, [ "comecar" ] ].each { |move| assert_part "ir.move", write_records(commands: { "ir" => { "act" => "move", "record" => "pedido", "move" => move } }), move.inspect }
    assert_part "ir.move", write_records(commands: { "ir" => { "act" => "move", "record" => "pedido" } }), "none said"
    assert_part "ir.move", write_records(commands: { "ir" => { "act" => "show", "record" => "pedido", "move" => "comecar" } }), "a read"
    assert_part "ir.move", write_records(records: records_with(states: nil, moves: nil, computed: nil), commands: { "ir" => { "act" => "move", "record" => "pedido", "move" => "comecar" } }), "no states"
    assert_part "ir.fields", write_records(commands: { "ir" => { "act" => "move", "record" => "pedido", "move" => "comecar", "fields" => %w[ pago ] } }), "a move changes no field"
  end

  test "refuses a computed value that is no formula of its type, naming the place, or named like something else" do
    one = ->(name, spec) { write_records(records: records_with(computed: { name => spec })) }
    [ [ nil, "1" ], [ "integer", "1" ], [ "money", "cliente" ], [ "text", "paes" ], [ "date", "'2026-12-30'" ], [ "boolean", "IF(pago, 1, 0)" ] ].each { |type, formula| assert_part "pedido.computed.conta.type", one.("conta", { "type" => type, "formula" => formula }), "#{type}: #{formula}" }
    [ nil, 5, "", "paes.to_s", "Kernel", "conta", "sumido", "1 +", "'x”y'", "'a\u2028b'" ].each { |formula| assert_includes assert_refused(:package_formula, one.("conta", { "type" => "number", "formula" => formula }), formula.inspect).message, "“pedido.computed.conta”" }
    [ "paes", "state", "code", "document", "reason", "password", "corpo_html", "Conta" ].each { |name| assert_part "pedido.computed.#{name}", one.(name, { "type" => "number", "formula" => "1" }), name }

    assert_refused(:package_part_key, one.("conta", { "type" => "number", "formula" => "1", "input" => true }))
    assert_part "pedido.computed", write_records(records: records_with(computed: (1..21).to_h { [ "conta#{it}", { "type" => "number", "formula" => "1" } ] })), "too many"
    assert_refused(:package_formula, write_records(records: records_with(states: nil, moves: nil)), "no state to name")
    other = { "a" => { "type" => "number", "formula" => "1" }, "b" => { "type" => "number", "formula" => "a" } }
    assert_refused(:package_formula, write_records(records: records_with(computed: other)), "a formula names no other")
  end

  test "writes what it works out in one way, and says why there is no answer" do
    read(write_records(records: records_with(computed: {
      "media" => { "type" => "number", "formula" => "total / paes" }, "sinal" => { "type" => "money", "formula" => "total / 3" }, "grande" => { "type" => "money", "formula" => "999999999999 * paes" },
      "prazo" => { "type" => "date", "formula" => "entrega" }, "onde" => { "type" => "text", "formula" => "state" }, "hoje" => { "type" => "date", "formula" => "TODAY()" } }))).then do |package|
      type = package.types.sole
      sound = { "total" => "10.00", "paes" => 3, "entrega" => "2026-12-30" }

      answers, failed = travel_to(Time.utc(2026, 12, 26, 12)) { type.compute(sound, "pronto") }
      assert_equal [ { "media" => "3.333333", "sinal" => "3.33", "grande" => nil, "prazo" => "2026-12-30", "onde" => "pronto", "hoje" => "2026-12-26" }, { "grande" => "too_large" } ], [ answers, failed ]
      assert_equal [ "5", {} ], type.compute({ "total" => "10.00", "paes" => 2 }, nil).then { |values, why| [ values["media"], why.except("grande") ] }
      assert_equal [ { "media" => nil, "sinal" => nil, "grande" => nil, "prazo" => nil, "onde" => nil }, {} ], type.compute({}, nil).then { |values, why| [ values.except("hoje"), why ] }

      # What an older version of the package wrote, and today's field does not take.
      odd = { "total" => "10", "paes" => "3", "entrega" => "30/12/2026" }
      assert_equal %w[ grande media prazo sinal ].index_with("unfit"), type.compute(odd, "x").last.sort.to_h
      assert_equal "unfit", type.compute({ "entrega" => "2026-02-30" }, "x").last["prazo"]
    end
  end

  # A record keeps what a package said of the field before, or what no command would write today.
  HOSTILE = {
    "recado" => [ 1, 1.5, true, [], {}, [ "x" ], "a" * 501, "\xED\xA0\x80" ], "canal" => [ 1, [], {}, "fax", "balcao\n", "" ], "tarefa" => [ 1, {}, "DEC-0901", "forno", "TASK-", "TASK-0901\nx", "T" * 9_000 ],
    "paes" => [ "3", "3 dúzias", 1.5, 0, 501, -(10**400), 10**400, 1e300, true, [], {} ], "pago" => [ 0, 1, "true", "false", "sim", [], {} ],
    "total" => [ 42, 42.5, "42", "42.5", "42,50", "42.50 ou 50.00", "42.50\n", "1/0", "1e9", "NaN", "9" * 9_000 + ".00", true, [], {} ],
    "entrega" => [ "2026-12-01 ou 2027-01-20, a confirmar", "2026-12-01\n", " 2026-12-01", "\n2026-12-01", "#{"9" * 9_000}-12-01", "-2026-12-01", "26-12-01", "2026-12-1", "2026-02-30", "2026-13-01", "２０２６-12-01", "2026-12-01T10:00", "", 20261201, true, [], {} ]
  }.freeze

  test "has no value for what today's field would refuse, whatever a record kept, and never stops" do
    type = read(write_records(records: records_with(computed: HOSTILE.keys.to_h { |name| [ "le_#{name}", { "type" => "boolean", "formula" => "#{name} = #{name}" } ] }))).types.sole
    sound = { "recado" => "a" * 500, "canal" => "balcao", "tarefa" => "TASK-0901", "paes" => 500, "pago" => false, "total" => "-0.50", "entrega" => "2024-02-29" }
    assert_equal [ [ true ], {} ], type.compute(sound, "x").then { |values, why| [ values.values.uniq, why ] }

    assert_equal type.fields.values.map(&:type).uniq.sort, HOSTILE.keys.map { type.fields[it].type }.sort, "every kind of field"
    HOSTILE.each do |name, values|
      values.each { |value| assert_equal({ "le_#{name}" => "unfit" }, type.compute(sound.merge(name => value), "x").last, "#{name}: #{value.inspect.first(60)}") }
    end
  end

  test "reads a whole number as one, however JSON wrote it" do
    type = read(write_records(records: records_with(computed: { "dobro" => { "type" => "number", "formula" => "paes * 2" } }))).types.sole
    assert_equal [ { "dobro" => "6" }, {} ], type.compute({ "paes" => 3.0 }, nil)
    assert_equal [ Integer, Float ], [ 3.0, 3.5 ].map { type.tidy("paes" => it)["paes"].class }
  end

  test "counts the day where the machine is" do
    type = read(write_records(records: records_with(computed: { "hoje" => { "type" => "date", "formula" => "TODAY()" } }))).types.sole

    travel_to Time.utc(2026, 12, 26, 11) do
      { "UTC" => "2026-12-26", "America/Sao_Paulo" => "2026-12-26", "Pacific/Kiritimati" => "2026-12-27" }.each { |zone, day| assert_equal day, Current.set(zone: ActiveSupport::TimeZone[zone]) { type.compute({}, nil).first["hoje"] }, zone }
    end
  end

  # A field is a param of a command, an option of the CLI and a name in a form: none takes one of theirs.
  test "refuses a field named like what Brain, a form or the command line keeps for itself" do
    kept = [ *%w[ token key secret password access_token api_key passphrase credentials ], *Commandable::RESERVED, *Commandable::FORM_KEYS, *Brain::Cli::Arguments::OWN, *Brain::Commands::Declaration::PROVENANCE.keys.map(&:to_s), *ExtensionRecord.column_names,
      "clear", "limit", "after", "controller", "action", "format", "path", "reason" ]

    [ *kept.uniq, "corpo_html", "Nome", "nome-dele", "9nome" ].each { |name| assert_refused(:package_part, write_records(records: records_with(fields: { name => { "type" => "text" } })), name) }
  end

  test "refuses a field named after what a form is read by, in words, and names the field" do
    %w[ elements attributes id children closest matches submit reset method ].each do |name|
      records = records_with(fields: { name => { "type" => "text" } })
      reason = name == "id" ? :package_part : :package_field_of_form
      assert_refused(reason, write_records(records:), name)
    end
    # What a form has and nobody reads of it is a word like another.
    assert write_records(records: records_with(fields: %w[ title name length style ].index_with { { "type" => "text" } }))
  end

  # No list to remember: a column the table gets later is kept from that day.
  test "keeps the name of every column of the records' table, one that comes later included" do
    write_records(records: records_with(fields: { "peso" => { "type" => "text" } }))
    assert_equal "peso", read(@packages.join("pedidos_demo")).types.sole.fields["peso"].name

    connection = ExtensionRecord.connection
    ExtensionRecord.transaction(requires_new: true) do
      connection.add_column :extension_records, :peso, :string
      assert_part "pedido.fields.peso", @packages.join("pedidos_demo"), "peso"
      raise ActiveRecord::Rollback
    end
    assert_not_includes connection.columns("extension_records").map(&:name), "peso"
  end

  test "refuses a code prefix or a type that is the Core's, another extension's, or twice in the package" do
    %w[ TASK MSG GOAL PROC OPP ].each { |prefix| assert_refused(:package_prefix_taken, write_records(records: records_with(prefix:)), prefix) }
    assert_refused(:package_record_taken, write_records(records: { "process" => RECORDS["pedido"] }))
    assert_refused(:package_prefix_taken, write_records(records: { "pedido" => RECORDS["pedido"], "outro" => RECORDS["pedido"] }))
  end

  test "refuses words that are missing, extra, too long, that hide something, or that are no line" do
    label = ->(value) { labels_of("pedidos_demo", RECORDS).tap { it["pedidos_demo"]["records"]["pedido"]["name"] = value } }
    [ nil, "", "  ", 3, "a" * 61, "Pedido\nnovo", "Ped\u202Eido", "Ped\u200Bido", "Um\u2028dois", "\e[2JPedido", "Pedido %{code}", "%<x>s", [ "Pedido" ] ]
      .each { |value| assert_part "pedidos_demo.records.pedido.name", write_records(labels: label.(value)), value.inspect }

    missing = labels_of("pedidos_demo", RECORDS).tap { it["pedidos_demo"]["records"]["pedido"]["options"]["canal"].delete("balcao") }
    assert_part "pedidos_demo.records.pedido.options.canal.balcao", write_records(labels: missing), "a missing option"
    # A key ending in `html` would print unescaped (R10): no key is the package's to choose.
    %w[ title_html corpo.html html ajuda ].each do |key|
      extra = labels_of("pedidos_demo", RECORDS).tap { it["pedidos_demo"]["records"]["pedido"]["fields"][key] = "<b>oi</b>" }
      assert_refused(:package_part_key, write_records(labels: extra), key)
    end
    assert_refused(:package_part_key, write_records(labels: { "tasks" => { "title" => "Outra coisa" } }), "a family of the Core's texts")
  end

  test "refuses a command that does what Brain does not have, or on what is not there" do
    { "act" => [ nil, "delete", "Create", "sql", [ "create" ] ], "record" => [ nil, "outro", "process" ], "fields" => [ "cliente", [], [ "sumido" ], %w[ cliente cliente ], [ "paes" ] ] }.each do |key, values|
      values.each { |value| assert_part "create.#{key}", write_records(commands: { "create" => { "act" => "create", "record" => "pedido", key => value } }), "#{key}: #{value.inspect}" }
    end

    %w[ kind gate with path summary irreversible ].each { |key| assert_refused(:package_part_key, write_records(commands: { "create" => { "act" => "create", "record" => "pedido", key => "x" } }), key) }
    [ "describe", "Create", "a.b", "../x" ].each { |name| assert_refused(:package_part, write_records(commands: { name => { "act" => "list", "record" => "pedido" } }), name) }
    assert_part "list.fields", write_records(commands: { "list" => { "act" => "list", "record" => "pedido", "fields" => [ "cliente" ] } }), "a read takes no fields"
    assert_part "revise.record", write_package("sem_demo", manifest: { "declarative" => { "commands" => [ "revise" ] } }, skill: nil, files: { "commands.yml" => { "revise" => { "act" => "revise", "record" => "pedido" } }.to_yaml }), "no records"
  end

  # What a revise does not take it cannot fill, and an older record has to fit the whole of today's fields to be written.
  test "refuses a type whose commands could never fill a field that comes to be required" do
    pay = { "act" => "revise", "record" => "pedido", "fields" => %w[ pago ] }
    whole = { "act" => "revise", "record" => "pedido", "fields" => %w[ cliente pago ] }

    assert_refused(:package_revise_short, write_records(commands: { "pagar" => pay }))
    assert_includes assert_refused(:package_revise_short, write_records(commands: COMMANDS.slice("create", "show").merge("pagar" => pay))).message, "“pedido”"
    [ { "pagar" => pay, "mudar" => whole }, { "pagar" => pay, **COMMANDS }, COMMANDS.slice("create") ].each { |commands| assert_equal commands.keys, read(write_records(commands:)).commands.map(&:name) }
  end

  test "takes each kind of field, and refuses in a document what does not fit it" do
    type = read(write_records).types.sole
    sound = { "cliente" => "Heitor", "recado" => "a" * 500, "paes" => 500, "total" => "-0.50", "pago" => false, "entrega" => "2026-12-24", "canal" => "balcao", "tarefa" => "TASK-0901" }
    assert_nil type.problem_in(sound)

    { "cliente" => [ [ 1, :field_text ], [ "a" * 81, :field_long ], [ nil, :field_text ] ], "paes" => [ [ 0, :field_integer ], [ 501, :field_integer ], [ "3", :field_integer ], [ 1.5, :field_integer ] ],
      "total" => [ "42", "42.5", "42,50", "042.50", "1e3", "NaN", "42.50\n", "\n42.50", 42.5, "9" * 13 + ".00" ].map { [ it, :field_money ] }, "pago" => [ [ "true", :field_boolean ], [ 1, :field_boolean ] ],
      "entrega" => [ [ "24/12/2026", :field_date ], [ " 2026-12-24", :field_date ], [ "\n2026-12-24", :field_date ], [ "2026-02-30", :field_date ] ], "canal" => [ [ "Balcao", :field_choice ] ], "tarefa" => [ [ [ "TASK-0901" ], :field_link ] ], "sumido" => [ [ "x", :field_unknown ] ] }
      .each { |name, wrong| wrong.each { |value, reason| assert_equal [ reason, name ], type.problem_in(sound.merge(name => value))&.first(2), "#{name}: #{value.inspect}" } }
    assert_equal [ :field_missing, "cliente" ], type.problem_in(sound.except("cliente")).first(2)
  end

  test "takes a records file longer than the other files may be, up to its own cap" do
    assert_equal "pedido", read(write_records(files: { "records.yml" => "#{"# nota\n" * 12_000}#{RECORDS.deep_dup.to_yaml}" })).types.sole.name
    assert_refused(:package_file_too_big, write_records(files: { "records.yml" => "#" * 262_145 }))
    assert_refused(:package_file_too_big, write_records(files: { "commands.yml" => "#" * 65_537 }))
  end

  private
    def read(dir)
      Brain::Extensions::Declarative::Package.read(dir, reserved: Brain::Extensions::Declarative::Reserved.new(Brain::Extensions.registry))
    end

    def assert_refused(reason, dir, message = nil)
      error = assert_raises(Brain::Extensions::Refused, *message) { read(dir) }
      assert_equal reason, error.reason, [ message, error.message ].compact.join(": ")
      assert_no_match(/translation missing/i, error.message)
      error
    end

    # Refused, and by the place in the file.
    def assert_part(place, dir, message)
      assert_includes assert_refused(:package_part, dir, message).message, "“#{place}", message
    end

    def assert_refused_field(field, message)
      assert_part "pedido.fields.novo", write_records(records: records_with(fields: { "novo" => field }), labels: labels_of("pedidos_demo", RECORDS)), message
    end
end
