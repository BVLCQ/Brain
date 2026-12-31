require "test_helper"

# Documentos' lists (E-16, E-17; the owner's pick B of `documentos`): the inbox and every original, the newest first,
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
    rows = Original::Listing.new.all

    assert_equal %w[ SRC-0904 SRC-0905 SRC-0901 SRC-0903 SRC-0902 ], rows.map(&:code)
    assert_equal 1, rows.count { it.code == "SRC-0901" }
    obra = rows.find { it.code == "SRC-0901" }
    assert_equal [ "Reunião da obra", "meetings", Date.new(2026, 12, 10), "processed", 2, [ "PROJ-91" ] ],
      [ obra.title, obra.kind, obra.date, obra.status, obra.people, obra.projects ]
    assert_equal "slack-forno-e-farinha.md", rows.first.title
  end

  test "keeps every original to the newest by the date the row shows, and counts them all" do
    listing = Original::Listing.new(limit: 3)

    assert_equal %w[ SRC-0904 SRC-0905 SRC-0901 ], listing.all.map(&:code)
    assert_equal 5, listing.total

    Original.find_by!(code: "SRC-0902").artifact.update!(occurred_on: Date.new(2026, 12, 15))
    assert_equal %w[ SRC-0902 ], Original::Listing.new(limit: 1).all.map(&:code), "the summary's day, not the arrival"

    documents = Original::Listing.new(kind: "documents", limit: 1)
    assert_equal [ 1, 3 ], [ documents.all.size, documents.total ]
  end

  # Many arrive on one day, and what arrived after can have the lower code (P10-04).
  test "keeps the same newest whatever the limit, with several on a day" do
    at = Time.utc(2026, 12, 21, 2, 30) # still the 20th in the owner's zone
    9.times do |number|
      original = travel_to(at + ((number * 5) % 9).hours) { capture("nota #{number}", filename: "nota-#{number}.md") }
      Artifact.create!(original:, kind: "documento", title: "Nota #{number}", occurred_on: (Date.new(2026, 12, 19 + (number % 3)) if number.odd?)) if number > 3
    end
    all = shown(Original.count)

    assert_equal all.sort_by { |date, code| [ -date.jd, -code.delete("^0-9").to_i ] }, all
    (1..all.size).each { |limit| assert_equal all.first(limit), shown(limit), "the newest #{limit}" }
  end

  test "reads no more rows of every original when there are more of them" do
    listing = -> { rows_in { Original::Listing.new(limit: 2).all } }
    arrive = ->(numbers) {
      numbers.each do |number|
        original = travel_to(Time.utc(2026, 1, 1) + number.days) { capture("nota #{number}", filename: "nota-#{number}.md") }
        Artifact.create!(original:, kind: "documento", title: "Nota #{number}", occurred_on: Date.new(2026, 1, 1) + number) if number.even?
      end
    }
    arrive.(0..5)
    before = listing.call
    arrive.(6..24)

    assert_equal before, listing.call
  end

  test "counts the decisions, tasks and questions that name an original as their source" do
    decisions(:forno_misto).update!(source: "SRC-0901")
    tasks(:orcamento_forno).update!(source: "SRC-0901")
    questions(:empreiteiro).update!(source: "SRC-0903")

    facts = Original::Listing.new.all.to_h { [ it.code, it.facts ] }

    assert_equal({ "SRC-0901" => 2, "SRC-0903" => 1, "SRC-0902" => 0 }, facts.slice("SRC-0901", "SRC-0903", "SRC-0902"))
  end

  test "filters by a kind it knows, and lists the kinds there are in their own order" do
    assert_equal %w[ SRC-0905 SRC-0903 SRC-0902 ], Original::Listing.new(kind: "documents").all.map(&:code)
    assert_equal 5, Original::Listing.new(kind: "planilhas").all.size
    assert_nil Original::Listing.new(kind: "planilhas").kind
    assert_equal %w[ slack meetings documents ], Original::Listing.new.kinds
  end

  test "marks the original whose file left its folder, and the one whose file runs" do
    File.delete(Original::InFolder.new(originals(:manual_forno)).path)
    script = capture("#!/bin/sh\necho oi\n", filename: "instalar.command")
    rows = Original::Listing.new.all.index_by(&:code)

    assert_equal [ "SRC-0905" ], rows.values.select(&:missing?).map(&:code)
    assert_equal :executable, rows.fetch(script.code).refusal
    assert_nil rows.fetch("SRC-0901").refusal
  end

  private
    def shown(limit) = Original::Listing.new(limit:).all.map { [ it.date, it.code ] }

    def capture(content, filename:, **options)
      acting_as(:owner) { Original.capture(io: StringIO.new(content), filename:, **options) }
    end
end
