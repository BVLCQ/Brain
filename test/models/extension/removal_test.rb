require "test_helper"
require "support/store_fixtures"
require "support/export_fixtures"

# Removing on the page (P7-06e, N-07, R14, ADR-0030 items 72 to 74): exactly what the dialog said, the records exported first, and dependents only
# by the press that names them.
class Extension::RemovalTest < ActiveSupport::TestCase
  include StoreFixtures, DiskFixtures, ExportFixtures

  setup { @his = @repositories.join("do-dono").tap(&:mkpath) }

  test "exports the records, then takes the row, the key and the folder, and the records stay" do
    installed(records: 2) do
      in_person { mine.turn_on(reads: []) }
      removal = press(export: true)

      assert_equal %w[ pedidos_demo ], removal.removed
      assert_equal 2, whole(removal.exports.sole)["records"].size
      assert_equal %w[ export_exported extension_removed ], Event.where(action: %w[ export_exported extension_removed ]).order(:id).pluck(:action)
      assert_not Extension.exists?(name: "pedidos_demo")
      assert_not @packages.join("pedidos_demo").exist?
      assert_equal 2, ExtensionRecord.count
      assert_empty notes
    end
  end

  test "removes nothing when the export fails, and says so" do
    installed(records: 1) do
      just_before(File, :link) { raise Errno::ENOSPC }
      error = refused { press(export: true) }
      assert_equal :records_not_exported, error.reason
      assert_match(/nada mudou na extensão/, error.message)
      assert mine.enabled
      assert_equal 0, Event.where(action: "extension_removed").count

      assert_equal %w[ pedidos_demo ], press.removed, "without the export it is his to remove"
      assert_equal 0, Export.where(status: Export::DONE).count
    end
  end

  test "his press is on what the dialog said: records, a dependent, the switch or the folder of since refuse it" do
    installed(records: 1) do
      changes = {
        "a record" => -> { acting_as(:owner) { add_order } },
        "the switch" => -> { acting_as(:owner) { mine.turn_off } },
        "a file of his in the folder" => -> { leave_a_note },
        "a dependent" => -> { install_dependent }
      }
      changes.each do |what, change|
        seen = removal.shown
        change.call
        assert_equal :removal_moved, refused { press(shown: seen) }.reason, what
        assert Extension.exists?(name: "pedidos_demo")
      end
    end
  end

  test "a record written while the export was made removes nothing, and is not said to be in the files" do
    installed(records: 1) do
      just_after(Extension::Records, :export) { acting_as(:owner) { Brain::Extensions.run("pedidos_demo.revise") { ExtensionRecord.sole.revise({ "recado" => "sem glúten" }) } } }
      assert_equal :removal_records, refused { press(export: true) }.reason
      assert Extension.exists?(name: "pedidos_demo")
    end
  end

  test "names who depends on it and takes them only by the press that says so, dependents first, each with its own export" do
    installed(records: 1) do
      install_dependent
      assert_equal %w[ fornadas_demo pedidos_demo ], removal.leaving.map(&:name)
      assert_equal :removal_blocked, refused { press(export: true) }.reason
      assert_equal 0, Export.count, "refused before anything is written"
      assert_equal 2, Extension.where(name: %w[ fornadas_demo pedidos_demo ]).count

      assert_equal %w[ fornadas_demo pedidos_demo ], press(with_dependents: true, export: true).removed
      assert_equal %w[ pedidos_demo ], Export.pluck(:subject_code), "the other has none"
      assert_not Extension.exists?(name: %w[ fornadas_demo pedidos_demo ])
    end
  end

  test "counts a dependent whose package this start left out" do
    installed do
      install_dependent
      @packages.join("pedidos_demo/anotacoes.txt").write("x")
      read_packages
      assert_not Brain::Extensions.registry.packages.key?("fornadas_demo")

      assert_equal %w[ fornadas_demo ], removal.dependents.map(&:name)
      assert_equal :removal_blocked, refused { press }.reason
      assert_equal "aside", removal.leaving.last.folder
    end
  end

  test "refuses one that ships with Brain, one that is gone, and one a native of his needs" do
    installed do
      assert_equal :removal_ships, refused { press("processes") }.reason
      assert_equal :removal_gone, refused { press("outra_demo") }.reason

      install_dependent
      Extension.find_by!(name: "fornadas_demo").update_columns(kind: "native_local")
      Brain::Extensions.registry.packages.delete("fornadas_demo")
      assert_not removal.possible?
      assert_equal :removal_native, refused { press(with_dependents: true) }.reason
    end
  end

  test "is his alone, on the page" do
    installed do
      seen = removal.shown
      %i[ agent relay unattended ].each { |who| assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { Extension::Removal.new("pedidos_demo", shown: seen).call } } }
      assert Extension.exists?(name: "pedidos_demo")
    end
  end

  test "a removal cut after its commit is ended by the next start, and a note of one that did not happen touches nothing" do
    installed do
      just_before(Extension::Shelf, :take_away) { raise Interrupt }
      assert_raises(Interrupt) { press }
      assert_not Extension.exists?(name: "pedidos_demo")
      assert @packages.join("pedidos_demo").directory?

      Extension::Shelf.finish_leaving
      assert_not @packages.join("pedidos_demo").exist?
      assert_empty notes
    end

    installed do
      Extension::Shelf.note_leaving("pedidos_demo", mine.content_digest)
      Extension::Shelf.finish_leaving
      assert @packages.join("pedidos_demo").directory?
      assert_empty notes
    end
  end

  test "a folder the disk did not let go is told, and leaves at the next start" do
    installed do
      just_before(Extension::Shelf, :set_aside) { raise Errno::EACCES }
      assert_equal %w[ pedidos_demo ], press.left_there.map(&:name)
      Extension::Shelf.finish_leaving
      assert_not @packages.join("pedidos_demo").exist?
    end
  end

  test "a round after it runs nothing of it" do
    installed do
      press
      skipped = assert_raises(Run::Skipped) { AutoSync::Steps.routine("pedidos_demo", "conferir") }
      assert_no_match(/translation missing/i, skipped.message)
    end
  end

  private
    # The bakery's orders, installed from a folder of his and on, with so many records.
    def installed(records: 0)
      in_store do
        offer = in_person { Extension::Offer.take(his { write_records }.to_s) }
        in_person { offer.installation(shown: offer.shown, takes_records: true).call }
        turn_on_package
        acting_as(:owner) { records.times { add_order } }
        yield
      end
    end

    def install_dependent
      offer = in_person { Extension::Offer.take(his { write_package("fornadas_demo", skill: nil, manifest: { "requires" => { "pedidos_demo" => ">=1.0" }, "declarative" => {} }) }.to_s) }
      in_person { offer.installation(shown: offer.shown).call }
    end

    def his
      here, @packages = @packages, @his
      yield
    ensure
      @packages = here
    end

    def mine = Extension.find_by!(name: "pedidos_demo")
    def removal(name = "pedidos_demo", **) = Extension::Removal.new(name, **)
    def press(name = "pedidos_demo", shown: removal(name).shown, **) = removal(name, shown:, **).tap { |pressed| in_person { pressed.call } }
    def refused(&) = assert_raises(Brain::Extensions::Refused, &)
    def notes = Update.directory.glob("extension-leaving-*")
    def whole(export) = JSON.parse(export.kept_text("md").force_encoding("UTF-8")[/^```json\n(.*)^```$/m, 1])
end
