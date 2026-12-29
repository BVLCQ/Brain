require "test_helper"
require "support/store_fixtures"

# What a removed extension left under its name, and who finds it (P7-06b, R14, ADR-0030 item 58).
class Extension::KeptTest < ActiveSupport::TestCase
  include StoreFixtures, DiskFixtures

  HOST = "git.forno-demo.com"
  URL = "https://#{HOST}/heitor-demo/pedidos"
  CATALOG = Extension::Installable::CATALOG

  setup do
    HostNames.leads[HOST] = HostNames::PUBLIC
    @his = @repositories.join("do dono").tap(&:mkpath)
  end

  test "one of another place takes the records of a removed one only by the box he ticks, whichever came first" do
    entry, folder = admit, his
    serve_git
    in_store do
      ways = { "catalog" => -> { install(entry, **it) }, "folder" => -> { press(take(folder), **it) }, "git" => -> { press(take(URL), **it) } }
      ways.each_key do |first|
        ways.except(first).each do |second, way|
          ways[first].(takes_records: true)
          leave_orders(2)
          kept = Extension::Kept.of("pedidos_demo", place(second, folder))
          assert_equal [ ExtensionRecord.count, place(first, folder), false ], [ kept.count, kept.earlier, kept.same_place? ], "#{first}, then #{second}"

          assert_equal :install_records, refused { way.({}) }.reason, "#{first}, then #{second}"
          assert_not Extension.exists?(name: "pedidos_demo")
          assert_equal "pedidos_demo", way.({ takes_records: true }).name
          assert_nil Extension::Kept.of("pedidos_demo", place(second, folder)), "it has them now"
          remove
        end
      end
    end
  end

  test "the same one from the same place finds its records again with no box" do
    entry, folder = admit, his
    in_store do
      press(take(folder))
      leave_orders(3)
      offer = take(folder)
      assert_equal [ 3, true ], offer.kept.then { [ it.count, it.same_place? ] }
      press(offer)
      turn_on_package
      acting_as(:owner) { assert_equal "PED-0004", add_order.code }
      remove

      forget_records
      assert_nil take(folder).kept, "with nothing left there is nothing to say"
      install(entry)
      leave_orders(1)
      install(entry)
    end
  end

  test "asks for the box when nobody knows where the earlier one came from, though Brain had installed another before it" do
    entry = admit
    in_store do
      install(entry)
      leave_orders(1)
      write_records
      read_packages
      turn_on_package
      acting_as(:owner) { add_order }
      remove
      FileUtils.rm_rf(@packages.join("pedidos_demo"))
      read_packages

      kept = Extension::Kept.of("pedidos_demo", CATALOG)
      assert_equal [ 2, nil, false ], [ kept.count, kept.earlier, kept.same_place? ]
      assert_equal :install_records, refused { install(entry) }.reason
      install(entry, takes_records: true)
    end
  end

  test "his press is on the count and the place he was shown: any other is refused, ticked or not" do
    entry, folder = admit, his
    in_store do
      acting_as(:owner) { Extension::Catalog.read_now }
      bare, plain = take(folder).shown, shown(entry)
      press(take(folder))
      leave_orders(2)
      acting_as(:owner) { Extension::Catalog.read_now }

      offer, dialog = take(folder), shown(entry)
      assert_equal 3, [ bare, offer.shown, dialog ].uniq.size
      assert_equal :offer_moved, refused { press(offer, shown: bare) }.reason
      assert_equal :install_moved, refused { acting_as(:owner) { Extension::Installation.new("pedidos_demo", shown: plain, takes_records: true).call } }.reason, "it said nothing of the records"

      seen = offer.shown
      forget_records(ExtensionRecord.where(id: ExtensionRecord.maximum(:id)))
      assert_equal :install_moved, refused { acting_as(:owner) { Extension::Installation.new("pedidos_demo", shown: dialog, takes_records: true).call } }.reason, "one record less"
      assert_equal :offer_moved, refused { press(offer, shown: seen) }.reason
      assert_not Extension.exists?(name: "pedidos_demo")
    end
  end

  test "looks again at what is kept once it is the only install at work" do
    folder = his
    in_store do
      press(take(folder))
      leave_orders(2)
      offer = take(folder)
      seen = offer.shown
      just_before(Extension::Shelf, :alone) { forget_records(ExtensionRecord.where(id: ExtensionRecord.maximum(:id))) }
      assert_equal :offer_moved, refused { press(offer, shown: seen) }.reason
      assert_not Extension.exists?(name: "pedidos_demo")
    end
  end

  test "says whether the catalog has another by the name in what his press has back" do
    folder = his
    in_store do
      offer = take(folder)
      before = offer.shown
      admit { write_records(manifest: { "version" => "9.0.0" }) }
      acting_as(:owner) { Extension::Catalog.read_now }
      assert offer.namesake?
      assert_equal :offer_moved, refused { press(offer, shown: before) }.reason
    end
  end

  test "nothing else of a removed one goes to the next of its name: neither the switch, the key, nor a yes of his" do
    folder = his { write_connected("pedidos_demo", reads: %w[ tasks transcripts ]) }
    in_store do
      press(take(folder))
      acting_as(:owner) { Extension.turn_on("pedidos_demo", reads: %w[ pedidos_demo@tasks pedidos_demo@transcripts ]) }
      in_person do
        Extension.find_by!(name: "pedidos_demo").allow_network
        Extension.find_by!(name: "pedidos_demo").give_key("chave-demo") # secret-scan: allow
      end
      assert_equal [ true, "allowed", true, [] ], what_he_gave
      remove

      press(take(folder))
      assert_equal [ false, "asked", false, %w[ tasks transcripts ] ], what_he_gave, "though it is the very same package"
      assert_empty Extension.accepted_skills(%w[ pedidos_demo ])
    end
  end

  private
    def his(&write)
      here, @packages = @packages, @his
      FileUtils.rm_rf(@his.join("pedidos_demo"))
      write ? write.call : write_records
    ensure
      @packages = here
    end

    def serve_git
      commit_package(away { write_records }, repo: URL)
      serve(URL)
    end

    def place(kind, folder) = { "catalog" => CATALOG, "folder" => { "from" => "folder", "path" => folder.to_s }, "git" => { "from" => "git", "url" => URL } }.fetch(kind)

    # The one that is installed keeps `count` more orders, and is removed.
    def leave_orders(count)
      turn_on_package
      acting_as(:owner) { count.times { add_order } }
      remove
    end

    def remove = acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").remove }
    def take(place) = in_person { Extension::Offer.take(place.to_s) }
    def press(offer, shown: offer.shown, **) = in_person { offer.installation(shown:, **).call }
    def forget_records(which = ExtensionRecord.all) = Current.set(presence: "system") { which.delete_all }
    def refused(&) = assert_raises(Brain::Extensions::Refused, &)

    def what_he_gave
      Extension.find_by!(name: "pedidos_demo").then { [ it.enabled, it.network_state, it.key?, it.reads_to_accept.sort ] }
    end
end
