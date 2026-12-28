require "test_helper"

# What closes a folder as a door hands it over, and what an agent's look says for it (P6-06f, Doors::Folder::Closing).
class Doors::Folder::ClosingTest < ActiveSupport::TestCase
  ROOT, ID, PAGE = "pasta-das-oportunidades-demo", "pasta-da-encomenda-demo", "one-pager-da-encomenda-demo"
  LIST = { "kind" => "drive_folder", "act" => "list", "agent" => "claude-code", "root" => ROOT, "code" => "OPP-0091", "folder" => ID, "moved" => 7 }.freeze
  SHELF = { "id" => "fontes-da-encomenda-demo", "name" => "Fontes", "parent" => ID, "folder" => true, "modified" => nil }.freeze
  PAPER = { "id" => "planta-da-reforma-demo", "name" => "planta.md", "parent" => SHELF["id"], "folder" => false, "modified" => "2026-12-01T10:00:00.000Z" }.freeze
  CLOSE = LIST.merge("act" => "close", "name" => "OPP-0091: Encomendas", "items" => [ SHELF, PAPER ], "made" => [ ID, SHELF["id"] ]).freeze
  DONE = LIST.merge("act" => "done", "things" => [ ID, PAGE ]).freeze
  THERE = { "id" => ID, "name" => "OPP-0091: Encomendas", "parent" => ROOT, "folder" => true, "trashed" => false, "items" => 1 }.freeze

  test "hands over one act on one folder, with all he read that is inside, and nothing else" do
    [ LIST, CLOSE, CLOSE.merge("items" => [], "made" => []), DONE, DONE.merge("act" => "reopen", "things" => [ PAGE ]) ].each { assert Doors::Folder.shaped?(it), it.inspect }

    { "the root" => LIST.merge("folder" => ROOT), "a round's" => LIST.merge("round" => "RUN-0001"), "a name" => LIST.merge("name" => "OPP-0091: x"), "no move" => LIST.except("moved"), "a move that is none" => LIST.merge("moved" => "7"), "its name unsaid" => CLOSE.except("name"), "two lines of name" => CLOSE.merge("name" => "a\nb"), "no code" => LIST.merge("code" => "padaria"),
      "no list" => CLOSE.except("items"), "one twice" => CLOSE.merge("items" => [ PAPER, PAPER, SHELF ]), "one of nowhere" => CLOSE.merge("items" => [ PAPER ]),
      "one in itself" => CLOSE.merge("items" => [ SHELF.merge("parent" => SHELF["id"]) ]), "one in a file" => CLOSE.merge("items" => [ PAPER.merge("parent" => ID), SHELF.merge("parent" => PAPER["id"]) ]),
      "the folder inside" => CLOSE.merge("items" => [ SHELF.merge("id" => ID) ]), "no day" => CLOSE.merge("items" => [ PAPER.merge("parent" => ID, "modified" => nil) ]),
      "a line break in a name" => CLOSE.merge("items" => [ SHELF.merge("name" => "a\nb") ]), "more in one" => CLOSE.merge("items" => [ SHELF.merge("text" => "x") ]),
      "too many" => CLOSE.merge("items" => Array.new(51) { SHELF.merge("id" => "fontes-demo-#{it}") }), "one made elsewhere" => CLOSE.merge("made" => [ PAGE ]),
      "nothing to mark" => DONE.merge("things" => []), "three" => DONE.merge("things" => [ ID, PAGE, PAPER["id"] ]), "the root marked" => DONE.merge("things" => [ ROOT ]), "one marked twice" => DONE.merge("things" => [ ID, ID ])
    }.each { |what, payload| assert_not Doors::Folder.shaped?(payload), what }
  end

  test "gives each turn the one tool of what it does, and the look none that writes" do
    listed = %w[ search_files get_file_metadata create_file trash_file update_file share_file ].map { "mcp__claude_ai_Google_Drive__#{it}" }
    given = ->(payload, kind) { Doors::Folder.tools(listed, payload, kind:).map { it.split("__").last } - Doors::Folder::READS }

    [ LIST, CLOSE, DONE ].each { assert_empty given.(it, "drive_folder_look"), it["act"] }
    assert_equal [ %w[ trash_file ], %w[ update_file ], %w[ update_file ] ], [ CLOSE, DONE, DONE.merge("act" => "reopen") ].map { given.(it, "drive_folder") }
    assert_raises(KeyError) { given.(LIST, "drive_folder") }
  end

  test "hands the agent ids and days, and never a name" do
    assert_equal({ "act" => "close", "root" => ROOT, "folder" => ID, "inside" => { SHELF["id"] => nil, PAPER["id"] => PAPER["modified"] } }, Doors::Folder.handed(CLOSE))
    assert_equal({ "act" => "done", "things" => [ ID, PAGE ] }, Doors::Folder.handed(DONE))
    assert_equal({ "root" => ROOT, "code" => "OPP-0091", "folder" => ID, "doc" => PAGE }, Doors::Folder.handed(DONE, kind: "drive_folder_look"))
    assert_equal({ "root" => ROOT, "code" => "OPP-0091", "folder" => ID }, Doors::Folder.handed(CLOSE, kind: "drive_folder_look"))
  end

  test "reads a list whole, each name on one line with nothing nobody sees, or not at all" do
    inside = [ PAPER.merge("name" => "plantação\u200B\n da reforma.md".unicode_normalize(:nfd)), SHELF.merge("modified" => "2026-12-01T10:00:00Z", "mimeType" => "x", "items" => 1) ]
    assert_equal [ SHELF, PAPER.merge("name" => "plantação da reforma.md") ].sort_by { it["id"] }, look(LIST, "found_inside" => 2, "inside" => inside)[:report]["inside"]
    assert_equal "OPP-0091: Pão", look(LIST, { "found_inside" => 2, "inside" => inside }, THERE.merge("name" => "OPP-0091: Pa\u0303o"))[:report]["name"]
    assert_equal [], look(LIST, { "found_inside" => 0, "inside" => [] }, THERE.merge("items" => 0))[:report]["inside"]

    { "fewer than counted" => { "found_inside" => 3, "inside" => inside }, "not said" => {}, "a direct one missing" => { "found_inside" => 0, "inside" => [] }, "a subfolder not entered" => { "found_inside" => 1, "inside" => inside.last(1) }, "one not counted" => { "found_inside" => 2, "inside" => [ inside.first, inside.last.except("items") ] } }.each do |what, answer|
      assert_match "não disse tudo o que há dentro", look(LIST, answer)[:message], what
    end
    assert_match "mais de 50", look(LIST, "found_inside" => 51, "inside" => [])[:message]
    assert_equal [ "ok", nil ], look(LIST, {}, THERE.merge("trashed" => true)).then { [ it[:status], it[:report]["inside"] ] }, "of one that is out nothing is asked"
  end

  test "keeps of the names to change whether each has the mark, and the digest of the rest" do
    page = { "id" => PAGE, "name" => "[Done] One-pager — OPP-0091: Pão", "parent" => ID, "trashed" => false }
    report = look(DONE, "doc" => page)[:report]
    assert_equal({ ID => false, PAGE => true }, Doors::Folder::Closing.marks(report))
    assert_no_match(/One-pager|Pão/, report.to_json)
    bare = ->(name) { Doors::Folder::Closing.bare(look(DONE, "doc" => page.merge("name" => name))[:report])[PAGE] }
    assert_equal bare.(page["name"]), bare.("One-pager — OPP-0091: Pão".unicode_normalize(:nfd))
    assert_not_equal bare.(page["name"]), bare.("One-pager — OPP-0091: Pao")

    [ page.merge("parent" => ROOT), page.merge("trashed" => true), nil ].each { assert_nil Doors::Folder::Closing.marks(look(DONE, "doc" => it)[:report]).fetch(PAGE), it.inspect }
    [ {}, { "doc" => page.merge("id" => ID) }, { "doc" => page.except("name") } ].each { assert_match "não disse tudo", look(DONE, it)[:message], it.inspect }
  end

  test "asks for a new name and nothing else, and names what the tool could change besides" do
    %w[ done reopen ].each do |act|
      words = I18n.t(act, scope: "doors.agent_run.prompts.drive_folder", payload: "{}")
      %w[ parentId readOnly inheritedPermissionsDisabled writersCanShare downloadRestriction ].each { assert_match it, words[/Nunca mande .*?:/m], "#{act}: #{it}" }
      assert_match "Mande só fileId e title", words
    end
  end

  test "believes no agent that says it went further than it was asked" do
    answer = ->(payload, document) { Doors::Folder.judge({ "status" => "ok", **document }, payload)[:status] }
    assert_equal %w[ ok falhou falhou ], [ { "renamed" => [ ID ] }, { "renamed" => [ ID, ROOT ] }, {} ].map { answer.(DONE, it) }
    assert_equal %w[ ok falhou ], [ { "trashed" => ID }, { "trashed" => PAPER["id"] } ].map { answer.(CLOSE, it) }
  end

  test "compares the names of a folder and of a one-pager whatever way their accents are written" do
    name = "OPP-0091: Pão de açúcar"
    make = { **LIST, "act" => "make", "name" => name }.except("folder")
    made = Doors::Folder.judge({ "status" => "ok", "folder" => THERE.merge("name" => name.unicode_normalize(:nfd)) }, make)
    assert_equal "ok", made[:status]
    seen = Doors::Folder.judge({ "status" => "ok", "root" => { "id" => ROOT, "folder" => true, "trashed" => false }, "found" => 1, "folders" => [ THERE.merge("name" => name.unicode_normalize(:nfd), "items" => 0) ] }, make, kind: "drive_folder_look")
    assert_nil Doors::Folder.staying(seen[:report], ID)
  end

  private
    def look(payload, more, folder = THERE)
      Doors::Folder.judge({ "status" => "ok", "root" => { "id" => ROOT, "folder" => true, "trashed" => false }, "found" => folder["trashed"] ? 0 : 1, "folders" => [ folder ], **more }, payload, kind: "drive_folder_look")
    end
end
