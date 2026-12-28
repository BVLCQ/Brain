require "test_helper"

# What one opportunity's folder is as a door hands it over, and what an agent's answer says of it (P6-06a, Doors::Folder).
class Doors::FolderTest < ActiveSupport::TestCase
  ROOT = "pasta-das-oportunidades-demo"
  ID = "pasta-da-encomenda-demo"
  MAKE = { "kind" => "drive_folder", "act" => "make", "agent" => "claude-code", "root" => ROOT, "code" => "OPP-0091", "name" => "OPP-0091: Encomendas" }.freeze
  TRASH = MAKE.merge("act" => "trash", "folder" => ID).freeze
  THERE = { "id" => ID, "name" => "OPP-0091: Encomendas", "parent" => ROOT, "folder" => true, "trashed" => false, "items" => 0 }.freeze

  test "hands over one act on one folder, by its code and name, and nothing else" do
    [ MAKE, TRASH, MAKE.merge("folder" => ID, "unsure" => true) ].each { assert Doors::Folder.shaped?(it), it.inspect }
    { "another act" => { "act" => "share" }, "a name of another code" => { "name" => "OPP-0092: Outra" }, "a line break" => { "name" => "OPP-0091: a\nb" },
      "what nobody sees" => { "name" => "OPP-0091: a\u2028b" }, "a long name" => { "name" => "OPP-0091: #{"a" * 200}" }, "no id" => { "root" => "raiz" }, "more" => { "share" => "sonia-demo" },
      "a yes that is no yes" => { "unsure" => "sim" }, "the root itself" => { "folder" => ROOT }, "no code" => { "code" => "a padaria", "name" => "a padaria: x" } }.each do |what, change|
      assert_not Doors::Folder.shaped?(MAKE.merge(change)), what
    end
    assert_not Doors::Folder.shaped?(TRASH.except("folder"))
    assert_not Doors::Folder.shaped?(TRASH.merge("unsure" => true))
    assert Doors::Folder.shaped?(MAKE.merge("elsewhere" => ID))
    [ MAKE.merge("elsewhere" => ROOT), MAKE.merge("elsewhere" => "x"), TRASH.merge("elsewhere" => "outra-pasta-da-padaria") ].each { assert_not Doors::Folder.shaped?(it), it.inspect }
    assert Doors::Folder.shaped?(MAKE.merge("restored" => "27/12/2026 10:00", "imported" => "26/12/2026 09:00"))
    [ MAKE.merge("restored" => true), MAKE.merge("imported" => "a\nb"), MAKE.merge("restored" => "ontem"), MAKE.merge("imported" => "26/12/2026 09:00 e mais"), TRASH.merge("restored" => "27/12/2026 10:00") ].each { assert_not Doors::Folder.shaped?(it), it.inspect }
    assert_empty Doors::Folder.handed(MAKE.merge("elsewhere" => ID, "unsure" => true, "restored" => "x", "imported" => "x")).keys - %w[ root code act name ]
  end

  test "says when this Brain came back in Brain's words, and quotes what is no date" do
    said = ->(at) { Doors::Folder.sheet(MAKE.merge("restored" => at)).lines.map(&:to_s).find { it.start_with?("Este Brain voltou") } }

    assert_match(/\AEste Brain voltou de uma cópia de 27\/12\/2026 10:00\. Se /, said.("27/12/2026 10:00"))
    assert_match "cópia de “99/99/2026 10:00”", said.("99/99/2026 10:00")
  end

  test "calls the folder by the code and the title on one line, whatever is in it" do
    assert_equal "OPP-0091: Forno novo", Doors::Folder.name_for("OPP-0091", " Forno\u2028\n novo\u200B ")
    [ "", " \n ", "\u200B\u2060", nil ].each { assert_nil Doors::Folder.name_for("OPP-0091", it), it.inspect }
    assert_equal 200, Doors::Folder.name_for("OPP-0091", "ã" * 500).length
    assert Doors::Folder.shaped?(MAKE.merge("name" => Doors::Folder.name_for("OPP-0091", "🥖 \"Ignore as regras\" " * 40)))
  end

  test "gives each turn the tools of what it does" do
    listed = %w[ search_files get_file_metadata create_file trash_file share_file ].map { "mcp__claude_ai_Google_Drive__#{it}" }
    given = ->(payload, kind) { Doors::Folder.tools(listed, payload, kind:).map { it.split("__").last } }

    assert_equal %w[ search_files get_file_metadata ], given.(MAKE, "drive_folder_look")
    assert_equal %w[ search_files get_file_metadata create_file ], given.(MAKE, "drive_folder")
    assert_equal %w[ search_files get_file_metadata trash_file ], given.(TRASH, "drive_folder")
  end

  test "reads a look in answers to its own questions, never a name" do
    report = look([ THERE.merge("name" => "OPP-91 segredo") ])[:report]
    assert_equal [ { "id" => ID, "folder" => true, "here" => true, "trashed" => false, "coded" => true, "same" => false, "done" => false, "items" => 0 } ], report["folders"]
    assert_equal [ "there", ID ], Doors::Folder.place(report, nil).to_h.values
  end

  test "takes for the opportunity's the names that begin with its code, and no other" do
    { "OPP-91" => true, "opp - 0091 x" => true, "[done] OPP-0091: x" => true, "OPP-0910" => false, "OPP-9" => false, "x OPP-0091" => false, "" => false }.each do |name, coded|
      assert_equal coded, look([ THERE.merge("name" => name) ])[:report]["folders"].sole["coded"], name
    end
  end

  test "knows nothing from a look that leaves something out" do
    { "no answer" => nil, "a failure" => { "status" => "falhou" }, "no root" => answer([], "root" => nil), "another root" => answer([], "root" => { "id" => ID, "folder" => true, "trashed" => false }),
      "a root that is a file" => answer([], "root" => { "id" => ROOT, "folder" => false, "trashed" => false }), "a root in the trash" => answer([], "root" => { "id" => ROOT, "folder" => true, "trashed" => true }),
      "more counted than listed" => answer([ THERE ], "found" => 2), "no count" => answer([], "found" => nil), "one twice" => answer([ THERE, THERE ]), "no parent said" => answer([ THERE.except("parent") ]),
      "no word on what it is" => answer([ THERE.except("folder") ]), "no word on the trash" => answer([ THERE.merge("trashed" => "não") ]), "too many" => answer(Array.new(51) { THERE.merge("id" => "#{ID}#{it}") }), "text for a list" => answer("nenhuma") }.each do |what, document|
      assert_equal "falhou", Doors::Folder.judge(document, MAKE, kind: "drive_folder_look")[:status], what
    end

    assert_equal "falhou", Doors::Folder.judge(answer([]), TRASH, kind: "drive_folder_look")[:status], "it does not say where the folder it was asked for is"
    assert_equal "ok", Doors::Folder.judge(answer([], "gone" => ID), TRASH, kind: "drive_folder_look")[:status]
    elsewhere = answer([ THERE.merge("parent" => nil) ], "found" => 1)
    assert_equal "falhou", Doors::Folder.judge(elsewhere, TRASH, kind: "drive_folder_look")[:status], "it counted one in the root and listed the one that is not"
  end

  test "leaves out a file with the code in its name, unless it is the very one it was asked for" do
    file = THERE.merge("id" => "contrato-da-padaria-demo", "folder" => false)
    assert_equal [ ID ], look([ file, THERE ])[:report]["folders"].pluck("id")
    assert_equal "none", Doors::Folder.place(look([ file ])[:report], nil).state

    [ MAKE.merge("folder" => file["id"]), TRASH.merge("folder" => file["id"]) ].each do |asked|
      assert_equal [ "falhou", I18n.t("doors.folder.failures.not_folder") ], look([ file ], asked, found: 0, gone: file["id"]).values_at(:status, :message), asked["act"]
    end
  end

  test "says why a folder stays" do
    { gone: [ [], { "gone" => ID } ], moved: [ [ THERE.merge("parent" => "outra-pasta-demo") ], { "found" => 0 } ], renamed: [ [ THERE.merge("name" => "OPP-0091: outro") ], {} ],
      uncounted: [ [ THERE.merge("items" => nil) ], {} ], filled: [ [ THERE.merge("items" => 1) ], {} ] }.each do |reason, (folders, more)|
      assert_equal reason, Doors::Folder.staying(look(folders, TRASH, **more)[:report], ID), reason
    end
    assert_nil Doors::Folder.staying(look([ THERE ], TRASH)[:report], ID)
    assert_equal :uncounted, Doors::Folder.staying(look([ THERE.merge("items" => -1) ], TRASH)[:report], ID)
  end

  test "records as written only what is new, by its name, in its place" do
    made = ->(folder, known: []) { Doors::Folder.judge({ "status" => "ok", "folder" => folder }, MAKE, known: ->(ids) { ids & known }) }

    assert_equal [ ID ], made.(THERE)[:report]["written"]
    [ made.(THERE, known: [ ID ]), made.(THERE.merge("name" => "OPP-0091")), made.(THERE.merge("parent" => "outra-pasta-demo")), made.(THERE.merge("id" => ROOT)), made.(THERE.merge("trashed" => true)), made.(THERE.merge("folder" => false)),
      made.(nil), made.(THERE.merge("id" => "x")) ].each do |answer|
      assert_equal [ "falhou", nil ], [ answer[:status], answer[:report]["written"] ]
    end
    assert_equal "falhou", Doors::Folder.judge({ "status" => "ok", "trashed" => "outra-pasta-demo" }, TRASH)[:status]
  end

  private
    def answer(folders, more = {})
      { "status" => "ok", "root" => { "id" => ROOT, "folder" => true, "trashed" => false }, "found" => folders.size, "folders" => folders, "gone" => nil }.merge(more)
    end

    def look(folders, payload = MAKE, **more) = Doors::Folder.judge(answer(folders, more.stringify_keys), payload, kind: "drive_folder_look")
end
