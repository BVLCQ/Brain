require "test_helper"
require "support/reading_package"

# What he accepted a package to read of Brain (R6, P7-02, ADR-0030 item 27): what it said it reads when he turned it on, or when he
# accepted it since. A package that says it reads more gets nothing of it before he says yes, and an official one asks nothing.
class Extension::ReadsTest < ActiveSupport::TestCase
  include ReadingPackage

  test "refuses a reading to a package that says it reads more than it did when he turned it on, until he accepts" do
    on_reading_nothing
    write_reading

    with_packages do
      refused = assert_raises(Brain::Extensions::Refused) { make }
      assert_equal [ :reads_unaccepted, 0 ], [ refused.reason, ExtensionRecord.count ]
      assert_match(/Extensões/, refused.message)
      assert_equal [ [ I18n.t("extensions.errors.reads_changed"), :reads ] ], card.errors.map { [ it.message, it.fix ] }
      assert card.on, "it stays on meanwhile"

      assert_empty accept
      assert_equal [ "extension_reads_accepted", { "extension" => "fichas_demo", "reads" => READS } ], row.events.order(:id).last.then { [ it.action, it.particulars ] }
      make
      assert_equal [ 1, [] ], [ ExtensionRecord.count, card.errors ]
      assert_no_difference(-> { Event.count }) { accept }
    end
  end

  test "takes the acceptance from him in person, and of what he was shown as it is now" do
    on_reading_nothing
    write_reading
    with_packages do
      %i[ agent relay unattended ].each do |who|
        assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { row.turn_on(reads: shown, **provenance_of(who)) } }
      end
      [ [], shown.drop(1), shown.map { it.sub("fichas_demo", "outras_demo") } ].each do |reads|
        assert_equal :reads_unshown, assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { row.turn_on(reads:) } }.reason
      end
      assert_no_difference(-> { Event.count }) { acting_as(:owner) { row.turn_on } }
      assert_equal READS, row.reads_to_accept
    end
  end

  test "keeps what it reads with his Ligar, and takes none as accepted from one before this" do
    write_reading
    with_packages do
      acting_as(:owner) { Extension.turn_on("fichas_demo", reads: Extension::Activation.new("fichas_demo").reads) }
      assert_equal READS, row.events.sole.particulars["reads"]
      make
      acting_as(:agent) { [ row.turn_off(**provenance_of(:agent)), row.turn_on(**provenance_of(:agent)) ] }
      assert_empty row.reads_to_accept, "what he accepted stands"
      row.destroy!

      acting_as(:owner) { Extension.create!(name: "fichas_demo", kind: "declarative", version: "1.0.0", enabled: true).track_event(:enabled, particulars: { extension: "fichas_demo" }) }
      assert_equal READS, row.reads_to_accept, "as an event kept it before this"
      assert_equal :reads_unaccepted, assert_raises(Brain::Extensions::Refused) { make }.reason
    end
  end

  test "takes nothing as accepted from an agent that turns one on" do
    write_reading
    with_packages do
      acting_as(:agent) { Extension.turn_on("fichas_demo", reads: Extension::Activation.new("fichas_demo").reads, **provenance_of(:agent)) }
      assert_equal [ true, READS, false ], [ row.enabled, row.reads_to_accept, row.events.sole.particulars.key?("reads") ]
      accept
      assert_empty row.reads_to_accept
    end
  end

  test "asks again for what is new alone, and brings his yes back with the undo of a turning off" do
    write_reading(records: week_only, reads: READS - %w[ people.read ])
    with_packages do
      turn_on_package("fichas_demo")
      off = acting_as(:owner) { row.turn_off; row.events.order(:id).last }
      acting_as(:owner) { off.undo }
      assert_empty row.reads_to_accept
    end
    write_reading
    with_packages { assert_equal %w[ people.read ], row.reads_to_accept }
    write_reading(records: week_only, reads: READS - %w[ people.read ])
    with_packages { assert_empty row.reads_to_accept, "it says less, and he has nothing to answer" }
  end

  test "has the switch that turns one on at once accept what needs no dialog, and never what is most his" do
    write_reading
    with_packages do
      assert_predicate Extension::Activation.new("fichas_demo"), :immediate?
      acting_as(:owner) { Extension.turn_on("fichas_demo") }
      assert_empty row.reads_to_accept
      acting_as(:owner) { row.turn_off }
    end
    write_reading(reads: READS + %w[ memory ])
    with_packages do
      assert_not Extension::Activation.new("fichas_demo").immediate?
      acting_as(:owner) { row.turn_on }
      assert_equal %w[ memory ], row.reads_to_accept, "a press of an old page did not show it"
    end
  end

  test "keeps his yes to what it reads and his yes to its hosts apart, each with its own word" do
    egress = { "egress" => [ "forno.example" ] }
    write_reading(records: ReadingPackage::TYPED, commands: COMMANDS.slice("anotar"), reads: [], manifest: egress)
    with_packages do
      turn_on_package("fichas_demo")
      in_person { row.allow_network }
    end

    write_reading(manifest: egress)
    with_packages do
      assert_equal [ READS, "allowed" ], [ row.reads_to_accept, row.network_state ], "his yes to a host is no yes to a reading"
      assert_raises(Brain::Extensions::Refused) { make }
    end
    write_reading(manifest: { "egress" => [ "forno.example", "outro.example" ] })
    with_packages do
      accept
      assert_equal [ [], "changed" ], [ row.reads_to_accept, row.network_state ], "nor the other way round"
      make
    end
  end

  test "asks nothing of an official extension" do
    assert_not_empty Brain::Extensions.registry.manifest("reports").reads
    turn_on "reports"
    official = Extension.find_by!(name: "reports")

    assert_equal [ [], false ], [ official.reads_to_accept, official.events.any? { it.particulars.key?("reads") } ]
    acting_as(:owner) { Brain::Extensions.run("reports.generate") { Brain::Extensions::Declarative::Command.call({ "tipo" => "retrato" }) } }
    assert_equal 1, ExtensionRecord.count
  end

  private
    def on_reading_nothing
      write_reading(records: ReadingPackage::TYPED, commands: COMMANDS.slice("anotar"), reads: [])
      with_packages { turn_on_package("fichas_demo") }
      assert_equal [], row.events.sole.particulars["reads"]
    end

    def week_only
      ficha = RECORDS["ficha"]
      { "ficha" => ficha.merge("fields" => ficha["fields"].merge("de" => { "type" => "choice", "required" => true, "options" => %w[ semana ] }), "snapshot" => ficha["snapshot"].merge("of" => ficha["snapshot"]["of"].slice("semana"))) }
    end

    def row = Extension.find_by!(name: "fichas_demo")
    def card = Extension::InstalledList.new.others.find { it.name == "fichas_demo" }
    def shown = Extension::Activation.new("fichas_demo").reads
    def accept = acting_as(:owner) { row.turn_on(reads: shown) }
    def make = acting_as(:owner) { Brain::Extensions.run("fichas_demo.gerar") { Brain::Extensions::Declarative::Command.call({ "de" => "tudo" }) } }
end
