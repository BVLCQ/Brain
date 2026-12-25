require "test_helper"

# The agent and service points an extension registers (P4-12, spec/11 §3): its skill from one file of its own, its
# resource at its own address, the kind it adds to Fontes, its export kind, its routine of the round with the words of
# its step. Each key is taken once; nothing of the Core's or another extension's is taken; a class or an address is
# always the extension's own.
class Brain::Extensions::AgentPointsTest < ActiveSupport::TestCase
  ROOT = Rails.root.join("test/fixtures/files/extensions")

  setup do
    @registry = Brain::Extensions::Registry.new
    @points = points_for("batches", root: ROOT.join("batches"))
  end

  test "registers the skill from the extension's own file, and never takes the Core's or another extension's name" do
    @points.skill :oven

    prompt = @registry.entries(:skill).sole
    assert_equal "batches", prompt.extension
    assert_equal "oven", prompt.attributes[:prompt].name
    assert_equal "Lê o forno e a prateleira de fornadas do dia, e registra uma fornada nova.", prompt.attributes[:prompt].description
    assert_equal "O que você quer com o forno?", prompt.attributes[:prompt].argument
    assert_includes prompt.attributes[:prompt].body, "`brain_batches` com a ação `list`"

    assert_refused(:name_taken) { @points.skill :dump }
    assert_refused(:point_invalid) { @points.skill :forno }
    assert_refused(:point_invalid) { @points.skill :padaria }
    assert_refused(:point_taken) { @points.skill :oven }
  end

  test "registers the resource at its own address, which the Core's and another extension's are not" do
    @points.resource :notas, uri: "brain://batches/notas", description: "batches.resources.notas", read: "Batches::Notes"

    entry = @registry.entries(:resource).sole
    assert_equal [ "batches", "brain://batches/notas", "Batches::Notes" ], [ entry.extension, entry.attributes[:uri], entry.attributes[:read] ]

    assert_refused(:uri_taken) { @points.resource :contrato, uri: "brain://contract", description: "batches.resources.notas", read: "Batches::Notes" }
    rubric = points_for("opportunities")
    rubric.resource :rubric_ice, uri: "brain://rubric/ice", description: "opportunities.resources.rubric_ice", read: "Opportunities::Rubric"
    assert_refused(:uri_taken) do
      @points.resource :rubrica, uri: "brain://rubric/ice", description: "batches.resources.notas", read: "Batches::Notes"
    end
    assert_refused(:point_invalid) do
      @points.resource :originais, uri: "brain://batches/../../originals", description: "batches.resources.notas", read: "Batches::Notes"
    end
    assert_refused(:point_invalid) do
      @points.resource :originais, uri: "brain://batches/originais", description: "os originais da padaria", read: "Batches::Notes"
    end
    assert_refused(:point_invalid) do
      @points.resource :originais, uri: "brain://batches/originais", description: "batches.resources.notas", read: "Original::Text"
    end
  end

  test "registers the kind it adds to Fontes, with its default read tools and a signal of the closed list" do
    @points.source_kind :forno_log, read_tools: %w[ forno_read ], signal: "meeting_happened", on_change: true

    kind = @registry.entries(:source_kind).sole
    assert_equal [ "batches", %w[ forno_read ], "meeting_happened", true ],
      [ kind.extension, kind.attributes[:read_tools], kind.attributes[:signal], kind.attributes[:on_change] ]

    assert_refused(:point_invalid) { @points.source_kind :gmail }
    assert_refused(:point_invalid) { @points.source_kind :forno_log, signal: "o forno apitou" }
    assert_refused(:point_invalid) { @points.source_kind :forno_log, read_tools: "forno_read" }
    assert_refused(:point_invalid) { @points.source_kind :forno_log, on_change: "sim" }

    assert_refused(:point_taken) { @points.source_kind :forno_log }
    assert_refused(:point_taken) { points_for("rolls").source_kind :forno_log }
  end

  test "registers the export kind with a builder of its own" do
    @points.export_kind :prateleira, label: "batches.exports.prateleira", build: "Batches::ShelfExport"

    kind = @registry.entries(:export_kind).sole
    assert_equal [ "batches", "batches.exports.prateleira", "Batches::ShelfExport" ],
      [ kind.extension, kind.attributes[:label], kind.attributes[:build] ]

    assert_refused(:point_invalid) { @points.export_kind :bolo, label: "batches.exports.prateleira", build: "Exports::Builder" }
    assert_refused(:point_invalid) { @points.export_kind :bolo, label: "batches.exports.prateleira", build: "Task" }

    assert_refused(:point_taken) { @points.export_kind :prateleira, label: "batches.exports.prateleira", build: "Batches::ShelfExport" }
    assert_refused(:point_taken) { points_for("rolls").export_kind :prateleira, label: "rolls.exports.prateleira", build: "Rolls::Export" }
  end

  test "registers a routine of the round and an on-demand one, and never lets an engine register a door" do
    rolls = points_for("rolls", manifest: { "routines" => [ { "name" => "sovar", "in" => "auto_sync" } ] })
    rolls.routine :sovar, with: "Rolls::Knead", command: "rolls.sovar"

    on_demand = points_for("massas", manifest: { "routines" => [ { "name" => "descansar" } ] })
    on_demand.routine :descansar, with: "Massas::Rest", command: "massas.descansar"

    assert_equal [ [ "Rolls::Knead", "rolls.sovar" ], [ "Massas::Rest", "massas.descansar" ] ],
      @registry.entries(:routine).map { it.attributes.values_at(:with, :command) }
    assert_refused(:point_invalid) { rolls.routine :peneirar, with: "Rolls::Sift", command: "rolls.peneirar" }

    assert_refused(:point_invalid) { @points.door :batch_board, via: "agent", tools: %w[ board_post ] }
    assert_empty @registry.entries(:door)
  end

  private
    def points_for(name, manifest: {}, root: nil)
      manifest = { "name" => name, "version" => "1.0.0", "requires_brain" => ">=3.0 <4" }.merge(manifest.stringify_keys)
      Brain::Extensions::Points.new(@registry, @registry.add(Brain::Extensions::Manifest.parse(manifest)), root:)
    end

    def assert_refused(reason, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_equal reason, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end
end
