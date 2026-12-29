require "test_helper"
require "support/reading_package"

# The type of record that is a reading of Brain's, and what else P7-02 gave the format (ADR-0030 items 36 to 40): judged as the package loads,
# with the place of what is wrong, for any package and not for the one that ships.
class Brain::Extensions::Declarative::SnapshotTest < ActiveSupport::TestCase
  include ReadingPackage

  test "reads which reading each option is, and takes nothing of Brain's in a command" do
    package = read(write)
    gerar, anotar = package.commands

    assert_equal %w[ de dia obra quem ], gerar.fields
    assert_equal %w[ nota ], anotar.fields, "a revise reaches what no reading is made of"
    assert_equal({ "de" => "semana", "dia" => "2026-12-01" }, package.types.sole.snapshot.example(package.types.sole.fields))
    assert_same gerar, read(write(screens: SCREENS)).screens.then { package.commands.first }
  end

  test "refuses a reading it does not know, or asked with a field that does not say of what" do
    { "by" => [ nil, "nome", "sumido", 3 ], "day" => [ nil, "nome", "de", "sumido" ], "of" => [ nil, {}, [], { "semana" => { "read" => "week", "from" => "dia" } } ] }.each do |key, values|
      values.each { |value| assert_place "ficha.snapshot.#{key}", snapshot(key => value), "#{key}: #{value.inspect}" }
    end
    { "read" => [ nil, "tasks", "Week", "week\n", 1 ], "from" => [ nil, "nome", "obra", "feito_em", "sumido" ] }.each do |key, values|
      values.each { |value| assert_place "ficha.snapshot.of.semana.#{key}", option("semana", key => value), "#{key}: #{value.inspect}" }
    end
    assert_place "ficha.snapshot.of.tudo.from", option("tudo", "from" => "dia")
    assert_place "ficha.snapshot.of.gente.from", option("gente", "from" => "nome")
    assert_place "ficha.snapshot.of.obra.from", { "ficha" => RECORDS["ficha"].deep_merge("fields" => { "obra" => { "to" => "GOAL" } }) }
    assert_place "ficha.snapshot.of.semana.from", { "ficha" => RECORDS["ficha"].deep_merge("fields" => { "dia" => { "required" => true } }) }
    assert_place "ficha.snapshot.by", { "ficha" => RECORDS["ficha"].deep_merge("fields" => { "de" => { "required" => false } }) }
    assert_reason :package_part_key, snapshot("formula" => "1")
    assert_reason :package_part_key, option("semana", "count" => "wins")
  end

  test "asks a period with its two ends, which are two dates of its own" do
    snapshot = read(write(records: PERIOD, reads: [ *READS, "narratives.read" ])).types.sole.snapshot
    assert_equal %w[ de dia obra quem inicio fim ], snapshot.asked
    assert_equal [ %w[ tempo ], %w[ tempo ] ], [ snapshot.options_of("inicio"), snapshot.options_of("fim") ]
    assert_equal [ true, false, false ], [ snapshot.asks?("fim", "tempo"), snapshot.asks?("fim", nil), snapshot.asks?("dia", "tempo") ]
    assert_equal %w[ week ], snapshot.texts

    [ nil, "inicio", "nome", "feito_em", "sumido" ].each { |to| assert_place "ficha.snapshot.of.tempo.to", period("to" => to), to.inspect }
    assert_place "ficha.snapshot.of.tempo.from", period("from" => nil)
    assert_place "ficha.snapshot.of.tempo", period("from" => "dia"), "the week's day is chosen, and a period's typed"
    assert_place "ficha.snapshot.of.semana.to", option("semana", "to" => "dia")
  end

  test "takes an agent's text only where there is one, and only for a manifest that says it reads it" do
    [ "sim", "week", 1 ].each { |text| assert_place "ficha.snapshot.of.semana.text", option("semana", "text" => text), text.inspect }
    %w[ obra gente tudo ].each { |name| assert_place "ficha.snapshot.of.#{name}.text", option(name, "text" => true), name }
    assert_place "ficha.snapshot.of.tempo.text", period("text" => true)

    assert_includes assert_reason(:package_snapshot_reads, option("semana", "text" => true)).message, "narratives"
    assert_empty read(write(records: option("semana", "text" => false))).types.sole.snapshot.texts
  end

  test "refuses a reading its manifest does not say, a command that would write one, and one that would make another type" do
    READS.each { |scope| assert_includes assert_reason(:package_snapshot_reads, RECORDS, reads: READS - [ scope ]).message, scope.split(".").first }

    { "a create" => { "act" => "create" }, "Brain's day" => { "act" => "revise", "fields" => %w[ feito_em ] }, "Brain's title" => { "act" => "revise", "fields" => %w[ nome nota ] },
      "what it is of" => { "act" => "revise", "fields" => %w[ dia ] }, "a field it does not ask" => { "act" => "generate", "fields" => %w[ de nota ] } }.each do |why, command|
      assert_reason(:package_part, RECORDS, why, commands: { "gerar" => { "record" => "ficha", **command } })
    end
    plain = { "ficha" => RECORDS["ficha"].except("snapshot") }
    assert_reason(:package_part, plain, "no reading", commands: { "gerar" => { "act" => "generate", "record" => "ficha" } })
  end

  test "says that a project's reading names who does each task, so its manifest says people" do
    ficha = RECORDS["ficha"]
    records = { "ficha" => ficha.merge("fields" => ficha["fields"].merge("de" => { "type" => "choice", "required" => true, "options" => %w[ obra ] }), "snapshot" => ficha["snapshot"].merge("of" => ficha["snapshot"]["of"].slice("obra"))) }

    assert_includes assert_reason(:package_snapshot_reads, records, reads: READS - %w[ people.read ]).message, "people"
    assert read(write(records:))
  end

  test "offers its reading on the Core's pages of a person and of a project, by the first option that is one" do
    pages = { "person" => "gerar", "project" => "gerar" }
    package = read(write(screens: { **SCREENS, "pages" => pages }))
    assert_equal package.commands.first(1), package.screens.pages.values.uniq

    two = RECORDS["ficha"].deep_merge("fields" => { "de" => { "options" => %w[ semana obra gente tudo outro ] }, "par" => { "type" => "person" } }, "snapshot" => { "of" => { "outro" => { "read" => "person", "from" => "par" } } })
    assert_equal({ "de" => "gente", "quem" => "caio-demo" }, read(write(records: { "ficha" => two })).types.sole.snapshot.asking("person", "caio-demo"))
    assert_empty read(write(screens: SCREENS)).screens.pages

    alone = read(write(screens: { **SCREENS.except("form"), "pages" => pages.slice("person") }))
    assert_includes alone.screens.commands, alone.commands.first, "a button there is a control of the command's"
  end

  test "refuses a page of the Core's it does not know, and a command that makes no reading of what the page is of" do
    assert_pages :package_part_key, "pages.task", { "task" => "gerar" }
    [ nil, [], {}, "person" ].each { assert_pages :package_part, "pages", it }
    [ nil, "anotar", "sumido", [ "gerar" ], { "act" => "generate" } ].each { assert_pages :package_part, "pages.person", { "person" => it } }

    no_person = { "ficha" => RECORDS["ficha"].deep_merge("fields" => { "de" => { "options" => %w[ semana obra tudo ] } }).merge("snapshot" => RECORDS["ficha"]["snapshot"].merge("of" => RECORDS["ficha"]["snapshot"]["of"].except("gente"))) }
    assert_pages :package_part, "pages.person", { "person" => "gerar" }, records: no_person
    another = { **RECORDS, "outra" => RECORDS["ficha"].merge("prefix" => "OUT") }
    assert_pages :package_part, "pages.person", { "person" => "gerar_outra" }, records: another, commands: { **COMMANDS, "gerar_outra" => { "act" => "generate", "record" => "outra" } }
    assert read(write(records: no_person, screens: { **SCREENS, "pages" => { "project" => "gerar" } })).screens.pages.key?("project")
  end

  test "keeps the page at the address the package gives it, and refuses one that is taken or is none" do
    assert_equal "minhas-fichas", read(write(screens: SCREENS, declarative: { "address" => "minhas-fichas" })).address
    assert_equal "fichas_demo", read(write(screens: SCREENS)).address

    [ nil, "", "Fichas", "minhas/fichas", "../tarefas", "fichas\n", "-a", "a" * 41, 3 ].each { |address| assert_equal :package_address, reason(write(screens: SCREENS, declarative: { "address" => address })), address.inspect }
    assert_equal :package_address, reason(write(declarative: { "address" => "minhas-fichas" })), "a package with no page"
    %w[ tarefas conquistas relatorios reports processes portfolio ].each { |address| assert_equal :package_address_taken, reason(write(screens: SCREENS, declarative: { "address" => address })), address }
    assert_equal :package_name_taken, reason(write("relatorios", screens: SCREENS)), "a name that is another one's address"
  end

  test "keeps the first of two packages at one address" do
    write(screens: SCREENS, declarative: { "address" => "minhas-fichas" })
    write("outras_demo", records: { "outra" => RECORDS["ficha"].merge("prefix" => "OUT") }, commands: { "gerar" => { "act" => "generate", "record" => "outra" } }, screens: { **SCREENS, "list" => { "record" => "outra" } }, declarative: { "address" => "minhas-fichas" })
    with_packages do |registry|
      assert_equal [ %w[ fichas_demo ], %w[ outras_demo ] ], [ registry.packages.keys, registry.broken.keys ]
      assert_includes registry.broken.values.sole.message, "“minhas-fichas” já é"
      assert_equal "/minhas-fichas", registry.entries(:nav_item).find { it.extension == "fichas_demo" }.attributes[:path]
      assert_equal "/fichas_demo/gerar", registry.command("fichas_demo.gerar").attributes[:path]
    end
  end

  test "takes a template of the one record, and refuses one of both, and a person's slug in a text" do
    one = "{{ record.nome }} em {{ record.feito_em }}"
    assert read(write(screens: SCREENS, templates: { "ficha" => one })).templates.sole.one?
    listed = "{% for record in records.ficha %}{{ record.nome }}{% endfor %}"
    assert_not read(write(screens: SCREENS, templates: { "ficha" => listed })).templates.sole.one?, "a loop's record is the loop's"

    assert_equal :package_template, reason(write(templates: { "ficha" => one })), "with no page there is none open"
    assert_equal :package_templates_mixed, reason(write(screens: SCREENS, templates: { "ficha" => one, "lista" => listed }))
    [ "{{ record }}", "{{ record.quem }}", "{{ record.sumido }}", "{{ record._snapshot }}", "{% for a in record %}{% endfor %}" ].each { |source| assert_equal :package_template, reason(write(screens: SCREENS, templates: { "ficha" => source })), source }
  end

  test "reads a package of the release from a checkout others may write to, as CI's is, and no other from one" do
    dir = write
    FileUtils.chmod_R("a+w", dir)

    assert_equal :package_foreign, reason(dir)
    reserved = Brain::Extensions::Declarative::Reserved.new(Brain::Extensions.registry)
    assert_predicate Brain::Extensions::Declarative::Package.read(dir, reserved:, official: true), :official?
  end

  test "stops the start on a package of the release that breaks a rule, and leaves it out when an extension of his own machine may be why" do
    declarative, natives, registry = Brain::Extensions::Declarative, Brain::NativeExtensions.loaded, Brain::Extensions::Registry.new
    official, broken = declarative.method(:official), write(records: RECORDS.merge("ficha" => RECORDS["ficha"].merge("prefix" => "TASK")))
    declarative.define_singleton_method(:official) { [ broken ] }

    assert_raises(Brain::Extensions::Refused) { declarative.register_official(registry) }
    natives << :his
    declarative.register_official(registry)
    assert_nil registry.package("fichas_demo")
    assert_match "TASK", registry.broken.fetch("fichas_demo").message
  ensure
    natives.delete(:his)
    declarative.define_singleton_method(:official, official)
  end

  test "holds a package of the release to every guess of the lint, which nobody has to accept first" do
    dir = write
    dir.join("extension.yml").then { it.write(YAML.safe_load(it.read).merge("title" => "Fichas do Brain").to_yaml) }

    refused = assert_raises(Brain::Extensions::Refused) do
      Brain::Extensions::Declarative::Package.read(dir, reserved: Brain::Extensions::Declarative::Reserved.new(Brain::Extensions.registry), official: true)
    end
    assert_equal :package_posing, refused.reason
  end

  private
    def write(...) = write_reading(...)
    def snapshot(changes) = { "ficha" => RECORDS["ficha"].merge("snapshot" => RECORDS["ficha"]["snapshot"].merge(changes)) }
    def option(name, changes) = snapshot("of" => RECORDS["ficha"]["snapshot"]["of"].then { it.merge(name => it[name].merge(changes)) })

    def period(changes) = PERIOD.deep_merge("ficha" => { "snapshot" => { "of" => { "tempo" => changes } } })

    def read(dir) = Brain::Extensions::Declarative::Package.read(dir, reserved: Brain::Extensions::Declarative::Reserved.new(Brain::Extensions.registry))
    def refused(dir, why = nil) = assert_raises(Brain::Extensions::Refused, *why) { read(dir) }.tap { assert_no_match(/translation missing/i, it.message) }
    def reason(dir) = refused(dir).reason

    def assert_reason(reason, records, why = nil, **) = refused(write(records:, **), why).tap { assert_equal reason, it.reason, why }
    def assert_pages(reason, place, pages, **)
      refusal = refused(write(screens: { **SCREENS, "pages" => pages }, **), pages.inspect)
      assert_equal reason, refusal.reason, pages.inspect
      assert_includes refusal.message, "“#{place}”", pages.inspect
    end

    def assert_place(place, records, why = nil) = assert_includes(assert_reason(:package_part, records, why).message, "“#{place}”", why)
end
