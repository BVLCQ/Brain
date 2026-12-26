require "test_helper"

# A kind an extension brings is written as the Core's own is (spec/06 §4; ADR-0029 item 1): only while the extension is on.
class Export::KindTest < ActiveSupport::TestCase
  include DiskFixtures, ExportFixtures, TestExtension

  test "writes an extension's kind while it is on, of no record, and undoes it when it is off" do
    turn_on_test_extension
    export = write

    assert_equal [ "prateleira", nil ], [ export.kind, export.subject_code ]
    assert_equal Batches::ShelfExport.call.values, %w[ md html ].map { folder.join("brain-prateleira.#{it}").read }
    assert_refused(:subject_unneeded) { write(subject: GOAL) }

    turn_off_test_extension
    assert_match "batches", assert_refused(:extension_off) { write }.message
    undo(exported(export))
    assert_not folder.join("brain-prateleira.md").exist?
  end

  test "refuses a builder that breaks or answers one file, and a name of the Core's" do
    turn_on_test_extension
    [ -> { raise "bug" }, -> { { "markdown" => "x" } }, -> { { "markdown" => "", "html" => "x" } } ].each do |answer|
      answering(answer) { assert_refused(:build_failed) { write } }
    end
    assert_empty Export.all

    points = Brain::Extensions::Points.new(Brain::Extensions.registry, Brain::Extensions.registry.manifests.find { it.name == "batches" })
    error = assert_raises(Brain::Extensions::Refused) { points.export_kind :goal, label: "batches.exports.prateleira", build: "Batches::ShelfExport" }
    assert_equal "export_kind", error.details[:field]
  end

  private
    def answering(answer)
      usual = Batches::ShelfExport.method(:call)
      Batches::ShelfExport.define_singleton_method(:call, &answer)
      yield
    ensure
      Batches::ShelfExport.define_singleton_method(:call, usual)
    end

    def write(**given) = acting_as(:owner) { Export.write(kind: "prateleira", **given) }
end
