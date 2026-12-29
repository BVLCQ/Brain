require "test_helper"

# What one opportunity's one-pager is as a door hands it over, and what an agent's answer says of it (P6-06c, Doors::OnePager).
class Doors::OnePagerTest < ActiveSupport::TestCase
  ROOT = "pasta-das-oportunidades-demo"
  FOLDER = "pasta-da-encomenda-demo"
  ID = "documento-da-encomenda-demo"
  MAKE = { "kind" => "one_pager", "act" => "make", "agent" => "claude-code", "root" => ROOT, "folder" => FOLDER, "code" => "OPP-0091", "name" => "One-pager — OPP-0091: Encomendas",
    "title" => "OPP-0091: Encomendas", "head" => [ [ "area", "Área", "Atendimento" ] ], "body" => [ [ "problema", "Problema", "Pedidos\nse perdem" ] ], "detail" => [ [ "p", "Um caderno" ] ] }.freeze
  TEXT = "OPP-0091: Encomendas\nResumo\n\nÁrea\nAtendimento\n\nProblema\nPedidos\nse perdem\n\nDetalhamento\nUm caderno\n\n"
  TRASH = MAKE.slice("kind", "agent", "root", "folder", "code", "name").merge("act" => "trash", "doc" => ID, "seal" => Doors::OnePager.seal(TEXT)).freeze
  THERE = { "id" => ID, "name" => MAKE["name"], "parent" => FOLDER, "doc" => true, "trashed" => false, "text" => TEXT, "ranges" => %w[ brain:titulo brain:area brain:problema ], "comments" => 0, "suggestions" => false, "revision" => "r7" }.freeze
  SYNC = TRASH.except("seal").merge("act" => "sync", "rows" => [ [ "titulo", "Título", [ "OPP-0091: Encomendas" ], "OPP-0091: Encomendas" ], [ "problema", "Problema", [ "Pedidos\nse perdem" ], "Pedidos somem" ] ], "watched" => %w[ titulo ]).freeze
  MARKED = [ { "name" => "brain:titulo", "text" => "OPP-0091: Encomendas", "whole" => true, "label" => nil, "comments" => 0, "suggestions" => false },
    { "name" => "brain:problema", "text" => "Pedidos se\nperdem", "whole" => true, "label" => "Problema", "comments" => 0, "suggestions" => false } ].freeze
  SUGGEST = TRASH.except("seal").merge("act" => "suggest", "suggestion" => [ "Forno", "• às sextas" ], "watched" => [ [ "Outra coisa" ] ]).freeze
  UPGRADE = SYNC.merge("act" => "upgrade", "rows" => [ [ "titulo", "Título", [ "OPP-0091: Encomendas" ], "OPP-0091: Outra" ], [ "problema", "Problema", [ "Pedidos\nse perdem" ], "Pedidos somem" ] ], "watched" => %w[ titulo problema ],
    "body" => %w[ problema ], "adds" => [ [ "ganho", "Ganho", "2 h\npor mês", "problema" ], [ "arquivos", "Arquivos", "não consta", "ganho" ] ]).freeze
  LOOK, WRITE = "one_pager_look", "one_pager_text"

  test "hands over one act on one Doc, in the opportunity's folder, and nothing else" do
    [ MAKE, TRASH, TRASH.merge("unsettled" => true), MAKE.merge("doc" => ID, "unsure" => true, "unsettled" => true, "restored" => "27/12/2026 10:00", "imported" => "26/12/2026 09:00") ].each { assert Doors::OnePager.shaped?(it), it.inspect }

    { "another act" => { "act" => "share" }, "a name of another code" => { "name" => "One-pager — OPP-0092: Outra" }, "a name of no one-pager" => { "name" => "OPP-0091: Encomendas" }, "no folder" => { "folder" => nil },
      "the folder itself" => { "doc" => FOLDER }, "the root itself" => { "doc" => ROOT }, "more" => { "share" => "sonia-demo" }, "a yes that is no yes" => { "unsure" => "sim" }, "a doubt that is no doubt" => { "unsettled" => "sim" }, "no date" => { "restored" => "ontem" },
      "two lines of title" => { "title" => "a\nb" }, "what nobody sees" => { "title" => "a\u200Bb" }, "no title" => { "title" => "" }, "no Resumo" => { "body" => [] }, "a row short" => { "head" => [ %w[ area Área ] ] },
      "an empty cell" => { "head" => [ [ "area", "Área", "" ] ] }, "an empty line in a cell" => { "head" => [ [ "area", "Área", "a\n\nb" ] ] }, "a key twice" => { "head" => [ [ "problema", "Área", "a" ] ] },
      "the title's key" => { "head" => [ [ "titulo", "Área", "a" ] ] }, "too many columns" => { "head" => Array.new(4) { |n| [ "chave#{("a".."d").to_a[n]}", "L", "a" ] } }, "no Detalhamento" => { "detail" => [] },
      "another kind of line" => { "detail" => [ %w[ img a ] ] }, "a line that is two" => { "detail" => [ [ "p", "a\nb" ] ] }, "a character no Doc keeps" => { "detail" => [ [ "p", "a\uE000" ] ] } }.each do |what, change|
      assert_not Doors::OnePager.shaped?(MAKE.merge(change)), what
    end
    [ TRASH.except("doc"), TRASH.except("seal"), TRASH.merge("seal" => "x"), TRASH.merge("unsettled" => false), TRASH.merge("detail" => MAKE["detail"]), TRASH.merge("doc" => FOLDER) ].each { assert_not Doors::OnePager.shaped?(it), it.inspect }
  end

  test "hands over, to keep the Resumo in step, the lines Brain wrote alone, each with one text or two before and one after" do
    assert Doors::OnePager.shaped?(SYNC)
    { "no document" => { "doc" => nil }, "no line" => { "rows" => [] }, "a line of another shape" => { "rows" => [ %w[ problema Problema antes depois ] ] }, "nothing before" => { "rows" => [ [ "problema", "Problema", [], "a" ] ] },
      "three before" => { "rows" => [ [ "problema", "Problema", %w[ a b c ], "d" ] ] }, "nothing after" => { "rows" => [ [ "problema", "Problema", [ "a" ], "" ] ] }, "a title of two lines" => { "rows" => [ [ "titulo", "Título", [ "a" ], "a\nb" ] ] },
      "a line twice" => { "rows" => SYNC["rows"] + [ SYNC["rows"].first ] }, "another range" => { "rows" => [ [ "de outro", "x", [ "a" ], "b" ] ], "watched" => [] }, "one watched that is not there" => { "watched" => %w[ area ] }, "none said" => { "watched" => nil },
      "a Detalhamento" => { "detail" => MAKE["detail"] }, "a doubt" => { "unsettled" => true } }.each { |what, change| assert_not Doors::OnePager.shaped?(SYNC.merge(change)), what }

    assert_equal %w[ code doc folder ranges root ], Doors::OnePager.handed(SYNC, kind: LOOK).keys.sort
    assert_equal({ "doc" => ID, "revision" => "r7", "requests" => [ { "replaceNamedRangeContent" => { "namedRangeName" => "brain:problema", "text" => "Pedidos somem" } } ] }, Doors::OnePager.handed(SYNC.merge("revision" => "r7"), kind: "one_pager_rows"))
  end

  test "says of each line whether it is as Brain left it, and why it is not Brain's to change" do
    line = ->(change = {}, **doc) { look([ THERE.merge("marked" => [ MARKED[0], MARKED[1].merge(change) ], "unplaced" => 0, **doc.stringify_keys) ], SYNC)[:report]["docs"].sole["rows"]["problema"] }

    assert_equal 0, line.(), "spacing is the agent's to choose"
    assert_equal 1, line.({ "text" => "Pedidos somem", "comments" => 1 }), "it says what Brain has: nothing to write"
    assert_equal "edited", line.({ "text" => "Pedidos somem todo dia" })
    [ { "whole" => false }, { "label" => "Sugestão" }, { "label" => nil } ].each { assert_equal "misplaced", line.(it), it.inspect }
    assert_equal "misplaced", line.({}, marked: MARKED + [ MARKED[1] ]), "the name in two places"
    assert_equal "unmarked", line.({}, marked: [ MARKED[0] ])
    [ { "comments" => 1 }, { "suggestions" => true } ].each { assert_equal "remarked", line.(it) }
    [ { "text" => nil }, { "whole" => nil }, { "comments" => nil }, { "suggestions" => nil } ].each { assert_equal "unread", line.(it), it.inspect }
    [ 1, nil ].each { assert_equal "unread", line.({}, unplaced: it), "a comment nobody could place may be on it" }

    [ nil, "x", [ "x" ] ].each { assert_equal "falhou", look([ THERE.merge("marked" => it, "unplaced" => 0) ], SYNC)[:status] }
    assert_no_match(/Pedidos/, look([ THERE.merge("marked" => MARKED, "unplaced" => 0) ], SYNC)[:report].to_json)
  end

  test "asks for the marks of every tab, and writes only the lines that are not watched" do
    assert_match "em qualquer aba do documento", I18n.t("doors.agent_run.prompts.one_pager_rows_look", payload: "{}")
    both = SYNC.merge("revision" => "r7", "watched" => SYNC["rows"].map(&:first))
    assert_empty Doors::OnePager.handed(both, kind: "one_pager_rows")["requests"]
  end

  test "a turn may write fewer lines than he approved, never one more, nor another text" do
    learned = Doors::AgentRun::LEARNED.fetch(Doors::OnePager)
    part = ->(rest) { Doors::AgentRun.send(:with_what_was_seen, SYNC, rest, learned) }
    fewer = SYNC.merge("revision" => "r7", "watched" => SYNC["watched"] | %w[ problema ])
    assert_equal fewer, part.(fewer)

    watching = SYNC.merge("watched" => %w[ problema ])
    assert_raises(ArgumentError) { Doors::AgentRun.send(:with_what_was_seen, watching, watching.merge("revision" => "r7", "watched" => []), learned) }
    assert_raises(ArgumentError) { part.(SYNC.merge("revision" => "r7", "rows" => [ [ "problema", "Problema", [ "a" ], "outro" ] ])) }
  end

  test "hands over, to put new rows in, each with its place, and none that could land elsewhere or twice" do
    [ UPGRADE, UPGRADE.merge("sent" => true), UPGRADE.merge("adds" => [ [ "ganho", "Ganho", "2 h", nil ] ]) ].each { assert Doors::OnePager.shaped?(it), it.inspect }
    adds = ->(*rows) { { "adds" => rows } }
    { "no document" => { "doc" => nil }, "a line it would change" => { "watched" => %w[ titulo ] }, "a line with two texts" => { "rows" => [ [ "problema", "Problema", %w[ a b ], "c" ] ], "watched" => %w[ problema ] }, "no table" => { "body" => [] },
      "a table of other lines" => { "body" => %w[ problema area ] }, "a line of the table twice" => { "body" => %w[ problema problema ] }, "no row" => adds.(), "a row that is there" => adds.([ "problema", "Problema", "a", nil ]), "the title's" => adds.([ "titulo", "Título", "a", nil ]),
      "a row twice" => adds.([ "ganho", "Ganho", "a", nil ], [ "ganho", "Ganho", "a", "problema" ]), "two at one place" => adds.([ "ganho", "Ganho", "a", "problema" ], [ "arquivos", "Arquivos", "a", "problema" ]), "below none" => adds.([ "ganho", "Ganho", "a", "area" ]),
      "below one that comes after" => adds.([ "ganho", "Ganho", "a", "arquivos" ], [ "arquivos", "Arquivos", "a", "problema" ]), "no text" => adds.([ "ganho", "Ganho", "", nil ]), "no place" => adds.([ "ganho", "Ganho", "a" ]),
      "too many" => adds.(*("a".."z").each_cons(2).map { |above, key| [ "x#{key}", "L", "a", above == "a" ? nil : "x#{above}" ] }), "a yes that is no yes" => { "sent" => false } }.each do |what, change|
      assert_not Doors::OnePager.shaped?(UPGRADE.merge(change)), what
    end

    assert_equal %w[ brain:titulo brain:problema brain:ganho brain:arquivos ], Doors::OnePager.handed(UPGRADE, kind: LOOK)["ranges"]
    requests = Doors::OnePager.handed(UPGRADE.merge("revision" => "r7", "table" => 40), kind: "one_pager_rows")["requests"]
    assert_equal [ 40, 0, true ], requests.first["insertTableRow"].then { [ it[:tableCellLocation][:tableStartLocation][:index], it[:tableCellLocation][:rowIndex], it[:insertBelow] ] }
    learned = Doors::AgentRun::LEARNED.fetch(Doors::OnePager)
    assert_raises(ArgumentError) { Doors::AgentRun.send(:with_what_was_seen, UPGRADE, UPGRADE.merge("adds" => [ [ "ganho", "Ganho", "outro", nil ] ]), learned) }
  end

  test "knows nothing of new rows from a look that leaves out the rest of the document, or where a line is" do
    whole = THERE.merge("marked" => MARKED.map { it.merge("start" => 9, "row" => 5, "table" => 3, "table_end" => 40) }, "resumo" => { "comments" => 0, "suggestions" => false }, "unplaced" => 0, "suggested" => [], "struck" => [ "fim" ])
    found = look([ whole ], UPGRADE)
    doc = found[:report]["docs"].sole
    assert_equal [ "ok", true, { "titulo" => [ 3, 5, 9, 40 ], "problema" => [ 3, 5, 9, 40 ] }, "unmarked" ], [ found[:status], doc["clear"], doc["grid"], doc["rows"]["ganho"] ]
    assert_no_match(/Pedidos|fim/, found[:report].to_json)
    assert_equal false, look([ whole.merge("marked" => [ whole["marked"][0], whole["marked"][1].merge("comments" => 1) ]) ], UPGRADE)[:report]["docs"].sole["clear"]
    [ { "comments" => 1 }, { "suggestions" => true } ].each { |open| assert_equal false, look([ whole.merge("resumo" => whole["resumo"].merge(open)) ], UPGRADE)[:report]["docs"].sole["clear"], "on the name of a row" }

    [ whole.except("suggested"), whole.merge("struck" => "fim"), whole.except("unplaced"), whole.except("resumo"), whole.merge("resumo" => { "comments" => 0 }), *%w[ start row table table_end ].map { |key| whole.merge("marked" => whole["marked"].map { it.except(key) }) } ].each do |short|
      assert_equal [ "falhou", "ok" ], [ look([ short ], UPGRADE)[:status], look([ short ], SYNC)[:status] ]
    end
  end

  test "hands over a suggestion in the suggest mode's one request, at the end, and never what it looks for" do
    waiting = SUGGEST.except("suggestion")
    [ SUGGEST, SUGGEST.merge("unsure" => true, "restored" => "27/12/2026 10:00"), SUGGEST.merge("watched" => []), waiting ].each { assert Doors::OnePager.shaped?(it), it.inspect }
    { "no lines" => { "suggestion" => [] }, "a line that is two" => { "suggestion" => [ "a\nb" ] }, "a character no Doc keeps" => { "suggestion" => [ "a\uE000" ] }, "no text" => { "suggestion" => "a" }, "none said to wait" => { "watched" => nil },
      "one that waits and is empty" => { "watched" => [ [] ] }, "a doubt that is no doubt" => { "unsure" => "sim" }, "no Doc" => { "doc" => nil }, "a Detalhamento" => { "detail" => MAKE["detail"] } }.each { |what, change| assert_not Doors::OnePager.shaped?(SUGGEST.merge(change)), what }
    [ waiting.merge("watched" => []), waiting.merge("unsure" => true), waiting.merge("restored" => "27/12/2026 10:00"), SUGGEST.merge("restored" => "ontem") ].each { assert_not Doors::OnePager.shaped?(it), it.inspect }

    assert_equal %w[ code doc folder root ], Doors::OnePager.handed(SUGGEST, kind: LOOK).keys.sort
    assert_equal({ "doc" => ID, "revision" => "r7", "requests" => [ { "insertText" => { "endOfSegmentLocation" => {}, "text" => "\nForno\n• às sextas" } } ] }, Doors::OnePager.handed(SUGGEST.merge("revision" => "r7"), kind: "one_pager_suggestion"))
    assert_match 'writeControl {"writeMode": "SUGGEST", "requiredRevisionId"', I18n.t("doors.agent_run.prompts.one_pager_suggestion", payload: "{}")
    learned = Doors::AgentRun::LEARNED.fetch(Doors::OnePager)
    assert_raises(ArgumentError) { Doors::AgentRun.send(:with_what_was_seen, SUGGEST, SUGGEST.merge("revision" => "r7", "suggestion" => [ "outro" ]), learned) }
  end

  test "says of each suggestion where it is, by its digest alone, and nothing when that was not told apart" do
    seals = [ SUGGEST["suggestion"], *SUGGEST["watched"] ].map { Doors::OnePager::Suggestions.seal(it) }
    seen = ->(**doc) { look([ THERE.merge("suggested" => [], "struck" => [], **doc.stringify_keys) ], SUGGEST) }
    found = ->(**doc) { seen.(**doc)[:report]["docs"].sole }
    at = ->(**doc) { found.(**doc)["suggestions"].values_at(*seals).map { it.values_at("at", "whole") } }

    assert_equal [ [ "out", nil ] ] * 2, at.()
    assert_equal [ [ "suggested", true ], [ "out", nil ] ], at.(suggested: [ "\nForno\u000B • às  sextas\n" ])
    assert_equal [ [ "suggested", true ], [ "suggested", true ] ], at.(suggested: [ "\nForno\n• às sextas\nOutra coisa" ]), "two side by side are read as one"
    assert_equal [ [ "suggested", true ], [ "out", nil ] ], at.(suggested: [ "Forno", "• a\u0300s sextas" ]), "the way an accent is written makes no other text"
    assert_equal [ [ "text", true ], [ "text", false ] ], at.(text: "#{TEXT}Forno\n• às sextas\nOutra coisa a mais")
    assert_equal [ [ "suggested", true ], [ "suggested", false ] ], at.(text: "#{TEXT}Forno\n• às sextas\n", suggested: [ "Forno\n• às sextas", "uma Outra coisa" ])

    alone, beside = found.(suggested: [ "de antes" ])["suggested"], ->(*list) { found.(suggested: list)["suggestions"][seals.first]["rests"] }
    [ [ "de antes", "Forno\n• às sextas" ], [ "de antes\nForno\n• às sextas" ], [ "de ", "Forno\n• às sextas", "antes" ] ].each { assert_includes beside.(*it), alone }
    [ [ "de antes", "Forno\n• às sextas e mais" ], [ "de", "Forno\n• às sextas" ], [ "de antes", *[ "Forno\n• às sextas" ] * 2 ] ].each { assert_not_includes beside.(*it), alone }

    [ { suggested: nil }, { suggested: "Forno" }, { suggested: [ 1 ] }, { text: nil }, { struck: nil } ].each { assert_equal "falhou", seen.(**it)[:status], it.inspect }
    assert_no_match(/Forno|Pedidos|segredo/, seen.(suggested: [ "Forno" ], struck: [ "segredo" ]).to_json)
    { "settled" => { text: "#{TEXT}x" }, "suggested" => { suggested: [ "x" ] }, "struck" => { struck: [ "x" ] } }.each do |field, change|
      assert_equal [ field ], %w[ settled suggested struck ].select { found.(**change)[it] != found.()[it] }
    end
  end

  test "an agent that says it wrote in another document did not do what was asked" do
    assert_equal "ok", Doors::OnePager.judge({ "status" => "ok", "doc" => ID }, SUGGEST, kind: "one_pager_suggestion")[:status]
    assert_equal "falhou", Doors::OnePager.judge({ "status" => "ok", "doc" => "outro-documento-demo" }, SUGGEST, kind: "one_pager_suggestion")[:status]
  end

  test "gives each turn the tools it needs and no other" do
    listed = %w[ search_files get_file_metadata create_file trash_file read_doc update_doc share_file ].map { "mcp__claude_ai_Google__#{it}" }
    given = ->(payload, kind) { Doors::OnePager.tools(listed, payload, kind:).map { it.split("__").last }.sort }

    assert_equal %w[ get_file_metadata read_doc search_files ], given.(MAKE, LOOK)
    assert_equal %w[ create_file get_file_metadata read_doc search_files ], given.(MAKE, "one_pager")
    assert_equal %w[ get_file_metadata read_doc search_files update_doc ], given.(MAKE, WRITE)
    assert_equal %w[ get_file_metadata read_doc search_files update_doc ], given.(SYNC, "one_pager_rows")
    assert_equal %w[ get_file_metadata read_doc search_files update_doc ], given.(SUGGEST, "one_pager_suggestion")
    assert_equal %w[ get_file_metadata read_doc search_files trash_file ], given.(TRASH, "one_pager")
  end

  test "hands each turn only what it needs: the texts go in the requests alone" do
    assert_equal %w[ code doc folder root ], Doors::OnePager.handed(MAKE.merge("doc" => ID), kind: LOOK).keys.sort
    assert_equal %w[ act code folder name ], Doors::OnePager.handed(MAKE.merge("doc" => ID)).keys.sort
    assert_equal %w[ act code doc folder name revision ], Doors::OnePager.handed(TRASH.merge("revision" => "r7")).keys.sort
    assert_equal %w[ doc name requests ], Doors::OnePager.handed(MAKE.merge("doc" => ID), kind: WRITE).keys.sort
  end

  test "knows a one-pager by its name and its code, however they are written" do
    [ "One-pager — OPP-0091: x", "one pager opp 91", "ONEPAGER OPP91", "[Done] One‑Pager OPP-0091", "one_pager_OPP_0091", "One - pager OPP_91" ].each { assert Doors::OnePager.paged?(it, "OPP-0091"), it }
    [ "One-pager — OPP-0910: x", "One-pager — OPP-1091", "OPP-0091: x", "One-pager", "One-pager TOPP-0091", nil ].each { assert_not Doors::OnePager.paged?(it, "OPP-0091"), it.inspect }
    assert_equal 200, Doors::OnePager.titles_for("OPP-0091", "ã" * 500)["name"].length
    assert_nil Doors::OnePager.titles_for("OPP-0091", "\u200B")
  end

  test "takes for the same name one whose accents came apart from their letters" do
    apart, payload = THERE.merge("name" => "One-pager — OPP-0091: Pão".unicode_normalize(:nfd)), MAKE.merge("name" => "One-pager — OPP-0091: Pão")
    assert_equal "ok", Doors::OnePager.judge({ "status" => "ok", "file" => apart }, payload)[:status]
    assert look([ apart ], payload)[:report]["docs"].sole["named"]
  end

  test "keeps of a look the ids and the answers, never a name nor a text" do
    looked = look([ THERE ])
    assert_equal [ { "id" => ID, "here" => true, "trashed" => false, "paged" => true, "named" => true, "empty" => false, "same" => true, "remarks" => false, "revision" => "r7" } ], looked[:report]["docs"]
    assert_equal [ "there", ID, true, false ], Doors::OnePager.place(looked[:report], nil).to_h.values
    assert_equal "empty", Doors::OnePager.place(look([ THERE.merge("text" => "\n", "ranges" => []) ])[:report], nil).state

    assert_nil look([ THERE.merge("text" => nil) ])[:report]["docs"].sole["empty"], "a text it could not read is not said to be there"

    { "another text" => { "text" => "#{TEXT}mais" }, "no text" => { "text" => nil }, "a range short" => { "ranges" => %w[ brain:titulo ] }, "no ranges" => { "ranges" => nil } }.each do |what, change|
      place = Doors::OnePager.place(look([ THERE.merge(change) ])[:report], nil)
      assert_equal [ "there", false ], [ place.state, place.same ], what
    end
  end

  test "knows nothing from a look that leaves something out" do
    { "no answer" => nil, "a failure" => { "status" => "falhou" }, "no folder" => answer([], "folder" => nil), "another folder" => answer([], "folder" => folder("id" => ID)), "one in another root" => answer([], "folder" => folder("parent" => "outra-pasta-demo")),
      "a file" => answer([], "folder" => folder("folder" => false)), "one in the trash" => answer([], "folder" => folder("trashed" => true)), "more counted than listed" => answer([ THERE ], "found" => 2), "no count" => answer([], "found" => nil),
      "one twice" => answer([ THERE, THERE ]), "no parent said" => answer([ THERE.except("parent") ]), "no word on what it is" => answer([ THERE.except("doc") ]), "too many" => answer(Array.new(51) { THERE.merge("id" => "#{ID}#{it}") }) }.each do |what, document|
      assert_equal "falhou", Doors::OnePager.judge(document, MAKE, kind: LOOK)[:status], what
    end

    assert_equal "falhou", look([], TRASH)[:status], "it does not say where the Doc it was asked for is"
    assert_equal "ok", look([], TRASH, gone: ID)[:status]
    assert_equal "falhou", look([ THERE.merge("doc" => false) ], TRASH)[:status], "the Doc it knew is no Doc"
    assert_equal "none", Doors::OnePager.place(look([ THERE.merge("doc" => false) ])[:report], nil).state, "a file with the name is nobody's one-pager"
  end

  test "says why a Doc stays" do
    { gone: [ [], { gone: ID } ], moved: [ [ THERE.merge("parent" => ROOT) ], { found: 0 } ], renamed: [ [ THERE.merge("name" => "One-pager OPP-0091") ], {} ], edited: [ [ THERE.merge("text" => "outro") ], {} ],
      uncounted: [ [ THERE.merge("comments" => nil) ], {} ], remarked: [ [ THERE.merge("comments" => 1) ], {} ] }.each do |reason, (docs, more)|
      assert_equal reason, Doors::OnePager.staying(look(docs, TRASH, **more)[:report], ID), reason
    end
    assert_equal :remarked, Doors::OnePager.staying(look([ THERE.merge("suggestions" => true) ], TRASH)[:report], ID)
    assert_equal :uncounted, Doors::OnePager.staying(look([ THERE.merge("suggestions" => nil) ], TRASH)[:report], ID)
    assert_nil Doors::OnePager.staying(look([ THERE.merge("ranges" => []) ], TRASH)[:report], ID)
    [ nil, "", 7, "r" * 201, "r 7\n" ].each { |revision| assert_equal :edited, Doors::OnePager.staying(look([ THERE.merge("revision" => revision) ], TRASH)[:report], ID), revision.inspect }
    assert_equal :gone, Doors::OnePager.staying(look([ THERE.merge("trashed" => true) ], TRASH, found: 0)[:report], ID)
  end

  test "records as created only what is new, by its name, in its folder" do
    made = ->(file, known: []) { Doors::OnePager.judge({ "status" => "ok", "file" => file }, MAKE, known: ->(ids) { ids & known }) }

    assert_equal [ [ ID ], "r7" ], made.(THERE)[:report].values_at("written", "revision")
    assert_equal [ "ok", nil ], made.(THERE.except("revision")).then { [ it[:status], it[:report]["revision"] ] }
    [ made.(THERE, known: [ ID ]), made.(THERE.merge("name" => "One-pager")), made.(THERE.merge("parent" => ROOT)), made.(THERE.merge("id" => FOLDER)), made.(THERE.merge("trashed" => true)), made.(THERE.merge("doc" => false)), made.(nil) ].each do |answer|
      assert_equal [ "falhou", nil ], [ answer[:status], answer[:report]["written"] ]
    end
    assert_equal "falhou", Doors::OnePager.judge({ "status" => "ok", "trashed" => FOLDER }, TRASH)[:status]
    assert_equal "falhou", Doors::OnePager.judge({ "status" => "ok", "doc" => FOLDER }, MAKE.merge("doc" => ID), kind: WRITE)[:status]
    assert_equal({ "status" => "ok", "filled" => ID }, Doors::OnePager.judge({ "status" => "ok", "doc" => ID }, MAKE.merge("doc" => ID), kind: WRITE)[:report])
  end

  test "is read whole before his yes, each value of his in quotation marks among Brain's words" do
    sheet = Doors::OnePager.sheet(MAKE.merge("doc" => ID, "unsure" => true, "restored" => "99/99/2026 10:00"))

    assert_includes sheet.lines.map(&:to_s).first, "“#{MAKE["name"]}”"
    assert_match "cópia de “99/99/2026 10:00”", sheet.lines.map(&:to_s).join("\n")
    assert_equal [ "OPP-0091: Encomendas", "", "Resumo", "Área: Atendimento", "Problema: Pedidos", "se perdem", "", "Detalhamento", "Um caderno" ], sheet.text

    numbered = Doors::OnePager.sheet(MAKE.merge("detail" => [ %w[ ol um ], %w[ ol dois ], %w[ ul ponto ], %w[ ol outra ], %w[ p fim ] ]))
    assert_equal [ "1. um", "2. dois", "• ponto", "1. outra", "fim" ], numbered.text.last(5), "as the Doc numbers them"

    document = Gate::Document.of(MAKE, destination: "x")
    assert_equal [ sheet.text, sheet.destination ], [ document.lines.map(&:plain), document.destination ]
    assert_nil Gate::Document.of(TRASH, destination: "x"), "what goes to the trash is read line by line"
  end

  private
    def folder(more = {}) = { "id" => FOLDER, "parent" => ROOT, "folder" => true, "trashed" => false }.merge(more)
    def answer(docs, more = {}) = { "status" => "ok", "folder" => folder, "found" => docs.size, "docs" => docs, "gone" => nil }.merge(more)
    def look(docs, payload = MAKE, **more) = Doors::OnePager.judge(answer(docs, more.stringify_keys), payload, kind: LOOK)
end
