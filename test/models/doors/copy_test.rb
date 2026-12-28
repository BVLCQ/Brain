require "test_helper"

# What a door hands over to copy a document to an opportunity's Fontes, and what the agent's answer says (Doors::Copy, P6-06e).
class Doors::CopyTest < ActiveSupport::TestCase
  LOOK, SHELF, KIND = Doors::Copy::LOOK, Doors::Copy::SHELF, Doors::Copy::KIND
  TOOLS = %w[ search_files get_file_metadata create_file trash_file download_file_content read_doc update_doc ].map { "mcp__claude_ai_Google_Drive__#{it}" }.freeze
  TEXT = "Cozinha nova 🥖\n\nA vitrine na frente.\n"

  test "takes one whole copy, or one to the trash, and nothing beside it" do
    assert Doors::Copy.shaped?(payload)
    assert Doors::Copy.shaped?(payload("shelf" => "fontes-da-encomenda", "file" => "copia-da-planta-demo", "unsure" => true, "restored" => "27/12/2026 10:00"))
    assert Doors::Copy.shaped?(trash)

    [ { "act" => "move" }, { "root" => "curta" }, { "folder" => "../fora/da/pasta" }, { "code" => "OPP" }, { "original" => "TASK-0901" }, { "name" => "planta.md" }, { "name" => "SRC-0903 — planta.md" },
      { "title" => "planta\u202Emd" }, { "type" => "application/pdf" }, { "text" => "" }, { "text" => "um\u200Bdois" }, { "text" => "um\u2028dois" }, { "text" => "um\u2029dois" }, { "text" => "um\u0085dois" },
      { "text" => "p\xE3o" }, { "file" => "pasta-da-encomenda" }, { "unsure" => "sim" }, { "restored" => "ontem" }, { "share" => "todos" }, { "seal" => "a" * 64 } ].each do |change|
      assert_not Doors::Copy.shaped?(payload(change)), change.inspect
    end
    [ { "seal" => nil }, { "text" => TEXT }, { "unsure" => true } ].each { |change| assert_not Doors::Copy.shaped?(trash(change)), change.inspect }
    assert_not Doors::Copy.shaped?(trash.except("file"))
    assert_not Doors::Copy.shaped?(trash.except("shelf"))
  end

  test "gives each turn the tools it needs and no other" do
    reads = %w[ search_files get_file_metadata download_file_content ]
    finds = reads - %w[ download_file_content ]
    { [ payload, LOOK ] => reads, [ payload, SHELF ] => finds + %w[ create_file ], [ payload, KIND ] => finds + %w[ create_file ], [ trash, KIND ] => finds + %w[ trash_file ] }.each do |(asked, kind), tools|
      assert_equal tools.sort, Doors::Copy.tools(TOOLS, asked, kind:).map { it.split("__").last }.sort
    end
  end

  test "hands the text only to the turn that writes it" do
    assert_equal %w[ folder original root title ], Doors::Copy.handed(payload, kind: LOOK).keys.sort
    assert_equal({ "folder" => "pasta-da-encomenda", "name" => "Fontes" }, Doors::Copy.handed(payload, kind: SHELF))
    assert_equal TEXT, Doors::Copy.handed(payload, kind: KIND)["text"]
    assert_not_includes Doors::Copy.handed(trash("size" => 40), kind: KIND).to_json, "seal"
  end

  test "knows nothing from a look that leaves something out" do
    assert_equal "ok", judge(answer)[:status]
    { answer.merge("folder" => folder.merge("trashed" => true)) => :no_folder, answer.merge("folder" => folder.merge("parent" => "outra-raiz-demo")) => :no_folder,
      answer.merge("found_files" => 2) => :unsaid, answer.merge("found_shelves" => 2) => :unsaid, answer.merge("files" => nil) => :look_unreadable, answer.merge("files" => [ file, file ]) => :look_unreadable,
      answer.merge("files" => [ file.merge("id" => "x y") ]) => :look_unreadable, answer.except("found_files") => :look_unreadable, nil => :look_unreadable }.each do |said, why|
      assert_equal [ "falhou", I18n.t(why, scope: "doors.copy.failures") ], judge(said).values_at(:status, :message), said.inspect
    end
    known = payload("shelf" => "fontes-de-antes-demo", "file" => "copia-de-antes-demo")
    assert_equal "falhou", judge(answer, known)[:status]
    assert_equal "falhou", judge(answer.merge("gone" => [ "fontes-de-antes-demo" ]), known)[:status]
    assert_equal "ok", judge(answer.merge("gone" => %w[ fontes-de-antes-demo copia-de-antes-demo ]), known)[:status]
  end

  test "tells where the copy is" do
    place = ->(said, **known) { Doors::Copy.place(judge(said)[:report], shelf: nil, file: nil, **known) }
    assert_equal [ "there", "copia-da-planta-demo", "fontes-da-encomenda", Doors::Copy.seal(TEXT) ], place.(answer).to_h.values_at(:state, :id, :shelf, :seal)
    assert_equal "none", place.(answer.merge("files" => [ file.merge("trashed" => true) ], "found_files" => 0)).state
    assert_equal "none", place.(answer.merge("files" => [ file.merge("parent" => nil) ], "shelves" => [], "found_shelves" => 0, "found_files" => 0)).state, "with no Fontes there is no copy in it"
    assert_equal "many", place.(answer.merge("files" => [ file, file.merge("id" => "outra-copia-demo") ])).state
    assert_equal "moved", place.(answer.merge("files" => [ file.merge("name" => "planta") ], "found_files" => 0), file: "copia-da-planta-demo").state
    assert_equal "shelf_moved", place.(answer.merge("shelves" => [ shelf.merge("name" => "Papéis") ], "found_shelves" => 0), shelf: "fontes-da-encomenda").state
    assert_equal "none", place.(answer.merge("shelves" => [ shelf.merge("trashed" => true) ], "found_shelves" => 0), shelf: "fontes-da-encomenda").state
  end

  test "knows a document's copy by its code, however it is written, and not another's" do
    { "SRC-0902 — planta.md" => true, " src_902.pdf" => true, "Planta-da-Reforma.md" => true, "SRC-09020.md" => false, "SRC-0903 — planta-da-reforma.md" => false, "sobre SRC-0902.md" => false }.each do |name, coded|
      assert_equal coded, judge(answer.merge("files" => [ file.merge("name" => name) ], "found_files" => 0)).dig(:report, "files", 0, "coded"), name
    end
  end

  test "takes a name for the same whether its accents come apart from their letters or not" do
    asked = { "title" => "orçamento.md", "name" => "SRC-0902 — orçamento.md", "shelf" => "fontes-da-encomenda" }
    [ [ :nfc, :nfd ], [ :nfd, :nfc ] ].each do |brains, theirs|
      sent = payload(asked.transform_values { it.unicode_normalize(brains) })
      made = file.merge("id" => "copia-nova-demo", "name" => asked["name"].unicode_normalize(theirs))
      assert_equal "ok", judge({ "status" => "ok", "file" => made }, sent, kind: KIND)[:status]
      assert judge(answer.merge("files" => [ made ]), sent).dig(:report, "files", 0, "same_name")
      assert judge(answer.merge("files" => [ made.merge("name" => asked["title"].unicode_normalize(theirs)) ]), sent).dig(:report, "files", 0, "coded")
    end
  end

  test "reads a text only when it is as long as Drive says, whatever its line ends" do
    seal = ->(change) { judge(answer.merge("files" => [ file.merge(change) ])).dig(:report, "files", 0, "seal") }
    crlf = TEXT.gsub("\n", "\r\n").chomp
    assert_equal Doors::Copy.seal(TEXT), seal.("text" => crlf, "size" => crlf.bytesize.to_s)
    [ { "size" => 3 }, { "size" => nil }, { "text" => nil }, { "text" => TEXT.first(5) } ].each { |change| assert_nil seal.(change), change.inspect }
    assert_not_equal Doors::Copy.seal(TEXT), seal.("text" => "Cozinha", "size" => 7)
  end

  test "takes as made only the one thing it asked for" do
    made = { "status" => "ok", "file" => file.merge("id" => "copia-nova-demo") }
    asked = payload("shelf" => "fontes-da-encomenda")
    assert_equal [ "copia-nova-demo" ], judge(made, asked, kind: KIND).dig(:report, "written")
    [ { "name" => "outro.md" }, { "parent" => "pasta-da-encomenda" }, { "folder" => true }, { "trashed" => true }, { "id" => "pasta-da-encomenda" }, { "id" => "curto" } ].each do |change|
      assert_equal "falhou", judge(made.merge("file" => made["file"].merge(change)), asked, kind: KIND)[:status], change.inspect
    end
    assert_equal "falhou", Doors::Copy.judge(made, asked, kind: KIND, known: ->(ids) { ids })[:status]
    assert_equal "falhou", judge({ "status" => "ok", "trashed" => "outra-coisa-demo" }, trash, kind: KIND)[:status]
  end

  test "adds to what he approved only what a turn learned" do
    part = ->(asked, rest, look: false) { Doors::AgentRun.send(:part_of, asked, rest, look:, in_turns: Doors::Copy) }
    assert_equal "fontes-da-encomenda", part.(payload, payload("shelf" => "fontes-da-encomenda"))["shelf"]
    assert_equal 40, part.(trash, trash("size" => 40))["size"]
    [ { "text" => "outro" }, { "name" => "SRC-0902 — outro.md" }, { "folder" => "outra-pasta-demo" } ].each { |change| assert_raises(ArgumentError) { part.(payload, payload(change)) } }
    assert_raises(ArgumentError) { part.(trash, trash("file" => "outra-copia-demo")) }
  end

  private
    def payload(change = {})
      { "kind" => KIND, "act" => "copy", "agent" => "claude-code", "root" => "pasta-das-oportunidades-demo", "folder" => "pasta-da-encomenda", "code" => "OPP-0091", "original" => "SRC-0902", "title" => "planta-da-reforma.md",
        "name" => "SRC-0902 — planta-da-reforma.md", "type" => "text/markdown", "text" => TEXT }.merge(change)
    end

    def trash(change = {}) = payload("act" => "trash", "shelf" => "fontes-da-encomenda", "file" => "copia-da-planta-demo", "seal" => Doors::Copy.seal(TEXT)).except("type", "text").merge(change)
    def judge(said, asked = payload, kind: LOOK) = Doors::Copy.judge(said, asked, kind:)
    def folder = { "id" => "pasta-da-encomenda", "parent" => "pasta-das-oportunidades-demo", "folder" => true, "trashed" => false }
    def shelf = { "id" => "fontes-da-encomenda", "name" => "Fontes", "parent" => "pasta-da-encomenda", "folder" => true, "trashed" => false }
    def file = { "id" => "copia-da-planta-demo", "name" => "SRC-0902 — planta-da-reforma.md", "parent" => "fontes-da-encomenda", "folder" => false, "trashed" => false, "size" => TEXT.bytesize, "text" => TEXT }
    def answer = { "status" => "ok", "folder" => folder, "found_shelves" => 1, "shelves" => [ shelf ], "found_files" => 1, "files" => [ file ], "gone" => [] }
end
