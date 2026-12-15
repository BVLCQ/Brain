require "test_helper"

# The kind from the file's name (Brain 2's rawsort.classify, test_rawsort_prefix.py) and the memory routing it decides
# (H-04, spec/05 §2).
class Original::ClassifiableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "maps every snapshot prefix to its kind, in any case" do
    {
      "slack" => "slack", "jira" => "connectors", "gmail" => "connectors", "gcal" => "connectors", "drive" => "connectors",
      "databricks" => "connectors", "github" => "github", "granola" => "meetings"
    }.each do |prefix, kind|
      assert_equal kind, Original::Classifiable::SNAPSHOT_PREFIXES[prefix], prefix
      assert_equal kind, Original.classify("#{prefix}-time.md"), prefix
      assert_equal kind, Original.classify("#{prefix.upcase}-time.md"), prefix
    end
  end

  test "takes every kind's name as a prefix too" do
    Original::KINDS.each do |kind|
      assert_equal kind, Original::Classifiable::SNAPSHOT_PREFIXES[kind]
      assert_equal kind, Original.classify("#{kind}-leitura.json")
    end
  end

  test "classifies by the name, then the extension" do
    {
      "loja-2026-10-09-note.md" => "notes",
      "loja-2026-10-09-note-2.md" => "notes",
      "drive-meet-reuniao-da-obra.md" => "meetings",
      "drive-meet-reuniao-da-obra.vtt" => "meetings",
      "drive-meet-pasta-gravacoes.md" => "connectors",
      "drive-meet-gravacoes-2026-10-09T1000.md" => "connectors",
      "drive-meet-video.mp4" => "connectors",
      "reuniao-da-obra.srt" => "meetings",
      "Vídeo da vitrine.MOV" => "videos",
      "audio-do-heitor.m4a" => "videos",
      "pagina-salva.html" => "artifacts",
      "foto-do-forno.HEIC" => "images",
      "planta-da-reforma.pdf" => "documents",
      "custos.xlsx" => "documents",
      "notas.md" => "documents",
      "backup.zip" => "misc",
      "sem-extensao" => "misc",
      ".escondido.md" => "misc",
      "" => "misc"
    }.each { |name, kind| assert_equal kind, Original.classify(name), name.inspect }
  end

  # H-04: conversations always go to memory; only a document marked as reference goes to knowledge.
  test "routes conversations to memory and reference documents to knowledge" do
    assert_equal "memory", originals(:reuniao_obra).memory_bank
    assert_equal "memory", originals(:slack_forno).memory_bank
    assert_equal "memory", originals(:planta_reforma).memory_bank
    assert_equal "knowledge", originals(:manual_forno).memory_bank
  end

  test "marks only documents as reference" do
    (Original::KINDS - %w[ documents ]).each do |kind|
      original = originals(:manual_forno).dup.tap { it.kind = kind }

      assert_not original.valid?, kind
      assert original.errors.added?(:reference, :documents_only), kind
    end
  end

  test "captures a reference document for the knowledge bank" do
    original = acting_as(:owner) do
      Original.capture(io: StringIO.new("Guia de fermentação natural"), filename: "guia.pdf", reference: true)
    end

    assert_equal [ "documents", true, "knowledge" ], [ original.kind, original.reference?, original.memory_bank ]
    assert_equal "knowledge", original.events.sole.particulars["memory_bank"]
  end

  # Brain 2's `raw archive --type`: reading the content may show another kind than the name did.
  test "reclassifies an original, and routes it again" do
    original = originals(:planta_reforma)
    acting_as(:owner) { original.reclassify(reference: true) }

    assert_equal "knowledge", original.memory_bank
    assert_equal({ "before" => { "kind" => "documents", "reference" => false }, "after" => { "kind" => "documents", "reference" => true } },
      original.events.sole.particulars)

    acting_as(:owner) { original.reclassify(kind: "meetings", reference: false) }
    assert_equal [ "meetings", "memory" ], [ original.kind, original.memory_bank ]
  end

  test "records nothing when the reclassification changes nothing" do
    assert_no_difference -> { Event.count } do
      acting_as(:owner) { originals(:planta_reforma).reclassify(kind: "documents") }
    end
  end

  test "refuses an unknown kind or a reference conversation on reclassifying" do
    original = originals(:reuniao_obra)

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { original.reclassify(kind: "audio") } }
    assert_match "original_reclassified: tipo inválido: audio", error.message

    assert_raises(ActiveRecord::RecordInvalid) { acting_as(:owner) { original.reclassify(reference: true) } }
    assert_equal [ "meetings", false ], original.reload.then { [ it.kind, it.reference ] }
  end
end
