require "test_helper"
require "support/package_fixtures"

# An extension's own network and its key (P7-03b, R4, R8): his yes is to what he read and to nothing else, and the key is the
# extension's, for one host, seen by nobody.
class Extension::NetworkTest < ActiveSupport::TestCase
  include PackageFixtures

  KEY = "chave-demo-pedidos-0001" # secret-scan: allow
  API, PHOTOS = PackageFixtures::HOSTS

  test "asks for his yes, takes it back, and keeps it while the extension is off" do
    connected do |extension|
      assert_equal [ "asked", false ], state(extension)
      allow
      assert_equal [ "allowed", true ], state(extension)
      assert_equal [ API, PHOTOS ], extension.events.last.particulars["hosts"]
      assert_no_difference(-> { Event.count }) { allow }

      acting_as(:owner) { extension.turn_off }
      assert_equal "allowed", extension.network_state
      acting_as(:owner) { extension.close_network }
      assert_equal [ "asked", false ], state(extension)
      assert_no_difference(-> { Event.count }) { acting_as(:owner) { extension.close_network } }
      allow
      acting_as(:owner) { extension.events.where(action: "extension_egress_allowed").last.undo }
      assert_equal "asked", extension.network_state
    end
  end

  test "is no yes to another declaration: a host more, one less, another for the key, or none for it" do
    connected { allow }
    { "one more" => { hosts: [ *HOSTS, "loja.forno-demo.example" ] }, "one less" => { hosts: [ API ] }, "another for the key" => { credential: PHOTOS }, "none" => { credential: nil } }.each do |what, declared|
      connected(**declared) { |extension| assert_equal [ "changed", false ], state(extension), what }
    end
    connected(hosts: HOSTS.reverse, credential: API, version: "1.1.0") { |extension| assert_equal [ "allowed", true ], state(extension), "the same, in another order and version" }
    write_package(skill: nil, manifest: { "declarative" => {} })
    with_packages { assert_nil Extension.find_by!(name: "pedidos_demo").network_state }
  end

  test "is no yes to another extension under the same name: a package's is not a native's" do
    connected do |extension|
      allow
      extension.update_columns(kind: "native_local")
      Brain::Extensions.registry.packages.delete("pedidos_demo")
      assert_equal [ "changed", false ], state(extension)
      extension.update_columns(kind: "official")
      assert_equal [ "changed", false ], state(extension)
    end
  end

  test "a start clears the key of a host that changed" do
    connected { |extension| allow; in_person { extension.give_key(KEY) } }
    connected(credential: PHOTOS) do
      hooks = SolidQueue::Worker.lifecycle_hooks.fetch(:start).select { it.source_location.first.end_with?("config/initializers/extensions.rb") }
      assert_difference(-> { Credential.count }, -1) { hooks.each(&:call) }
    end
  end

  test "is his alone, in person: no agent, not one with his words, no job and no extension opens the network or gives the key" do
    connected do |extension|
      PRESENCE_CASES.each_key do |who|
        acting_as(who) do
          [ -> { extension.allow_network }, -> { extension.give_key(KEY) } ].each { |act| assert_raises(Brain::Error::ForbiddenPresence, who.inspect) { act.call } } unless Current.voice == "owner" && Current.via == "ui"
        end
      end
      Current.set(presence: "owner", via: "cli") { assert_raises(Brain::Error::ForbiddenPresence) { extension.allow_network } }
      in_person { Current.set(actor_kind: "extension", actor_name: "pedidos_demo") { assert_raises(Brain::Error::ForbiddenPresence) { extension.allow_network } } }
      assert_equal [ "asked", 0 ], [ extension.network_state, Credential.count ]

      allow
      acting_as(:agent) { extension.close_network(**provenance_of(:agent)) }
      assert_equal "asked", extension.network_state, "the safe side is anybody's"
      closing = extension.events.last
      assert_raises(Brain::Error, "nor is it opened by an undo") { in_person { closing.undo } }
    end
  end

  test "keeps a key for the declared host alone, once he said yes, and shows it nowhere" do
    connected do |extension|
      assert_equal :credential_closed, refusal { extension.give_key(KEY) }
      allow
      in_person { extension.give_key("  #{KEY}\n") }
      assert_equal [ [ "extension.pedidos_demo.#{API}", KEY ] ], Credential.all.map { [ it.key, it.value ] }
      assert_equal({ "extension" => "pedidos_demo", "host" => API }, extension.events.last.particulars)
      assert_not_includes written, KEY
      assert_not_includes [ extension.inspect, extension.as_json, Credential.last.inspect, Credential.last.as_json, Credential.last.to_json ].join, KEY

      [ "", " ", "duas palavras", "chave\noutra", "ação", "x" * 4_001, "a\0b", nil ].each do |bad|
        error = assert_raises(Brain::Extensions::Refused, bad.inspect) { in_person { extension.give_key(bad) } }
        assert_equal :credential_shape, error.reason
        assert_not_includes error.message, bad if bad.present?
      end
      assert_equal KEY, Credential.sole.value

      acting_as(:owner) { extension.close_network }
      assert_equal :credential_closed, refusal { extension.give_key("outra") }
      acting_as(:owner) { extension.take_key }
      assert_equal [ false, "extension_credential_cleared" ], [ extension.key?, extension.events.last.action ]
    end
    connected(credential: nil) { |extension| assert_equal :credential_undeclared, refusal { extension.give_key(KEY) } }
  end

  test "clears a key when its host is another now, at the next start or with his next yes, and leaves everybody else's" do
    connected do |extension|
      allow
      in_person { extension.give_key(KEY) }
    end
    others = [ "extension.pedidosxdemo.#{API}", "extension.pedidos_demo2.#{API}", "memory.llm" ].each { Credential.create!(key: it, value: "outra") }
    keys = -> { Credential.pluck(:key) - others }

    FileUtils.rm_rf(@packages.join("pedidos_demo"))
    with_packages { Extension.clear_stray_keys }
    assert_equal 1, keys.call.size, "a package that cannot be read said nothing"
    connected { Extension.clear_stray_keys }
    assert_equal 1, keys.call.size, "the same host"

    connected(credential: PHOTOS) do |extension|
      assert_equal [ false, nil ], [ extension.key?, extension.key_value ], "never taken for the other host, swept or not"
      Extension.transaction(requires_new: true) do
        Extension.clear_stray_keys
        assert_empty keys.call
        assert_equal [ "system", API ], extension.events.last.then { [ it.presence, it.particulars["host"] ] }
        raise ActiveRecord::Rollback
      end
      assert_equal 1, keys.call.size
      allow
      assert_empty keys.call
    end
  end

  test "leaves with the extension: its key, and his yes to one of the same name that comes after" do
    connected do |extension|
      allow
      in_person { extension.give_key(KEY) }
      kept = Credential.create!(key: "extension.pedidosxdemo.#{API}", value: "outra")
      acting_as(:owner) { extension.remove }
      assert_equal [ kept ], Credential.all.to_a

      write_connected
      read_packages
      turn_on_package
      assert_equal "asked", Extension.find_by!(name: "pedidos_demo").network_state
    end
  end

  private
    def connected(**)
      write_connected(**)
      with_packages do |registry|
        assert_empty registry.broken
        turn_on_package unless Extension.exists?(name: "pedidos_demo")
        yield Extension.find_by!(name: "pedidos_demo")
      end
    end

    def allow = in_person { Extension.find_by!(name: "pedidos_demo").allow_network }
    def state(extension) = [ extension.network_state, extension.network_allowed? ]
    def refusal(&act) = assert_raises(Brain::Extensions::Refused) { in_person(&act) }.reason

    # Every row of every table, as SQLite has it.
    def written
      connection = ApplicationRecord.connection
      connection.tables.flat_map { connection.select_rows("SELECT * FROM #{connection.quote_table_name(it)}") }.to_s
    end
end
