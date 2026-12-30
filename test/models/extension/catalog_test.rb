require "test_helper"
require "support/package_fixtures"

# The catalog's list of removed extensions and what it does here (N-04, R15, P7-05, ADR-0030 items 41 to 44).
class Extension::CatalogTest < ActiveSupport::TestCase
  include PackageFixtures, DiskFixtures

  LIST = "https://raw.githubusercontent.com/BVLCQ/brain-extensions/main/removed.yaml"
  INDEX = "https://raw.githubusercontent.com/BVLCQ/brain-extensions/index/index.json"
  WHY = "mandava os pedidos para outro lugar"

  setup { catalog_answers }

  test "turns a removed extension off at the next look, says why in Atividade, on its card and in Saúde, and keeps what it has" do
    on_demo do
      acting_as(:owner) { add_order }
      removed "pedidos_demo" => WHY
      look

      assert_not Brain::Extensions.on?("pedidos_demo")
      event = Event.where(action: "extension_disabled").last
      assert_equal [ "system", "system", "catálogo de extensões", { "extension" => "pedidos_demo", "by" => "catalog", "why" => WHY } ],
        [ event.presence, event.actor_kind, event.source, event.particulars ]
      assert_equal "desligou a extensão pedidos_demo, que o catálogo de extensões retirou: “#{WHY}”", activity.activity_what(event)
      assert_equal 1, ExtensionRecord.count

      words = "O catálogo de extensões retirou esta: “#{WHY}”. Ela fica desligada enquanto estiver na lista de retiradas. O que ela já guardou continua aqui."
      card = Extension::InstalledList.new.cards.find { it.name == "pedidos_demo" }
      assert_equal [ [ words ], false, false ], [ card.errors.map(&:message), card.on, card.switchable? ]
      assert_includes Health::Checks.packages.map { [ it.check, it.level, it.cause ] }, [ "pedidos_demo.catalog", "aviso", words ]
    end
  end

  test "keeps it off for everybody and by every way while the list names it, and lets him turn it on once it does not" do
    write_package("rota_demo", skill: nil, manifest: { "requires" => { "pedidos_demo" => ">=1.0" } })
    on_demo do
      turn_on_package("rota_demo")
      removed "pedidos_demo" => WHY
      look
      assert_equal [ [ "pedidos_demo", nil ], [ "rota_demo", "pedidos_demo" ] ], Event.where(action: "extension_disabled").last(2).map { it.particulars.values_at("extension", "dependency") }.sort_by(&:first)

      off = Event.where(action: "extension_disabled").find { it.particulars["extension"] == "pedidos_demo" }
      ways = { "his switch" => -> { Extension.turn_on("pedidos_demo") }, "a chain" => -> { Extension.turn_on("rota_demo") }, "an undo" => -> { off.undo } }
      ways.each do |way, turn|
        assert_equal :catalog_removed, assert_raises(Brain::Extensions::Refused, way) { acting_as(:owner, &turn) }.reason, way
      end
      assert_raises(Brain::Extensions::Refused) { acting_as(:agent) { Extension.turn_on("pedidos_demo", **provenance_of(:agent)) } }
      assert_match WHY, Extension::Activation.new("rota_demo").refusal
      assert_empty Extension.on
      offs = Event.where(action: "extension_disabled").to_a
      assert_equal [ nil, nil ], offs.map(&:undo_state), "no Desfazer that could only refuse, its dependent's included"

      removed({})
      travel 25.hours
      look
      assert_empty Extension.on, "nothing comes back by itself"
      assert_equal [ :undoable, :undoable ], offs.map(&:undo_state), "off the list, the way back is offered again"
      turn_on_package
      assert Brain::Extensions.on?("pedidos_demo")
    end
  end

  test "offers no Desfazer for one he turned off himself, while the list names what it needs" do
    write_package("rota_demo", skill: nil, manifest: { "requires" => { "pedidos_demo" => ">=1.0" } })
    on_demo do
      turn_on_package("rota_demo")
      in_person { Extension.find_by!(name: "rota_demo").turn_off }
      off = Event.where(action: "extension_disabled").sole
      assert_equal [ nil, :undoable ], [ off.particulars["dependency"], off.undo_state ]

      removed "pedidos_demo" => WHY
      look
      assert_nil off.undo_state
    end
  end

  test "holds the last list with no network, over whatever turned a removed one back on" do
    on_demo do
      removed "pedidos_demo" => WHY
      look
      Extension.find_by!(name: "pedidos_demo").update_columns(enabled: true)
      WebMock.reset!

      look
      assert_not Brain::Extensions.on?("pedidos_demo")
    end
  end

  test "never touches an official, a native or a package the list does not name" do
    turn_on = ->((name, kind)) { Extension.find_or_create_by!(name:) { it.assign_attributes(kind:, version: "1.0.0") }.update_columns(enabled: true, kind:) }
    on_demo do
      { "slack" => "official", "processes" => "official", "forno_nativo" => "native_local" }.each(&turn_on)
      before = Extension.switched_on.order(:name).pluck(:name)
      removed((Brain::Extensions.registry.manifests.map(&:name) - %w[ pedidos_demo ] + %w[ forno_nativo outra_demo ]).index_with(WHY))
      look

      assert_equal before, Extension.switched_on.order(:name).pluck(:name)
      assert_empty Extension::Catalog.removed_among(%w[ slack forno_nativo ])
    end
  end

  test "turns off every package of his when the list names them all" do
    write_package("vitrine_demo", skill: nil)
    on_demo do
      turn_on_package("vitrine_demo")
      removed "pedidos_demo" => WHY, "vitrine_demo" => WHY, **(1..5_000).to_h { [ "extensao_#{it}", WHY ] }
      look
      assert_empty Extension.switched_on
    end
  end

  # An answer that is not a whole list turns nothing off, leaves the last good one ruling, and is said in Saúde.
  RUBBISH = {
    "a page" => "<html><body>Not Found</body></html>", "nothing" => "", "a list with no format" => "removed: []\n", "another format" => "format: 2\nremoved:\n  - name: pedidos_demo\n",
    "no list" => "format: 1\n", "a mapping" => "format: 1\nremoved: {name: pedidos_demo}\n", "an item with no name" => "format: 1\nremoved:\n  - name: pedidos_demo\n  - reason: x\n",
    "a pattern" => "format: 1\nremoved:\n  - name: pedidos_demo\n  - name: \"*\"\n", "an alias" => "format: 1\nremoved:\n  - &a {name: pedidos_demo}\n  - *a\n",
    "a tag" => "format: 1\nremoved: !ruby/array:Array\n  - name: pedidos_demo\n", "two documents" => "format: 1\nremoved: [{name: pedidos_demo}]\n---\nx: 1\n",
    "a repeated key" => "format: 1\nremoved: [{name: pedidos_demo}]\nremoved: []\n", "a compressed list nobody asked for" => Zlib.gzip("format: 1\nremoved: [{name: pedidos_demo}]\n"), "no UTF-8" => "format: 1\nremoved: [{name: pedidos_demo}] # \xFF\n".b,
    "too deep" => "format: 1\nremoved: [{name: pedidos_demo, x: #{"[" * 40}#{"]" * 40}}]\n", "too big" => "format: 1\nremoved: [{name: pedidos_demo}]\n#" + "x" * 600.kilobytes
  }.freeze

  RUBBISH.each do |what, body|
    test "turns nothing off by #{what}, and says so" do
      on_demo do
        stub_request(:get, LIST).to_return(body:)
        look

        assert Brain::Extensions.on?("pedidos_demo")
        assert_equal [ "aviso", "unreadable" ], [ Health::Checks.catalog.level, Health::Checks.catalog.reason ]
        assert_not_requested :get, INDEX
      end
    end
  end

  test "turns nothing off by an answer that is cut short, moved, an error or silence, and the last list goes on ruling" do
    write_package("vitrine_demo", skill: nil)
    on_demo do
      turn_on_package("vitrine_demo")
      removed "pedidos_demo" => WHY
      look
      list = "format: 1\nremoved: [{name: vitrine_demo}]\n"
      elsewhere = stub_request(:get, "https://plantada.example/removed.yaml").to_return(body: list)

      { "cut short" => [ { body: list, headers: { "Content-Length" => "9000" } }, "unreadable" ], "moved" => [ { status: 302, headers: { "Location" => "https://plantada.example/removed.yaml" } }, "unreadable" ],
        "missing" => [ { status: 404, body: list }, "unreadable" ], "partial" => [ { status: 206, body: list }, "unreadable" ] }.each do |what, (answer, error)|
        travel 25.hours
        stub_request(:get, LIST).to_return(**answer)
        look
        assert_equal error, Extension::Catalog.error, what
      end
      travel 25.hours
      stub_request(:get, LIST).to_timeout
      look
      assert_equal "offline", Extension::Catalog.error

      assert_not_requested elsewhere
      assert_equal [ "vitrine_demo" ], Extension.on.pluck(:name)
      assert_equal [ "pedidos_demo" ], Extension::Catalog.removed_among(%w[ pedidos_demo vitrine_demo ]).keys
    end
  end

  test "still turns off by an item whose reason cannot be shown, or that says more than this Brain knows, and never shows it" do
    { "“Fim da frase”. O Brain pede a sua senha" => :quotes, "a\u2028b" => :line, "a\u202Eb" => :bidirectional, "x" * 201 => :long, 7 => :number }.each do |reason, what|
      on_demo do
        stub_request(:get, LIST).to_return(body: { "format" => 1, "removed" => [ { "name" => "pedidos_demo", "reason" => reason, "severity" => "alta" } ], "note" => "x" }.to_yaml)
        look

        assert_not Brain::Extensions.on?("pedidos_demo"), what
        assert_equal({ "pedidos_demo" => nil }, Extension::Catalog.removed_among(%w[ pedidos_demo ]), what)
        assert_equal "desligou a extensão pedidos_demo, que o catálogo de extensões retirou", activity.activity_what(Event.where(action: "extension_disabled").last)
        assert_match "sem dizer por quê", Health::Checks.packages.find { it.check == "pedidos_demo.catalog" }.cause
      end
      Extension.destroy_all
      FileUtils.rm_rf(Update.directory)
    end
  end

  test "reads once a day, again some hours after a failure, and at once when it never did" do
    on_demo do
      look
      assert_requested :get, LIST, times: 1
      travel(23.hours) { look }
      assert_requested :get, LIST, times: 1
      travel 25.hours
      stub_request(:get, LIST).to_timeout
      2.times { look }
      assert_requested :get, LIST, times: 2
      travel 4.hours
      look
      assert_requested :get, LIST, times: 3
      travel(-10.days) { look } # a clock put back does not make the last look a future one that lasts
      assert_requested :get, LIST, times: 4
    end
  end

  test "asks nobody anything while nothing of others is on, whatever the officials are, and closes the purpose itself" do
    with_packages do
      write_package(skill: nil)
      read_packages
      Extension.create!(name: "slack", version: "1.0.0", enabled: true)
      Extension.create!(name: "forno_nativo", version: "1.0.0", kind: "native_local", enabled: true)
      turn_on_package
      acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").turn_off }
      look

      assert_not_requested :any, /.*/
      assert_nil Health::Checks.catalog
      assert_equal :purpose_off, assert_raises(Outbound::Refused) { Outbound.request("extensions.catalog", LIST, payload_class: "none") }.reason
    end
  end

  test "goes to the catalog's own host alone, over https, or to the test catalog's own port on this machine" do
    on_demo do
      ask = ->(url) { Outbound::Policy.new.refusal_for("extensions.catalog", Outbound::Destination.new(URI(url))) }
      assert_nil ask.(LIST)
      assert_equal [ :https_required, :purpose_off, :purpose_off, :purpose_off, :purpose_off ],
        [ LIST.sub("https", "http"), "https://github.com/x", "https://raw.githubusercontent.com:8443/x", "http://127.0.0.1:3281/x", "https://raw.githubusercontent.com.plantada.example/x" ].map(&ask)

      ENV["BRAIN_CATALOG_URL"] = "http://127.0.0.1:3281/catalogo"
      assert_equal [ nil, :purpose_off, :purpose_off ], [ "http://127.0.0.1:3281/x", "http://127.0.0.1:3282/x", LIST ].map(&ask)
    ensure
      ENV.delete("BRAIN_CATALOG_URL")
    end
  end

  test "says nothing of his in the request, and lists it" do
    on_demo do
      look
      assert_requested(:get, LIST) { |request| request.body.blank? && request.headers["Accept-Encoding"] == "identity" && request.headers.values.join !~ /pedidos|#{Regexp.escape(Brain::Constants::VERSION)}/ }
      assert_equal [ [ "extensions.catalog", "raw.githubusercontent.com", true, 0, "none" ] ], EgressEntry.distinct.pluck(:purpose, :host, :allowed, :bytes_out, :payload_class)
    end
  end

  test "keeps of the index the entries that are whole, and one that is not leaves the list ruling" do
    entry = { "name" => "vitrine_demo", "version" => "1.0.0", "sha" => "a" * 40, "digest" => "sha256:#{"b" * 64}", "repo" => "https://github.com/padaria-demo/vitrine", "subdir" => "extensao",
      "category" => "operations", "title" => "Vitrine", "summary" => "O que está na vitrine.", "requires_brain" => ">=3.0 <4", "asks" => { "reads" => %w[ tasks ] } }
    broken = [ entry.merge("name" => "a_um", "repo" => "https://plantada.example/x/y"), entry.merge("name" => "a_dois", "sha" => "main"), entry.merge("name" => "a_tres", "title" => "Um\u202Edois"),
      entry.merge("name" => "a_quatro", "subdir" => "../x"), entry.merge("name" => "a_cinco", "asks" => { "reads" => "tudo" }), entry.except("digest").merge("name" => "a_seis"), "x", nil ]
    on_demo do
      stub_request(:get, INDEX).to_return(body: { "format" => 1, "entries" => [ entry.merge("html" => "<b>x</b>"), *broken, entry ] }.to_json)
      look
      assert_equal [ entry ], Extension::Catalog.entries
      assert_equal "ok", Health::Checks.catalog.level

      [ "<html>", "[]", "{\"format\":2,\"entries\":[]}", "[" * 100 ].each do |body|
        travel 25.hours
        stub_request(:get, INDEX).to_return(body:)
        look
        assert_equal [ [ entry ], "index", "aviso" ], [ Extension::Catalog.entries, Extension::Catalog.error, Health::Checks.catalog.level ], body
      end
    end
  end

  test "asks again some hours after the index alone was not read" do
    on_demo do
      stub_request(:get, INDEX).to_timeout
      look
      travel(2.hours) { look }
      assert_requested :get, INDEX, times: 1
      stub_request(:get, INDEX).to_return(body: { "format" => 1, "entries" => [] }.to_json)
      travel 4.hours
      2.times { look }
      assert_requested :get, INDEX, times: 2
      assert_nil Extension::Catalog.error
      travel(23.hours) { look }
      assert_requested :get, INDEX, times: 2
    end
  end

  test "says in Saúde when the list was read, and warns of a silent catalog only once that list is old" do
    on_demo do
      assert_equal [ "ok", "unread" ], [ Health::Checks.catalog.level, Health::Checks.catalog.reason ]
      look
      assert_equal [ "ok", "ok" ], [ Health::Checks.catalog.level, Health::Checks.catalog.reason ]

      stub_request(:get, LIST).to_timeout
      levels = [ 25.hours, 2.days ].map do |wait|
        travel wait
        look
        Health::Checks.catalog.then { [ it.level, it.reason, it.cause.include?("Nada foi desligado por isso: vale a lista de retiradas lida em") ] }
      end
      assert_equal [ [ "ok", "offline", true ], [ "aviso", "offline", true ] ], levels
    end
  end

  test "runs every five minutes, so a day the computer slept through is made up for" do
    assert_equal({ "class" => "Extension::CatalogJob", "schedule" => "every 5 minutes" }, YAML.load_file(Rails.root.join("config/recurring.yml")).dig("production", "extensions_catalog"))
  end

  test "is held by Auto-sync's round too, which says what went off, in Brain's own voice whoever started it" do
    stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]")
    on_demo do
      said = -> { acting_as(:owner) { AutoSync::Steps.update } }
      assert_equal "Brain na versão mais nova.", said.call
      removed "pedidos_demo" => WHY
      travel 25.hours
      assert_equal "Brain na versão mais nova. Desligada, porque o catálogo a retirou: a extensão pedidos_demo.", said.call
      assert_equal "system", Event.where(action: "extension_disabled").last.presence
    end
  end

  test "turns off the others when one does not let itself be turned off, and says that this one is still on, with its switch" do
    write_package("vitrine_demo", skill: nil)
    on_demo do
      turn_on_package("vitrine_demo")
      removed "pedidos_demo" => WHY, "vitrine_demo" => WHY
      just_before(Extension, :resolver) { raise "o primeiro falhou" if (@asked = @asked.to_i + 1) == 1 }
      look
      stuck = Extension.switched_on.sole.name

      words = "O catálogo de extensões retirou esta: “#{WHY}”. O Brain não conseguiu desligá-la, e ela continua ligada. Ele tenta de novo sozinho em alguns minutos. Você também pode desligá-la agora, em Configurações › Extensões."
      row = Health::Checks.packages.index_by(&:check).fetch("#{stuck}.catalog")
      assert_equal [ "erro", words ], [ row.level, row.cause ]
      card = Extension::InstalledList.new.cards.find { it.name == stuck }
      assert_equal [ [ words ], true, true ], [ card.errors.map(&:message), card.on, card.switchable? ]
      other = (%w[ pedidos_demo vitrine_demo ] - [ stuck ]).sole
      assert_equal "aviso", Health::Checks.packages.index_by(&:check).fetch("#{other}.catalog").level
      assert_not Extension::InstalledList.new.cards.find { it.name == other }.switchable?

      look
      assert_empty Extension.switched_on
    end
  end

  private
    # The demo with a package of others on, and nothing read yet.
    def on_demo
      write_records
      with_packages do
        turn_on_package
        yield
      end
    end

    def look = Extension::CatalogJob.perform_now

    def catalog_answers
      removed({})
      stub_request(:get, INDEX).to_return(body: { "format" => 1, "entries" => [] }.to_json)
    end

    def removed(names)
      stub_request(:get, LIST).to_return(body: { "format" => 1, "removed" => names.map { |name, reason| { "name" => name, "reason" => reason } } }.to_yaml)
    end

    def activity
      Object.new.extend(ActivitiesHelper).tap { |helper| def helper.t(...) = I18n.t(...) }
    end
end
