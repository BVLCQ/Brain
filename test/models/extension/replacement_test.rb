require "test_helper"
require "support/store_fixtures"

# Another version of one he has, from the catalog, a folder or a Git address (P7-06c, ADR-0030 items 60 to 62).
class Extension::ReplacementTest < ActiveSupport::TestCase
  include StoreFixtures, DiskFixtures

  test "updates one of the catalog to the version it has now, on as it was, by the pin he was shown" do
    first = admit
    in_store do
      install(first)
      turn_on_package
      order = acting_as(:owner) { add_order }
      second = admit { write_records(manifest: { "version" => "1.1.0" }) }
      assert_equal "1.1.0", acting_as(:owner) { Extension::Catalog.read_now && mine.newer_listed }
      assert_equal first["digest"], mine.content_digest, "reading the catalog updates nothing"

      offer = newer
      assert_equal [ second["sha"], second["digest"], "1.1.0", true ], [ offer.commit, offer.facts["digest"], offer.facts["version"], offer.update? ]
      assert_equal first["digest"], mine.content_digest, "nor does the dialog"
      assert_not offer.difference.asks_more?

      press(offer)
      assert_equal [ "catalog", "1.1.0", second["sha"], second["digest"], true ], mine.then { [ it.source, it.version, it.pinned_commit, it.content_digest, it.enabled ] }
      event = mine.events.order(:id).last
      assert_equal [ "extension_updated", "owner", { "extension" => "pedidos_demo", "version" => "1.1.0", "commit" => second["sha"], "digest" => second["digest"], "from_version" => "1.0.0", "from_commit" => first["sha"],
        "from_digest" => first["digest"], "reads" => [], "skills" => nil, "from" => "catalog" } ], [ event.action, event.presence, event.particulars ]
      assert_equal [ second["digest"] ] * 2, [ Extension::Shelf.digest_of("pedidos_demo"), registry.packages["pedidos_demo"].digest ]
      assert_empty kept.children, "the version before was Brain's own copy"
      assert_equal "Heitor", order.reload.reading["fields"]["cliente"]
      acting_as(:owner) { assert_equal "PED-0002", add_order.code }
      assert_equal "1.1.0", read_packages.packages["pedidos_demo"].manifest.version, "a start reads the new one"
      assert_nil mine.newer_listed
      assert_raises(Event::Undoable::Refused) { acting_as(:owner) { event.undo } }
    end
  end

  test "is his in person: no agent, with his words or not, no run and no schedule reads the place or updates one" do
    first = admit
    in_store do
      install(first)
      admit { write_records(manifest: { "version" => "1.1.0" }) }
      offer = newer
      %i[ agent relay unattended system ].each do |who|
        assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { Extension::Offer.newer("pedidos_demo") } }
        assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { offer.installation(shown: offer.shown).call } }
        assert_raises(Brain::Error::ForbiddenPresence, Brain::Error::GateRequired, who.to_s) { acting_as(who) { mine.update_to(registry.packages["pedidos_demo"], commit: nil, place: Extension::Installable::CATALOG, prov: "declarado", source: "conversa") { } } } if %i[ agent unattended ].include?(who)
      end
      assert_equal first["digest"], mine.content_digest
    end
  end

  test "updates nothing of the catalog's that is not newer, was removed, moved since the dialog, or is not the files it admitted" do
    first = admit(version: "1.0.0")
    in_store do
      install(first)
      assert_equal :offer_same, refused { newer }.reason
      admit(version: "0.9.0") { write_records(manifest: { "version" => "0.9.0" }) }
      assert_equal :offer_older, refused { newer }.reason
      second = admit { write_records(manifest: { "version" => "1.1.0" }) }
      catalog_answers entries: [ second.merge("digest" => "sha256:#{"d" * 64}") ]
      assert_equal :install_digest, refused { newer }.reason
      catalog_answers entries: [ second.merge("asks" => second["asks"].merge("reads" => %w[ people ])) ]
      assert_equal :install_differs, refused { newer }.reason
      catalog_answers

      offer = newer
      catalog_answers entries: [ second.merge("sha" => "b" * 40) ]
      assert_equal :install_moved, refused { press(offer) }.reason
      catalog_answers removed: { "pedidos_demo" => "mandava os pedidos para outro lugar" }
      assert_equal :install_removed, refused { press(offer) }.reason
      assert_equal :install_removed, refused { newer }.reason
      catalog_answers
      acting_as(:owner) { Extension::Catalog.read_now }
      stub_request(:get, LIST).to_timeout
      assert_equal :install_unread, refused { press(offer) }.reason
      assert_equal first["digest"], mine.content_digest
    end
  end

  test "updates one of a folder from the folder as it is now, and one of a repository from the commit it is at now" do
    folder = his { write_records }
    HostNames.leads["git.forno-demo.com"] = HostNames::PUBLIC
    url = "https://git.forno-demo.com/heitor-demo/outra"
    commit_package(away { write_package("outra_demo") }, repo: url)
    serve(url)
    in_store do
      press(take(folder))
      press(take(url))
      assert_equal %i[ offer_same offer_same ], %w[ pedidos_demo outra_demo ].map { |name| refused { newer(name) }.reason }

      his { write_records(manifest: { "version" => "2.0.0" }) }
      sha = commit_package(away { write_package("outra_demo", manifest: { "version" => "1.0.0", "summary" => "Outra." }) }, repo: url)
      assert newer("outra_demo").not_newer?
      press(newer("pedidos_demo"))
      press(newer("outra_demo"))
      assert_equal [ [ "folder", "2.0.0", nil ], [ "git", "1.0.0", sha ] ], %w[ pedidos_demo outra_demo ].map { Extension.find_by!(name: it).then { |one| [ one.source, one.version, one.pinned_commit ] } }
      assert_equal folder.to_s, mine.place["path"]

      his { write_records(manifest: { "version" => "3.0.0" }) }
      assert take(folder).update?, "the address he writes again is the same place"
      folder.join("extension.yml").write(folder.join("extension.yml").read.sub("pedidos_demo", "terceira_demo"))
      assert_equal :offer_other, refused { newer("pedidos_demo") }.reason
    end
  end

  test "never takes the place of one from anywhere else, nor of one he put in the packages' folder himself" do
    folder = his { write_records(manifest: { "version" => "2.0.0" }) }
    entry = admit
    in_store do
      install(entry)
      assert_equal :install_already, refused { take(folder) }.reason
      Extension.find_by!(name: "pedidos_demo").update_columns(source: "local", content_digest: nil, pinned_commit: nil)
      assert_equal %i[ install_already offer_no_place ], [ refused { take(folder) }, refused { newer } ].map(&:reason)
      assert_equal :offer_no_place, refused { newer("nenhuma_demo") }.reason
    end
  end

  test "his press is refused when what it was made from changed: the version he has, its switch, or how many records it touches" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      turn_on_package
      acting_as(:owner) { add_order }
      his { write_records(records: records_with(fields: { "recado" => nil }), screens: {}, manifest: { "version" => "2.0.0" }, commands: COMMANDS) }
      offer = newer
      shown = offer.shown
      changes = [ -> { acting_as(:owner) { add_order } }, -> { acting_as(:owner) { mine.turn_off } }, -> { mine.update_columns(content_digest: "sha256:#{"e" * 64}") } ]
      changes.each do |change|
        ActiveRecord::Base.transaction do
          change.call
          assert_equal :offer_moved, refused { in_person { Extension::Offer.find(offer.token).installation(shown:).call } }.reason
          raise ActiveRecord::Rollback
        end
      end
      press(offer)
      assert_equal "2.0.0", mine.version
      assert_equal :install_already, refused { in_person { Extension::Offer.find(offer.token).installation(shown:).call } }.reason, "twice"
    end
  end

  test "offers his records for export when the new version hides something written in them, and only then" do
    note = { "nota" => { "prefix" => "NTA", "schema_version" => 1, "title" => "texto", "fields" => { "texto" => { "type" => "text", "required" => true } } } }
    pages = { screens: SCREENS, commands: { **COMMANDS, **PAY } }
    changed = ->(**changes) { pages.merge(records: { **records_with(**changes), **note }) }
    detail = ->(*fields) { SCREENS.merge("detail" => { "fields" => fields }) }
    folder = his { write_records(**changed.()) }
    in_store do
      press(take(folder))
      turn_on_package
      acting_as(:owner) { 2.times { add_order({ "recado" => "sem sal, " * 27, "canal" => "balcao" }) } && add_order({ "pago" => false }) }
      stateless = { records: { "pedido" => RECORDS["pedido"].except("states", "moves").merge("computed" => RECORDS["pedido"]["computed"].except("atrasado")) }, screens: { "list" => { "record" => "pedido" }, "detail" => {} }, commands: COMMANDS.slice("create", "revise") }
      { "nothing of them" => [ changed.(), nil ],
        "a type with none of his goes" => [ pages.merge(records: records_with), [ "nota", 0 ] ],
        "a type goes" => [ { records: note, commands: {}, screens: {} }, [ "pedido", 3 ] ],
        "a field goes" => [ changed.(fields: { "recado" => nil }).merge(screens: detail.("canal", "pago").merge("board" => { "record" => "pedido" })), [ "pedido", 2 ] ],
        "a field is called something else" => [ changed.(fields: { "recado" => nil, "bilhete" => { "type" => "text" } }).merge(screens: detail.("canal", "pago", "bilhete").merge("board" => { "record" => "pedido" })), [ "pedido", 2 ] ],
        "a field he never filled goes" => [ changed.(fields: { "paes" => nil }).merge(screens: detail.("cliente", "recado", "total", "entrega", "canal", "tarefa", "pago")), [ "pedido", 0 ] ],
        "a field is of another kind" => [ changed.(fields: { "recado" => { "type" => "integer", "min" => 0, "max" => 9 } }), [ "pedido", 0 ] ],
        "a state goes" => [ changed.(states: %w[ recebido producao pronto ], moves: RECORDS["pedido"]["moves"].except("entregar"), computed: nil).merge(screens: { "board" => { "record" => "pedido" }, "detail" => {} }, commands: COMMANDS.except("entregar")), [ "pedido", 0 ] ],
        "it has no states any more" => [ stateless, [ "pedido", 3 ] ],
        "its page shows a field no more" => [ changed.().merge(screens: detail.("cliente", "paes", "total", "pago", "entrega", "canal", "tarefa").merge("board" => { "record" => "pedido" })), [ "pedido", 2 ] ],
        "a long text is on the board's card alone, which cuts it" => [ changed.().merge(screens: detail.("cliente", "paes", "total", "pago", "entrega", "canal", "tarefa")), [ "pedido", 2 ] ],
        "a no is among the chips alone, which say only a yes" => [ changed.().merge(screens: detail.("cliente", "recado", "paes", "total", "entrega", "canal", "tarefa")), [ "pedido", 1 ] ],
        "a text came to be the day of the timeline, which draws only a day" => [ changed.(fields: { "recado" => { "type" => "date" } }).merge(screens: detail.("cliente", "paes", "total", "pago", "entrega", "canal", "tarefa").except("board").merge("timeline" => { "record" => "pedido", "date" => "recado" })), [ "pedido", 2 ] ],
        "its page is of another type" => [ changed.().merge(screens: { "list" => { "record" => "nota" }, "detail" => {} }), [ "pedido", 3 ] ],
        "it has no page any more" => [ changed.().merge(screens: {}), [ "pedido", 3 ] ] }.each do |what, (package, hidden)|
        his { write_records(**package, manifest: { "version" => "2.0.0" }) }
        difference = newer.difference
        assert_equal hidden&.last.to_i.positive?, difference.hides?, what
        assert_equal [ hidden ].compact, difference.types.map { [ it.name, it.hidden ] }.select { hidden&.first == it.first }, what
        assert_empty difference.types, what if hidden.nil?
      end

      his { write_records(**changed.().merge(screens: detail.("cliente")), manifest: { "version" => "2.0.0" }) }
      assert_equal [ %w[ Paes Total Tarefa ], %w[ Recado Pago Entrega Canal ], false ], newer.difference.types.sole.then { [ it.gone, it.cut, it.pageless ] }, "on no screen, and on one that may draw part of it"
      press(newer)
      { "a card goes on cutting what it cut" => [ changed.().merge(screens: detail.("cliente")), nil ],
        "the record's page has it whole again" => [ pages.merge(changed.()), nil ],
        "a text of the card came to be the day of the timeline" => [ changed.(fields: { "recado" => { "type" => "date" } }).merge(screens: detail.("cliente").except("board").merge("timeline" => { "record" => "pedido", "date" => "recado" })), [ %w[ Recado ], true ] ] }.each do |what, (package, hidden)|
        his { write_records(**package, manifest: { "version" => "2.5.0" }) }
        assert_equal hidden, newer.difference.types.sole.then { [ it.cut, it.hidden.positive? ] }, what if hidden
        assert_equal !hidden.nil?, newer.difference.hides?, what
      end

      acting_as(:owner) { mine.turn_off }
      his { write_records(records: note, commands: {}, screens: {}, manifest: { "version" => "2.0.0" }) }
      assert newer.difference.hides?, "off"
      press(newer)
      his { write_records(records: note, commands: {}, screens: {}, manifest: { "version" => "3.0.0" }) }
      assert_not newer.difference.hides?, "what went with the version before does not go again"
    end
  end

  test "his press is refused when he wrote, after he read the dialog, in a field that the new version hides" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      turn_on_package
      order = acting_as(:owner) { add_order }
      his { write_records(records: records_with(fields: { "recado" => nil }), manifest: { "version" => "2.0.0" }) }
      offer = newer
      shown = offer.shown
      assert_not offer.difference.hides?, "the dialog offered no export"

      acting_as(:owner) { Brain::Extensions.run("pedidos_demo.revise") { order.reload.revise({ "recado" => "sem sal" }) } }
      assert_equal :offer_moved, refused { in_person { offer.installation(shown:).call } }.reason
      assert_equal "1.0.0", mine.version
      assert offer.difference.hides?
    end
  end

  test "with nothing to compare with, says by his records what the new version does not have, and offers them for export" do
    folder = his { write_records(records: { **records_with(schema_version: 2), "nota" => { "prefix" => "NTA", "schema_version" => 1, "title" => "texto", "fields" => { "texto" => { "type" => "text", "required" => true } } } }) }
    in_store do
      press(take(folder))
      registry.forget("pedidos_demo")
      his { write_records(records: records_with(fields: { "recado" => nil }), manifest: { "version" => "2.0.0" }) }
      assert_equal [ [], false ], newer.difference.then { [ it.types, it.hides? ] }, "he has no record"

      row = ->(type, code, document, **more) { ExtensionRecord.insert!({ extension: "pedidos_demo", record_type: type, code:, schema_version: 1, document:, **more }) }
      row.("pedido", "PED-0001", { "cliente" => "Heitor" }, state: "recebido")
      assert_equal [ [], true ], newer.difference.then { [ it.types, it.hides? ] }, "nobody can say that nothing changes"
      row.("pedido", "PED-0002", { "cliente" => "Heitor", "recado" => "sem sal", ExtensionRecord::READ => { "read_at" => "2026-12-01" } }, state: "embalado", schema_version: 2)
      row.("nota", "NTA-0001", { "texto" => "comprar farinha" })
      nota, pedido = newer.difference.types
      assert_equal [ "nota", "gone", 1, 1 ], nota.then { [ it.label, it.change, it.count, it.hidden ] }
      assert_equal [ "Pedido", "other", 2, 1, %w[ recado ], %w[ embalado ], false, true, [] ], pedido.then { [ it.label, it.change, it.count, it.hidden, it.gone, it.states, it.stateless, it.older, it.other ] }
    end
  end

  test "exports all his records first by the box, and updates nothing when that fails or when one changed meanwhile" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      turn_on_package
      order = acting_as(:owner) { add_order({ "recado" => "sem sal" }) }
      digest = mine.content_digest
      his { write_records(records: { "fornada" => { **RECORDS["pedido"], "prefix" => "FOR" } }, commands: { "create" => { "act" => "create", "record" => "fornada" } }, manifest: { "version" => "2.0.0" }) }
      offer = newer
      exporting = -> { offer.installation(shown: offer.shown, export: true) }
      stands = -> { [ mine.content_digest, registry.packages["pedidos_demo"].digest, Extension::Shelf.digest_of("pedidos_demo"), Event.where(action: "extension_updated").count ] }

      just_before(File, :link) { raise Errno::ENOSPC }
      assert_equal :records_not_exported, refused { in_person { exporting.call.call } }.reason
      assert_equal [ digest, digest, digest, 0 ], stands.call

      just_after(Extension::Records, :export) { acting_as(:owner) { Brain::Extensions.run("pedidos_demo.revise") { order.reload.revise({ "recado" => "sem glúten" }) } } }
      late = exporting.call
      assert_equal :update_records, refused { in_person { late.call } }.reason
      assert_equal [ digest, digest, digest, 0 ], stands.call
      assert_equal 1, late.exports.size, "what was written is told"
      assert_empty kept.exist? ? kept.children : []

      %i[ agent relay unattended ].each { |who| assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { exporting.call.call } } }
      assert_equal 1, Export.count

      done = in_person { exporting.call.tap(&:call) }
      assert_equal "2.0.0", mine.version
      assert_match "sem glúten", done.exports.sole.kept_text("md").force_encoding("UTF-8")
      assert_equal "sem glúten", order.reload.document["recado"]
    end
  end

  test "more to read and a changed skill wait for him, it stays on, and what it reads no more is asked again when it comes back" do
    write = ->(version, reads, body) { his { write_package(manifest: { "version" => version, "reads" => reads }, body:) } }
    folder = write.("1.0.0", %w[ tasks people ], "Leia os pedidos.")
    in_store do
      press(take(folder))
      acting_as(:owner) { Extension.turn_on("pedidos_demo", reads: %w[ pedidos_demo@tasks pedidos_demo@people ], skills: Extension::Activation.new("pedidos_demo").skills.map(&:token)) }
      assert_equal [ [], 1 ], [ mine.reads_to_accept, offered_skills ]

      write.("2.0.0", %w[ tasks transcripts ], "Leia os pedidos e avise.")
      difference = newer.difference
      assert_equal [ { "reads" => %w[ transcripts ] }, { "reads" => %w[ people ] }, %w[ pedidosdemo ], true ], [ difference.more, difference.less, difference.skills, difference.asks_more? ]
      press(newer)
      assert_equal [ true, %w[ transcripts ], 0 ], [ mine.enabled, mine.reads_to_accept, offered_skills ]
      assert Extension::Activation.new("pedidos_demo").asks_again?

      write.("3.0.0", %w[ tasks people ], "Leia os pedidos e avise.")
      press(newer)
      assert_equal %w[ people ], mine.reads_to_accept, "his yes to it went with the version that read it"
    end
  end

  test "other hosts end his yes to the network and the key, for good" do
    hosts = ->(version, *names) { his { write_connected("pedidos_demo", hosts: names, version:) } }
    folder = hosts.("1.0.0", "api.forno-demo.example")
    in_store do
      press(take(folder))
      acting_as(:owner) { Extension.turn_on("pedidos_demo") }
      in_person { mine.allow_network && mine.give_key("chave-demo") } # secret-scan: allow

      hosts.("1.1.0", "api.forno-demo.example")
      assert_not newer.difference.network_ends?
      press(newer)
      assert_equal [ true, true ], [ mine.network_allowed?, mine.key? ]

      hosts.("2.0.0", "outra.forno-demo.example")
      difference = newer.difference
      assert_equal [ true, %w[ api.forno-demo.example ], { "hosts" => %w[ outra.forno-demo.example ], "credential" => %w[ outra.forno-demo.example ] } ], [ difference.network_ends?, difference.key_going, difference.more ]
      press(newer)
      assert_equal [ false, 0, "asked" ], [ mine.network_allowed?, Credential.of_extension("pedidos_demo").count, mine.network_state ]

      hosts.("3.0.0", "api.forno-demo.example")
      press(newer)
      assert_not mine.network_allowed?, "a yes that ended does not come back with the hosts it was for"
    end
  end

  test "a skill he accepted once is not given to agents when a later version has it again, whatever came between" do
    write = ->(version, body) { his { body ? write_package(manifest: { "version" => version }, body:) : write_records(manifest: { "version" => version }) } }
    { "without it" => nil, "with another, not read" => "Leia os pedidos e avise." }.each do |between, body|
      folder = write.("1.0.0", "Leia os pedidos.")
      in_store do
        press(take(folder))
        turn_on_package
        write.("1.1.0", "Leia os pedidos.")
        press(newer)
        assert_equal [ 1, 0 ], [ offered_skills, Extension::Skills.unread.size ], "the very same text stands"

        write.("2.0.0", body)
        press(newer)
        assert_equal 0, offered_skills, between
        write.("3.0.0", "Leia os pedidos.")
        assert_equal %w[ pedidosdemo ], newer.difference.skills, between
        press(newer)
        assert_equal [ 0, 1, true ], [ offered_skills, Extension::Skills.unread.size, Extension::Activation.new("pedidos_demo").asks_again? ], between
        turn_on_package
        assert_equal 1, offered_skills, "until he reads it"
        acting_as(:owner) { mine.remove }
        FileUtils.rm_rf(@packages.join("pedidos_demo"))
      end
    end
  end

  test "another version is an update when the one he has broke too: its hosts, its key, its reads and its skill are asked again" do
    write = ->(version, host, reads, body) { his { write_package(manifest: { "version" => version, "reads" => reads, "egress" => [ host ], "credential" => host }, body:) } }
    [ :again, :newer ].each do |way|
      folder = write.("1.0.0", "api.forno-demo.example", %w[ tasks people ], "Leia os pedidos.")
      in_store do
        press(take(folder))
        acting_as(:owner) { Extension.turn_on("pedidos_demo", reads: %w[ pedidos_demo@tasks pedidos_demo@people ], skills: Extension::Activation.new("pedidos_demo").skills.map(&:token)) }
        in_person { mine.allow_network && mine.give_key("chave-demo") } # secret-scan: allow
        FileUtils.rm_rf(@packages.join("pedidos_demo"))
        read_packages

        write.("2.0.0", "outra.forno-demo.example", %w[ tasks ], "Leia os pedidos e avise.")
        offer = in_person { Extension::Offer.public_send(way, "pedidos_demo") }
        assert_equal [ true, false, false, true, %w[ api.forno-demo.example ] ], [ offer.update?, offer.again?, offer.difference.known?, offer.difference.network_ends?, offer.difference.key_going ], way
        press(offer)
        assert_equal [ "2.0.0", true, 0, "asked", 0 ], [ mine.version, mine.enabled, Credential.of_extension("pedidos_demo").count, mine.network_state, offered_skills ], way

        write.("3.0.0", "api.forno-demo.example", %w[ tasks people ], "Leia os pedidos.")
        press(newer)
        assert_equal [ false, false, %w[ people ], 0 ], [ mine.network_allowed?, mine.key?, mine.reads_to_accept, offered_skills ], way
        package = registry.packages["pedidos_demo"]
        write.("4.0.0", "api.forno-demo.example", [], "Leia.")
        fourth = Brain::Extensions::Declarative::Package.read(folder, reserved: Brain::Extensions::Declarative::Reserved.new(registry.without("pedidos_demo")))
        assert_raises(Brain::Extensions::Refused, "no version comes in as the one he has") { acting_as(:owner) { mine.install(fourth, commit: nil, place: mine.place) } }
        assert_equal package.digest, mine.content_digest
        acting_as(:owner) { mine.remove }
        FileUtils.rm_rf(@packages.join("pedidos_demo"))
      end
    end
  end

  test "installs a broken one of the catalog's again only as it was: a newer version there is an update, with its dialog" do
    first = admit
    in_store do
      install(first)
      turn_on_package
      FileUtils.rm_rf(@packages.join("pedidos_demo"))
      read_packages
      card = ->(list) { acting_as(:owner) { list.find { it.name == "pedidos_demo" } } }
      assert_equal [ true, nil, %i[ reinstall ] ], [ card.(Extension::Store.cards).again, card.(Extension::InstalledList.new.cards).newer, card.(Extension::InstalledList.new.cards).errors.map(&:fix) ]

      second = admit { write_records(manifest: { "version" => "1.1.0" }) }
      acting_as(:owner) { Extension::Catalog.read_now }
      assert_equal [ false, true, true ], card.(Extension::Store.cards).then { [ it.again, it.newer, it.installed ] }
      assert_equal [ "1.1.0", %i[ newer ], false ], card.(Extension::InstalledList.new.cards).then { [ it.newer, it.errors.map(&:fix), it.switchable? ] }
      assert_equal :install_already, refused { install(second) }.reason
      press(newer)
      assert_equal [ "1.1.0", true, second["digest"] ], [ mine.version, mine.enabled, registry.packages["pedidos_demo"].digest ]
    end
  end

  test "says what becomes of his records, and leaves every one of them as it was" do
    folder = his { write_records(records: { **RECORDS, "nota" => { "prefix" => "NTA", "schema_version" => 2, "title" => "texto", "fields" => { "texto" => { "type" => "text", "required" => true } } } }) }
    in_store do
      press(take(folder))
      turn_on_package
      order = acting_as(:owner) { add_order({ "recado" => "sem sal", "canal" => "balcao" }) }
      note = acting_as(:owner) { Brain::Extensions.run("pedidos_demo.create") { ExtensionRecord.add(registry.packages["pedidos_demo"].types.find { it.name == "nota" }, { "texto" => "comprar farinha" }) } }

      fewer = records_with(fields: { "recado" => nil, "entrega" => { "type" => "date", "required" => true } }, schema_version: 2)
      his { write_records(records: { **fewer, "conta" => { "prefix" => "CTA", "schema_version" => 1, "title" => "nome", "fields" => { "nome" => { "type" => "text", "required" => true } } } }, manifest: { "version" => "2.0.0" }) }
      types = newer.difference.types.index_by(&:name)
      assert_equal %w[ conta nota pedido ], types.keys.sort
      assert_equal [ "new", 0 ], types["conta"].then { [ it.change, it.count ] }
      assert_equal [ "gone", 1, "Nota" ], types["nota"].then { [ it.change, it.count, it.label ] }
      assert_equal [ "other", 1, %w[ Recado ], %w[ Entrega ], false ], types["pedido"].then { [ it.change, it.count, it.gone, it.other, it.older ] }

      before = ExtensionRecord.order(:id).map(&:attributes)
      press(newer)
      assert_equal before, ExtensionRecord.order(:id).map(&:attributes)
      assert_equal [ "Heitor", nil, "sem sal" ], order.reload.then { [ it.fields["cliente"], it.fields["recado"], it.document["recado"] ] }
      assert_equal [ true, "comprar farinha" ], note.reload.reading.then { [ it["read_only"], it["fields"]["texto"] ] }

      his { write_records(manifest: { "version" => "3.0.0" }) }
      assert_equal true, newer.difference.types.find { it.name == "pedido" }.older
    end
  end

  test "says what agents may do without him from now on, first of all what only he did, and the fingerprint has it" do
    pedido = RECORDS["pedido"]
    fewer = COMMANDS.slice("create", "revise", "move", "devolver", "entregar").merge("create" => { "act" => "create", "record" => "pedido", "fields" => %w[ cliente ] }, "revise" => { "act" => "revise", "record" => "pedido", "fields" => pedido["fields"].keys - %w[ pago ] })
    write = ->(version, moves: {}, states: pedido["states"], commands: fewer) { his { write_records(records: records_with(moves: pedido["moves"].merge(moves).compact, states:), commands:, manifest: { "version" => version }) } }
    folder = write.("1.0.0")
    in_store do
      press(take(folder))
      write.("2.0.0")
      assert_equal [ [], false ], newer.difference.then { [ it.freed, it.asks_more? ] }
      same = newer.shown

      free = ->(**changes) { write.("2.0.0", **changes) && newer.difference.then { |difference| assert(difference.asks_more?) && difference.freed.sole } }
      gate = free.(moves: { "entregar" => { "from" => %w[ pronto ], "to" => "retirado" } })
      assert_equal [ "Pedido", [ %w[ Pronto Retirado ] ], [] ], [ gate.label, gate.his, gate.ways ]
      assert_not_equal same, newer.shown
      other = free.(moves: { "entregar" => nil, "levar" => { "from" => %w[ pronto recebido ], "to" => "retirado" } }, commands: fewer.except("entregar").merge("levar" => { "act" => "move", "record" => "pedido", "move" => "levar" }))
      assert_equal [ [ %w[ Pronto Retirado ] ], [ %w[ Recebido Retirado ] ] ], [ other.his, other.ways ], "by another name, and a way there was not"
      start = free.(states: %w[ retirado recebido producao pronto ])
      assert_equal [ [ [ nil, "Retirado" ] ], [] ], [ start.his, start.ways ], "a new one begins where only he took one"

      undone = free.(moves: { "devolver" => nil }, commands: fewer.except("devolver"))
      assert_equal [ [ %w[ Producao Recebido ] ], [] ], [ undone.his, undone.ways ], "an undo goes back by it, and nothing keeps it for him any more"

      taken = free.(commands: fewer.merge("revise" => COMMANDS["revise"], "show" => COMMANDS["show"]))
      assert_equal [ %w[ Pago ], true, false ], [ taken.fields, taken.read, taken.create ]
      write.("2.0.0", moves: { "comecar" => { "from" => %w[ recebido ], "to" => "producao", "gate" => "owner" } })
      assert_empty newer.difference.freed, "a gate more frees nothing"

      registry.forget("pedidos_demo")
      assert_empty newer.difference.freed, "with no record of his there is nothing to say"
    end
  end

  test "with nothing to compare with, says all that agents may do with the records he has" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      turn_on_package
      acting_as(:owner) { add_order }
      his { write_package(manifest: { "version" => "2.0.0" }) }
      press(newer)
      his { write_records(manifest: { "version" => "3.0.0" }) }
      back = newer.difference.freed.sole
      assert_equal [ true, true, [], %w[ Recebido Producao ] ], [ back.create, back.read, back.his, back.ways.first ], "a type that comes back"
      registry.forget("pedidos_demo")
      said = newer
      assert_equal back.to_h, said.difference.freed.sole.to_h
      shown = said.shown
      ExtensionRecord.sole.delete
      assert_not_equal shown, said.shown
    end
  end

  test "says when the codes of new records begin another way" do
    folder = his { write_screens }
    in_store do
      press(take(folder))
      turn_on_package
      acting_as(:owner) { add_order }
      his { write_screens(records: { "pedido" => RECORDS["pedido"].merge("prefix" => "PDX") }, manifest: { "version" => "2.0.0" }) }
      assert_equal [ [ "other", %w[ PED PDX ] ] ], newer.difference.types.map { [ it.change, it.prefix ] }
      press(newer)
      assert_equal "PDX-0001", acting_as(:owner) { add_order.code }
      found = ->(text) { JumpMenu.new(text).results.select { it.reason == :exact_code }.map { [ it.code, it.path ] } }
      assert_equal [ [ [ "PED-0001", "/pedidos_demo/PED-0001" ] ] ] * 2, [ found.(" ped-0001 "), found.("PED-0001") ]
      assert_equal [ [ "PDX-0001", "/pedidos_demo/PDX-0001" ] ], found.("PDX-0001")
      assert_empty found.("PED-0002")
      acting_as(:owner) { mine.turn_off }
      assert_equal [ :area_off, "PED-0001" ], JumpMenu.new("PED-0001").results.first.then { [ it.kind, it.code ] }, "off, as any other of its records"
    end
  end

  test "a version that breaks who depends on it, or needs what is off, waits, and the one he has goes on" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      press(take(his("outra_demo") { write_package("outra_demo", manifest: { "requires" => { "pedidos_demo" => "~>1.0" } }) }))
      press(take(his("terceira_demo") { write_records("terceira_demo", records: { "bilhete" => { "prefix" => "BIL", "schema_version" => 1, "title" => "texto", "fields" => { "texto" => { "type" => "text", "required" => true }, "pedido" => { "type" => "link", "to" => "PED" } } } },
        commands: {}, manifest: { "requires" => { "pedidos_demo" => ">=1.0" } }) }))
      his { write_records(manifest: { "version" => "2.0.0" }) }
      refusal = refused { newer }
      assert_equal :update_breaks, refusal.reason
      assert_match "“Demo outra_demo”", refusal.message
      his { write_records(records: { "pedido" => RECORDS["pedido"].merge("prefix" => "PDX") }, manifest: { "version" => "1.1.0" }) }
      assert_match "“Demo terceira_demo”", refused { newer }.message

      acting_as(:owner) { %w[ terceira_demo outra_demo ].each { |name| Extension.find_by!(name:).remove } }
      turn_on_package
      his { write_records(manifest: { "version" => "1.1.0", "requires" => { "slack" => ">=1.0" } }) }
      assert_equal :update_needs, refused { newer }.reason
      assert_equal "1.0.0", registry.packages["pedidos_demo"].manifest.version
      registry.forget("pedidos_demo")
      assert_equal :update_needs, refused { newer }.reason, "his switch is on, loaded or not"
      acting_as(:owner) { mine.turn_off }
      assert newer.update?, "off, its chain is asked when he turns it on"
    end
  end

  test "a failure at any step leaves the version he has: its row, its folder, its words and what is loaded" do
    folder = his { write_records(templates: { "resumo" => "{{ today }}" }) }
    in_store do
      press(take(folder))
      turn_on_package
      his { write_records(templates: { "resumo" => "{{ today }}" }, manifest: { "version" => "2.0.0", "title" => "Outro nome" }) }
      offer, digest = newer, mine.content_digest
      word = -> { I18n.t("extension_packages.pedidos_demo.exports.resumo") }
      said = word.call

      full = ->(*, **) { raise Errno::ENOSPC }
      late = ->(from, to) { File.rename(from, to) && (raise(Errno::ENOSPC) if to.to_s.end_with?("/pedidos_demo") && from.to_s.include?("-arriving")) }
      { "the first rename" => [ Brain::Updater::Durable, :rename, full ], "the second" => [ Brain::Updater::Durable, :rename, late ], "the event" => [ Extension, :track_event, full ],
        "loading it" => [ AutoSync.singleton_class, :define, full ], "the last write" => [ Extension, :clear_stray_keys, full ] }.each do |what, (owner, method, broken)|
        original, calls = owner.instance_method(method), 0
        owner.define_method(method) { |*args, **options, &block| (calls += 1) == 1 || method == :rename ? instance_exec(*args, **options, &broken) : original.bind_call(self, *args, **options, &block) }
        assert_raises(Errno::ENOSPC, what) { press(offer) }
      ensure
        owner.define_method(method, original)
        assert_equal [ digest ] * 3, [ mine.content_digest, Extension::Shelf.digest_of("pedidos_demo"), registry.packages["pedidos_demo"]&.digest ], what
        assert_equal [ [], 0, said ], [ kept.exist? ? kept.children : [], Event.where(action: "extension_updated").count, word.call ], what
      end

      press(offer)
      assert_equal "2.0.0", mine.version
      assert_not_equal said, word.call
    end
  end

  test "an update that was killed between its renames is put back by the next start, and what is his is not deleted" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      digest = mine.content_digest
      [ ->(place) { }, ->(place) { place.mkpath && place.join("extension.yml").write("name: outra") } ].each do |left|
        Extension::Shelf.set_aside("pedidos_demo")
        left.call(@packages.join("pedidos_demo"))
        Extension::Shelf.mend
        assert_equal digest, Extension::Shelf.digest_of("pedidos_demo")
        assert_equal %w[ pedidos_demo ], read_packages.packages.keys
      end
      assert_equal 1, kept.children.size, "what was in its place"

      leave_a_note
      Extension::Shelf.mend
      assert @packages.join("pedidos_demo/anotacoes.txt").exist?, "with nothing to put back, a folder he changed stays"
    end
  end

  test "keeps no copy of its own once an update ended, so a start never puts one over a folder he changed" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      first = Extension::Shelf.set_aside("pedidos_demo")
      FileUtils.cp_r(first, @packages.join("pedidos_demo")) # what a kill after an older update left
      his { write_records(manifest: { "version" => "2.0.0" }) }
      press(newer)
      assert_empty kept.children
      second = kept.join("outra_demo-20261201-101112000-ab12").tap { FileUtils.cp_r(@packages.join("pedidos_demo"), it) }
      kept.join("pedidos_demo-20261201-101112001-ab12").tap(&:mkpath).join("anotacoes.txt").write("dele")
      his { write_records }
      press(newer)
      FileUtils.cp_r(second, kept.join("pedidos_demo-20261201-101112000-ab12"))
      his { write_records(manifest: { "version" => "2.0.0" }) }
      press(newer)
      assert_equal %w[ outra_demo-20261201-101112000-ab12 pedidos_demo-20261201-101112001-ab12 ], kept.children.map { it.basename.to_s }.sort
      leave_a_note
      Extension::Shelf.mend
      assert @packages.join("pedidos_demo/anotacoes.txt").exist?

      FileUtils.cp_r(second, kept.join("pedidos_demo-20261201-101112000-ab12"))
      press(in_person { Extension::Offer.again("pedidos_demo") })
      leave_a_note
      Extension::Shelf.mend
      assert @packages.join("pedidos_demo/anotacoes.txt").exist?, "nor once it was installed again"
    end
  end

  test "sets aside a folder that has something of his, and says where" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      leave_a_note
      his { write_records(manifest: { "version" => "2.0.0" }) }
      installation = newer.then { |offer| offer.installation(shown: offer.shown) }
      in_person { installation.call }
      assert_equal "ligar para o contador", installation.set_aside.join("anotacoes.txt").read
      assert_equal "2.0.0", read_packages.packages["pedidos_demo"].manifest.version
    end
  end

  test "one whose version he has does not load is updated, and says that nobody knows what changes" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      registry.forget("pedidos_demo")
      his { write_records(manifest: { "version" => "2.0.0", "reads" => %w[ tasks ] }) }
      difference = newer.difference
      assert_equal [ false, true, {} ], [ difference.known?, difference.asks_more?, difference.more ]
      press(newer)
      assert_equal "2.0.0", registry.packages["pedidos_demo"].manifest.version
    end
  end

  private
    def mine = Extension.find_by!(name: "pedidos_demo")
    def registry = Brain::Extensions.registry
    def newer(name = "pedidos_demo") = in_person { Extension::Offer.newer(name) }
    def take(place) = in_person { Extension::Offer.take(place.to_s) }
    def press(offer) = in_person { offer.installation(shown: offer.shown).call }
    def refused(&) = assert_raises(Brain::Extensions::Refused, &)
    def offered_skills = Extension::Skills.offered.count { it.extension == "pedidos_demo" }

    # A folder of his own, apart from the packages', written again each time.
    def his(name = "pedidos_demo")
      here, @packages = @packages, @repositories.join("do-dono").tap(&:mkpath)
      FileUtils.rm_rf(@packages.join(name))
      yield
    ensure
      @packages = here
    end
end
