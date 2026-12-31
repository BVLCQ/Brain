require "test_helper"

# Originals (C-02, ADR-0006): the file as it came in, on the Disk service, deduplicated by sha256 (E-16) and never
# replaced; the inbox status with its inverse (Brain 2's `raw archive`, spec/07 §2).
class OriginalTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "captures a file as an inbox original with its code, kind, capture time and sha256" do
    original = acting_as(:owner) { capture("Ata da reunião com o Caio-demo", filename: "ata-da-obra.vtt") }

    assert_equal [ "SRC-0001", "meetings", "inbox" ], [ original.code, original.kind, original.status ]
    assert_equal Time.utc(2026, 12, 14, 15), original.captured_at
    assert_equal Digest::SHA256.hexdigest("Ata da reunião com o Caio-demo"), original.sha256
    assert_equal "Ata da reunião com o Caio-demo", original.file.download.force_encoding("UTF-8")
    assert_equal "ata-da-obra.vtt", original.file.filename.to_s

    event = original.events.sole
    assert_equal [ "original_captured", "SRC-0001", "doc" ], [ event.action, event.code, event.prov ]
    assert_equal({ "kind" => "meetings", "sha256" => original.sha256, "filename" => "ata-da-obra.vtt", "memory_bank" => "memory" },
      event.particulars.slice("kind", "sha256", "filename", "memory_bank"))
  end

  test "keeps the capture time and the kind it is given" do
    original = acting_as(:owner) do
      capture("Cardápio de verão", filename: "cardapio.txt", kind: "notes", captured_at: Time.utc(2026, 11, 2, 12))
    end

    assert_equal [ "notes", Time.utc(2026, 11, 2, 12) ], [ original.kind, original.captured_at ]
  end

  test "refuses a kind it does not know, and writes nothing" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { capture("x", filename: "x.md", kind: "fotos") } }

    assert_equal "original_captured: tipo inválido: fotos (use slack, meetings, documents, videos, artifacts, notes, " \
      "images, connectors, github, misc)", error.message
    assert_equal "kind", error.details[:field]
    assert_not Original.exists?(sha256: Digest::SHA256.hexdigest("x"))
  end

  test "stores the file on the Disk service" do
    original = acting_as(:owner) { capture("Lista de compras da semana", filename: "compras.md") }

    assert_kind_of ActiveStorage::Service::DiskService, original.file.service
    assert ActiveStorage::Blob.service.exist?(original.file.key)
  end

  # E-16, ADR-0006 §3: re-ingesting the same bytes finds the original that has them.
  test "links the same bytes to the original that already has them" do
    first = acting_as(:owner) { capture("Orçamento do forno novo", filename: "orcamento.pdf") }

    assert_no_difference [ -> { Original.count }, -> { Event.count }, -> { ActiveStorage::Blob.count } ] do
      again = acting_as(:agent) { capture("Orçamento do forno novo", filename: "copia-do-orcamento.md", kind: "misc") }

      assert_equal first, again
      assert_not again.previously_new_record?
    end
    assert_equal "documents", first.reload.kind
  end

  test "finds the bakery's originals by their bytes" do
    bytes = file_fixture("manual-do-forno.md").read

    assert_no_difference -> { Original.count } do
      assert_equal originals(:manual_forno), acting_as(:owner) { capture(bytes, filename: "outro-nome.md") }
    end
  end

  test "refuses a second original with the same sha256 in the database too" do
    original = originals(:planta_reforma)

    assert_raises(ActiveRecord::RecordNotUnique) do
      Original.new(kind: "documents", captured_at: Time.current, sha256: original.sha256).save!(validate: false)
    end
  end

  # ADR-0006 §3: an original is never modified.
  test "never replaces, detaches or purges its file" do
    original = originals(:planta_reforma)
    blob = original.file.blob
    other = { io: StringIO.new("outra planta"), filename: "outra.md" }

    assert_raises(Brain::Error::Validation) { original.file.attach(other) }
    assert_raises(ActiveRecord::RecordInvalid) { original.update!(file: other) }
    assert_raises(Brain::Error::Validation) { original.reload.file.detach }
    assert_raises(Brain::Error::Validation) { original.reload.file.purge }
    assert_raises(Brain::Error::Validation) { original.reload.file.purge_later }

    original.reload
    assert_equal blob, original.file.blob
    assert_equal file_fixture("planta-da-reforma.md").read, original.file.download.force_encoding("UTF-8")
  end

  test "never rewrites its sha256, key or content hash" do
    original = originals(:slack_forno)

    assert_raises(ActiveRecord::ReadonlyAttributeError) { original.sha256 = Digest::SHA256.hexdigest("outro") }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { original.key = "slack-outro" }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { original.content_hash = "0" * 64 }
  end

  test "needs its file" do
    original = Original.new(kind: "documents", captured_at: Time.current, sha256: "0" * 64)

    assert_not original.valid?
    assert original.errors.added?(:file, :blank)
  end

  test "discards an inbox original with a reason" do
    original = originals(:slack_forno)
    acting_as(:owner) { original.discard(reason: "conversa repetida do canal") }

    assert original.discarded?
    assert_equal [ "descartado", "conversa repetida do canal" ], [ original.status, original.discard_reason ]
    assert_equal({ "reason" => "conversa repetida do canal" }, original.events.sole.particulars)
  end

  test "refuses to discard without a reason" do
    [ nil, "", " \u2028 \u0085 " ].each do |reason|
      error = assert_raises(Brain::Error::Validation, reason.inspect) { acting_as(:owner) { originals(:slack_forno).discard(reason:) } }

      assert_equal "original_discarded: motivo obrigatório", error.message
      assert_equal "reason", error.details[:field]
    end
    assert originals(:slack_forno).reload.inbox?
  end

  test "refuses a discarded original without a reason in the database too" do
    assert_raises(ActiveRecord::StatementInvalid) do
      originals(:slack_forno).update_columns(status: "descartado", discard_reason: nil)
    end
  end

  test "discards only from the inbox" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { originals(:planta_reforma).discard(reason: "x") } }

    assert_equal "original_discarded: SRC-0902 não está na caixa de entrada (processed)", error.message
  end

  test "marks an original processed once it has its artifact" do
    original = originals(:manual_forno)

    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { original.process(**provenance_of(:agent)) } }
    assert_equal "original_processed: SRC-0905 não tem artefato — escreva o artefato ou descarte o original com um motivo",
      error.message

    acting_as(:agent) do
      Artifact.write(original:, kind: "documento", title: "Manual do forno", **provenance_of(:agent))
      original.process(**provenance_of(:agent))
    end

    assert original.processed?
    assert_equal "original_processed", original.events.last.action
  end

  test "returns a processed or discarded original to the inbox" do
    processed = originals(:reuniao_obra)
    discarded = originals(:slack_forno)

    acting_as(:owner) do
      discarded.discard(reason: "repetida")
      processed.return_to_inbox
      discarded.return_to_inbox
    end

    assert processed.inbox?
    assert_equal [ "inbox", nil ], [ discarded.status, discarded.discard_reason ]
    assert_equal({ "before" => { "status" => "processed" } }, processed.events.sole.particulars)
    assert_equal({ "before" => { "status" => "descartado", "reason" => "repetida" } }, discarded.events.last.particulars)
  end

  test "refuses to return an original that is already in the inbox" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { originals(:slack_forno).return_to_inbox } }

    assert_equal "original_returned: SRC-0904 já está na caixa de entrada", error.message
  end

  test "lists the inbox originals still waiting for their artifact" do
    assert_equal [ originals(:slack_forno), originals(:manual_forno) ], Original.awaiting_artifact.order(:code).to_a
  end

  # spec/07 §2: the agent discards with a reason, at night too; every voice is recorded as it spoke.
  test "discards and returns under every presence" do
    PRESENCE_CASES.each_key do |who|
      original = acting_as(:owner) { capture("Recado #{who} sobre a farinha", filename: "recado-#{who}.md") }

      acting_as(who) do
        original.discard(reason: "fora do escopo", **provenance_of(who))
        original.return_to_inbox(**provenance_of(who))
      end

      assert_equal PRESENCE_CASES[who][:presence], original.events.last.presence, who
      assert original.inbox?, who
    end
  end

  test "refuses an agent's discard without its provenance" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { originals(:slack_forno).discard(reason: "repetida") } }

    assert_match "original_discarded: proveniência obrigatória", error.message
    assert originals(:slack_forno).reload.inbox?
  end

  private
    def capture(content, filename:, **options)
      Original.capture(io: StringIO.new(content), filename:, **options)
    end
end
