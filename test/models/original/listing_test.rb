require "test_helper"

# Documentos' lists (E-16, E-17; the owner's pick B of `documentos`): the inbox and any originals, the newest first,
# one row per document with its summary's title (L-05), how many facts came out of it and whether its file is still in
# its folder.
class Original::ListingTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "counts the inbox and every original" do
    assert_equal({ inbox: 2, all: 5 }, Original::Listing.new.counts)
  end

  test "lists the inbox, the newest first, with where each original stands" do
    video = capture("bytes do áudio", filename: "recado-heitor.m4a")
    read = capture("Orçamento da exaustão", filename: "orcamento.pdf", extracted_text: "Total: R$ 18.400,00")
    acting_as(:agent) { Artifact.write(original: originals(:slack_forno), kind: "conector", title: "Massa madre", prov: "observado", source: "SRC-0904") }

    rows = Original::Listing.new.inbox

    assert_equal [ "SRC-0904", read.code, video.code, "SRC-0905" ], rows.map(&:code), "by day, then the newest code"
    assert_equal({ video.code => :transcription, read.code => :extracted, "SRC-0904" => :summarized, "SRC-0905" => :awaiting },
      rows.to_h { [ it.code, it.state ] })
    assert_equal "Massa madre", rows.find { it.code == "SRC-0904" }.title
  end

  test "lists every original, the newest first, one row per document (L-05)" do
    rows = every_row

    assert_equal %w[ SRC-0904 SRC-0905 SRC-0901 SRC-0903 SRC-0902 ], rows.map(&:code)
    assert_equal 1, rows.count { it.code == "SRC-0901" }
    obra = rows.find { it.code == "SRC-0901" }
    assert_equal [ "Reunião da obra", "meetings", Date.new(2026, 12, 10), "processed", %w[ Caio-demo Marina-demo ], [ "PROJ-91" ] ],
      [ obra.title, obra.kind, obra.date, obra.status, obra.people, obra.projects ]
    assert_equal "slack-forno-e-farinha.md", rows.first.title
  end

  test "counts the decisions, tasks and questions that name an original as their source" do
    decisions(:forno_misto).update!(source: "SRC-0901")
    tasks(:orcamento_forno).update!(source: "SRC-0901")
    questions(:empreiteiro).update!(source: "SRC-0903")

    facts = every_row.to_h { [ it.code, it.facts ] }

    assert_equal({ "SRC-0901" => 2, "SRC-0903" => 1, "SRC-0902" => 0 }, facts.slice("SRC-0901", "SRC-0903", "SRC-0902"))
  end

  test "marks the original whose file left its folder, and the one whose file runs" do
    File.delete(Original::InFolder.new(originals(:manual_forno)).path)
    script = capture("#!/bin/sh\necho oi\n", filename: "instalar.command")
    rows = every_row.index_by(&:code)

    assert_equal [ "SRC-0905" ], rows.values.select(&:missing?).map(&:code)
    assert_equal :executable, rows.fetch(script.code).refusal
    assert_nil rows.fetch("SRC-0901").refusal
  end

  private
    def every_row = Original::Listing.new.of(Original.ids)

    def capture(content, filename:, **options)
      acting_as(:owner) { Original.capture(io: StringIO.new(content), filename:, **options) }
    end
end
