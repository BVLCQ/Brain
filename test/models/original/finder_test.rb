require "test_helper"

# Finding a document (P3-17; P-26, P-31): every original by its words and by filters that add up, "ou" inside one and "e" between them,
# with the count of each option being what choosing it gives. The fixtures' day is 2026-12-14.
class Original::FinderTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  setup { travel_to Time.utc(2026, 12, 14, 15) }

  test "reaches every original, the newest first, fifty at a time" do
    fill 60

    assert_equal [ 65, 50, 15 ], finder.then { [ it.total, it.rows.size, it.left ] }
    assert_equal [ 65, 65, 0 ], finder(mostrar: "100").then { [ it.total, it.rows.size, it.left ] }
    all = finder(mostrar: "100").rows.map { [ it.date, it.code.delete("^0-9").to_i ] }
    assert_equal all.sort.reverse, all
    assert_equal all.first(50), finder.rows.map { [ it.date, it.code.delete("^0-9").to_i ] }
  end

  test "finds a document by its title, its file, its code, its people, its projects and its kind, with or without accents" do
    { "REUNIAO obra" => %w[ SRC-0901 ], "reuniao-da-obra.md" => %w[ SRC-0901 ], "src-0902" => %w[ SRC-0902 ], "SRC-902" => %w[ SRC-0902 ],
      "caio-demo" => %w[ SRC-0901 ], "marina-demo" => %w[ SRC-0901 SRC-0903 ], "proj-92" => %w[ SRC-0903 ], "Reuniões" => %w[ SRC-0901 ],
      "eceita" => %w[ SRC-0903 ], "natal marina-demo" => %w[ SRC-0903 ], "natal caio-demo" => [] }.each do |words, codes|
      assert_equal codes, codes_of(q: words), words
    end

    assert_equal codes_of(projeto: "PROJ-91"), codes_of(q: projects(:reforma).title), "the project's title"
    assert_equal codes_of(pessoa: "marina-demo"), codes_of(q: "mari-demo"), "another name she answers to"
  end

  test "does not look inside the text, as the pick says" do
    assert_empty codes_of(q: "mármore")
  end

  test "takes a code for that record's before it takes it for a piece of another's" do
    write_about(originals(:slack_forno), projects: [ "PROJ-92" ], title: "Sobre o PROJ-920")

    assert_equal %w[ SRC-0903 SRC-0904 ].sort, codes_of(q: "proj-92").sort
    assert_equal %w[ SRC-0904 ], codes_of(q: "proj-920")
    assert_equal 5, codes_of(q: "src-09").size, "half a code, as he types it"
  end

  test "reads words with signs, lines and bytes of any kind" do
    odd = capture("a", filename: "nota\u2028do\u0085forno\u2029a\u200Bzul \u001E 100%_.md")
    name = "caf\xE9 forno a\u200Bzul 100%_.md"
    ActiveStorage::Blob.where(id: odd.file.blob_id).update_all("filename = CAST(X'#{name.unpack1("H*")}' AS TEXT)")

    assert_equal [ odd.code ], codes_of(q: "forno azul")
    assert_equal [ odd.code ], codes_of(q: "100%_")
    assert_equal [ odd.code ], codes_of(q: "az\u200Bul\u2028FORNO")
    assert_equal codes_of(q: "forno azul"), codes_of(q: "forno · — azul"), "a sign alone asks for nothing"
    assert_empty codes_of(q: "§")
    assert_equal 6, codes_of(q: "\u0000 \u200B").size
  end

  test "leaves out the signs that writing puts around a word, and keeps those that are part of it" do
    signed = write_about(originals(:slack_forno), title: "Preços (obra), 50% do total: C++")

    assert_equal %w[ SRC-0901 SRC-0904 ], codes_of(q: "obra").sort
    [ "(obra)", "obra,", "“obra”", "\"Obra\".", "obra?!", "[obra];" ].each { assert_equal codes_of(q: "obra"), codes_of(q: it), it }
    assert_equal %w[ SRC-0901 ], codes_of(q: "obra, caio-demo")
    assert_equal %w[ SRC-0902 ], codes_of(q: "(src-0902)")
    assert_equal [ signed.code ], codes_of(q: "50%")
    assert_equal [ signed.code ], codes_of(q: "c++,")
    assert_empty codes_of(q: "51%")
    assert_empty codes_of(q: "obra,caio-demo"), "a sign in the middle is part of what he typed"
  end

  test "knows a month by its name, until a period is chosen" do
    [ "dezembro", "Março", "marco", "ata, dezembro." ].each { assert_predicate finder(q: it), :month_typed?, it }
    [ "", "dez", "obra", "dezembros" ].each { assert_not finder(q: it).month_typed?, it }
    assert_not finder(q: "dezembro", periodo: "2026-12").month_typed?
  end

  # A person twice is refused as the summary is written.
  test "counts once a project that one document names twice" do
    original = write_about(originals(:slack_forno), title: "Duas vezes", projects: %w[ PROJ-91 P91 PROJ-91 ], people: %w[ caio-demo ])

    assert_operator original.artifact.project_codes.size, :>, 1
    assert_equal finder(projeto: "PROJ-91").total, finder(abre: "projeto").options.find { it.value == "PROJ-91" }.count
    assert_equal [ "PROJ-91" ], finder(q: original.code).rows.sole.projects
    assert_equal [ [ :project, "PROJ-91" ], [ :person, "caio-demo" ] ], Original::Reading.new(original.code).places.drop(2).map { [ it.filter, it.value ] }
  end

  test "keeps each original's words apart when a name has the mark that stands between them" do
    first = capture("a", filename: "um\u001Edois.md")
    second = capture("b", filename: "tres.md")

    assert_equal [ [ first.code ], [ second.code ] ], [ codes_of(q: "dois"), codes_of(q: "tres") ]
  end

  test "adds the filters up: any of what is chosen in one, and every one of them" do
    assert_equal %w[ SRC-0905 SRC-0903 SRC-0902 ], codes_of(tipo: "documents")
    assert_equal %w[ SRC-0905 SRC-0901 SRC-0903 SRC-0902 ], codes_of(tipo: "documents,meetings")
    assert_equal %w[ SRC-0901 SRC-0903 ], codes_of(tipo: "documents,meetings", pessoa: "marina-demo")
    assert_equal %w[ SRC-0903 ], codes_of(tipo: "documents,meetings", pessoa: "marina-demo", projeto: "PROJ-92")
    assert_equal %w[ SRC-0901 SRC-0903 ], codes_of(pessoa: "marina-demo,caio-demo"), "one of two people is one row"
    assert_equal %w[ SRC-0901 ], codes_of(pessoa: "marina-demo", q: "obra")
  end

  test "finds those of nobody and of no project, the ones the agent has not read among them" do
    assert_equal %w[ SRC-0904 SRC-0905 SRC-0902 ], codes_of(pessoa: "_sem")
    assert_equal %w[ SRC-0904 SRC-0905 ], codes_of(projeto: "_sem")
    assert_equal %w[ SRC-0904 SRC-0905 SRC-0903 ], codes_of(projeto: "_sem,PROJ-92")
  end

  test "finds by the day the row shows: the summary's, or else the day it arrived in the owner's zone" do
    late = travel_to(Time.utc(2026, 12, 1, 2)) { capture("noite", filename: "noite.md") }
    ahead = write_about(capture("agenda", filename: "agenda.md"), occurred_on: Date.new(2027, 1, 5), title: "Agenda")
    old = write_about(capture("antigo", filename: "antigo.md"), occurred_on: Date.new(2025, 3, 2), title: "Antigo")

    assert_equal [ late.code ], codes_of(periodo: "2026-11"), "still the 30th for him"
    assert_equal [ ahead.code ], codes_of(periodo: "2027")
    assert_equal [ old.code ], codes_of(periodo: "2025-03")
    assert_equal 6, codes_of(periodo: "30").size
    assert_not_includes codes_of(periodo: "90"), ahead.code, "the last days end today"

    edge = write_about(capture("beira", filename: "beira.md"), occurred_on: Date.new(2026, 11, 14), title: "Beira")
    assert_includes codes_of(periodo: "30"), edge.code
    edge.artifact.update!(occurred_on: Date.new(2026, 11, 13))
    assert_not_includes codes_of(periodo: "30"), edge.code
  end

  test "shows the discarded ones, which say so" do
    acting_as(:owner) { originals(:manual_forno).discard(reason: "Enviei por engano") }

    assert_equal "descartado", finder(q: "manual").rows.sole.status
  end

  test "counts in each option what choosing it gives" do
    fill 30
    Original::Finder::Choice::PARAMS.each do |filter, name|
      [ {}, { q: "nota" }, { tipo: "documents" }, { pessoa: "marina-demo", periodo: "2026" }, { q: "o", projeto: "_sem", tipo: "meetings,documents" } ].each do |chosen|
        others = chosen.except(name)
        finder(**chosen, abre: name.to_s).options.each do |option|
          assert_equal finder(**others, name => option.value).total, option.count, "#{name} #{option.value} with #{chosen}"
        end
      end
    end
  end

  test "keeps in sight what is chosen and has nothing, and offers the months of the year he chose" do
    options = finder(abre: "tipo", tipo: "images", q: "obra").options
    assert_equal [ [ "slack", 0, false ], [ "meetings", 1, false ], [ "documents", 0, false ], [ "images", 0, true ] ], options.map { [ it.value, it.count, it.picked ] }

    assert_equal %w[ 30 90 2026 ], finder(abre: "periodo").options.map(&:value)
    assert_equal %w[ 30 90 2026 2026-12 ], finder(abre: "periodo", periodo: "2026").options.map(&:value)
    assert_equal %w[ 2026 2019 2019-04 ], finder(abre: "periodo", periodo: "2019-04").options.map(&:value).drop(2)
    assert_equal [ "Últimos 30 dias", "Últimos 90 dias", "2026", "Dezembro de 2026" ], finder(abre: "periodo", periodo: "2026-12").options.map(&:name)
  end

  test "offers who has more documents first, and nobody last" do
    assert_equal [ [ "marina-demo", 2 ], [ "caio-demo", 1 ], [ "_sem", 3 ] ], finder(abre: "pessoa").options.map { [ it.value, it.count ] }
    assert_equal [ "PROJ-91", "PROJ-92", "_sem" ], finder(abre: "projeto").options.map(&:value)
  end

  test "opens the address of somebody who was merged on who he is in now" do
    acting_as(:owner) { people(:caio_demo).merge(into: "marina-demo") }

    assert_equal %w[ SRC-0901 SRC-0903 ], codes_of(pessoa: "caio-demo")
    assert_equal [ "marina-demo" ], finder(pessoa: "caio-demo,marina-demo").choice[:person]
  end

  test "finds by a project that left the plan, which its documents still name" do
    Artifact.where(id: artifacts(:receitas).id).update_all(project_codes: [ "PROJ-77" ], deliverable_code: nil)

    assert_equal %w[ SRC-0903 ], codes_of(projeto: "PROJ-77")
    assert_equal "PROJ-77", finder(abre: "projeto").options.find { it.value == "PROJ-77" }.name
  end

  test "takes no filter from what Brain does not know" do
    { tipo: "planilhas", pessoa: "ninguem-demo", projeto: "PROJ-4000,forno", periodo: "2026-13", abre: "nada", mostrar: "-3" }.each do |name, value|
      assert_equal 5, finder(name => value).total, name
    end
    assert_empty finder(tipo: "planilhas").picked
  end

  test "asks the database the same number of times whatever there is and whatever is asked" do
    asked = -> { queries_in { finder(q: "a", tipo: "documents,slack,misc", pessoa: "marina-demo,_sem", projeto: "PROJ-91,_sem", periodo: "2026", abre: "pessoa").load } }
    fill 6
    before = asked.call
    fill 40, from: 6

    assert_equal before, asked.call
    assert_operator before, :<=, 20
  end

  private
    def finder(**params) = Original::Finder.new(params)

    def codes_of(**params) = finder(**params, mostrar: "500").rows.map(&:code)

    def capture(content, filename:, **options)
      acting_as(:owner) { Original.capture(io: StringIO.new(content), filename:, **options) }
    end

    def write_about(original, **facts)
      acting_as(:agent) { Artifact.write(original:, kind: "nota", prov: "observado", source: original.code, **facts) }
      original.reload
    end

    # Some on the same day, some with no summary, some of two people.
    def fill(count, from: 0)
      (from...from + count).each do |number|
        original = travel_to(Time.utc(2026, 12, 13, 15) - (number / 3).days) { capture("nota #{number}", filename: "nota-#{number}.md", kind: %w[ notes meetings documents ][number % 3]) }
        next if number % 4 == 0

        write_about(original, title: "Nota #{number}", occurred_on: Date.new(2026, 12, 13) - (number / 2), projects: [ "PROJ-91", "PROJ-92" ].first(number % 3),
          people: %w[ marina-demo heitor-demo ].first(number % 3))
      end
    end
end
