require "test_helper"

# The originals' folder by year and month (P-05, ADR-0006 § Amendment): each file is stored at
# `<AAAA>/<MM>/<kind>/<file name>` under the files folder, as Brain 2's `RAW/<year>/<month>/<type>/` was, and the
# originals stored before under Active Storage's random keys move there once.
class Original::BrowsableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "files each kind under the year and month it was captured" do
    Original::Classifiable::KINDS.each do |kind|
      original = capture("Nota de #{kind} da padaria", filename: "nota de #{kind}.md", kind:, captured_at: Time.utc(2026, 11, 20, 12))

      assert_equal "2026/11/#{kind}/nota de #{kind}.md", original.file.key, kind
      assert_equal "Nota de #{kind} da padaria", File.read(stored_at(original.file.key)), kind
    end
  end

  test "files by the year and month of the machine's zone" do
    original = capture("Virada do mês", filename: "virada.md", captured_at: Time.utc(2026, 12, 1, 2))

    assert_equal "2026/11/documents/virada.md", original.file.key

    Current.zone = ActiveSupport::TimeZone["UTC"]
    assert_equal "2026/12/documents/virada.md", capture("Virada, em UTC", filename: "virada.md", captured_at: Time.utc(2026, 12, 1, 2)).file.key
  end

  test "numbers a name that clashes in its folder before the extension" do
    keys = [ "ata.md", "ata.md", "Ata.MD", "leia-me", "leia-me" ].each_with_index.map do |filename, index|
      capture("Ata #{index} da obra com o caio-demo", filename:, kind: "meetings").file.key
    end

    assert_equal [ "2026/12/meetings/ata.md", "2026/12/meetings/ata (2).md", "2026/12/meetings/Ata (3).MD",
      "2026/12/meetings/leia-me", "2026/12/meetings/leia-me (2)" ], keys
    assert_equal "Ata 1 da obra com o caio-demo", File.read(stored_at("2026/12/meetings/ata (2).md"))
  end

  test "numbers a name only within its own folder" do
    assert_equal "2026/12/notes/ata.md", capture("Ata como nota", filename: "ata.md", kind: "notes").file.key
    assert_equal "2026/12/meetings/ata.md", capture("Ata como reunião", filename: "ata.md", kind: "meetings").file.key
    assert_equal "2026/11/notes/ata.md", capture("Ata de novembro", filename: "ata.md", kind: "notes", captured_at: Time.utc(2026, 11, 3, 12)).file.key
  end

  test "makes the file name safe for every system" do
    {
      "relatório: forno/novo?.md" => "relatório- forno-novo-.md",
      "a<b>c|d*e\"f\\g.txt" => "a-b-c-d-e-f-g.txt",
      "linha\u2028de\u0085texto\u2029solta\t.md" => "linha-de-texto-solta-.md",
      "inverte\u202Eotxt.md" => "inverte-otxt.md",
      "cafe\u0301 da manha\u0303.md" => "café da manhã.md",
      "  muito    espaço  .md" => "muito espaço.md",
      "nota. . ." => "nota",
      ".env" => "env",
      "CON.txt" => "CON_.txt",
      "nul" => "nul_",
      "con ..|" => "con_.-",
      "AUX .pdf" => "AUX_.pdf",
      "com1.log" => "com1_.log",
      "console.txt" => "console.txt",
      "..." => "original",
      "" => "original"
    }.each do |filename, safe|
      assert_equal safe, Original.browsable_name(filename), filename.inspect
    end
  end

  test "shortens a long name and keeps its extension" do
    name = Original.browsable_name("#{"pão" * 120}.md")

    assert_operator name.bytesize, :<=, Original::Browsable::NAME_BYTES
    assert name.start_with?("pãopão") && name.end_with?(".md"), name
    assert name.valid_encoding?
  end

  test "stores a file whose name has to be made safe under the safe name, and keeps the name it came with" do
    original = capture("Planta nova", filename: "planta: v2?.md")

    assert_equal "2026/12/documents/planta- v2-.md", original.file.key
    assert_equal "planta: v2?.md", original.file.blob[:filename]
    assert File.exist?(stored_at(original.file.key))
  end

  # E-16 holds: the same bytes find their original, and nothing is filed a second time.
  test "files the same bytes once" do
    first = capture("Orçamento do forno novo", filename: "orcamento.pdf")

    assert_no_difference [ -> { Original.count }, -> { ActiveStorage::Blob.count } ] do
      assert_equal first, capture("Orçamento do forno novo", filename: "orcamento.pdf")
    end
    assert_equal "2026/12/documents/orcamento.pdf", first.reload.file.key
    assert_not File.exist?(stored_at("2026/12/documents/orcamento (2).pdf"))
  end

  test "moves the originals stored under random keys into their folders" do
    old_keys = fixture_originals.to_h { [ it, it.file.key ] }
    assert old_keys.values.none? { it.include?("/") }

    report = Original.move_to_folders

    assert_equal({ moved: 5, kept: 0, missing: [], failed: [] }, report)
    expected = {
      reuniao_obra: "2026/12/meetings/reuniao-da-obra.md", planta_reforma: "2026/12/documents/planta-da-reforma.md",
      receitas_natal: "2026/12/documents/receitas-de-natal.md", slack_forno: "2026/12/slack/slack-forno-e-farinha.md",
      manual_forno: "2026/12/documents/manual-do-forno.md"
    }
    expected.each do |name, key|
      original = originals(name).reload

      assert_equal key, original.file.key, name
      assert_equal original.sha256, Digest::SHA256.file(stored_at(key)).hexdigest, name
      assert_equal original.sha256, Digest::SHA256.hexdigest(original.file.download), name
      assert_not File.exist?(ActiveStorage::Blob.service.path_for(old_keys.fetch(original))), name
    end
  end

  test "moves nothing the second time" do
    Original.move_to_folders
    keys = fixture_originals.map { it.reload.file.key }

    assert_equal({ moved: 0, kept: 5, missing: [], failed: [] }, Original.move_to_folders)
    assert_equal keys, fixture_originals.map { it.reload.file.key }
    assert keys.all? { File.exist?(stored_at(it)) }
  end

  test "keeps an original captured in its folder where it is" do
    original = capture("Pedido de farinha", filename: "pedido.md")

    Original.move_to_folders

    assert_equal "2026/12/documents/pedido.md", original.reload.file.key
  end

  test "moves into a numbered name when the folder already has the name" do
    capture("Outra planta da reforma", filename: "planta-da-reforma.md", captured_at: Time.utc(2026, 12, 2, 12))

    Original.move_to_folders

    assert_equal "2026/12/documents/planta-da-reforma (2).md", originals(:planta_reforma).reload.file.key
  end

  test "finishes a move that stopped after the copy" do
    original = originals(:planta_reforma)
    ActiveStorage::Blob.service.upload("2026/12/documents/planta-da-reforma.md", StringIO.new(original.file.download))

    Original.move_to_folders

    assert_equal "2026/12/documents/planta-da-reforma.md", original.reload.file.key
  end

  # The row points at the copy before the old file goes (apps/brain #86), so a run cut between the two loses nothing.
  test "keeps the old file when the row cannot be pointed at the copy, and the next run finishes the move" do
    original = originals(:planta_reforma)
    old_key, bytes = original.file.key, original.file.download
    original.file.blob.define_singleton_method(:update_columns) { |**| raise ActiveRecord::StatementInvalid, "database is locked" }

    assert_raises(ActiveRecord::StatementInvalid) { original.move_to_folder }

    assert_equal old_key, Original.find(original.id).file.key
    assert_equal bytes, File.binread(ActiveStorage::Blob.service.path_for(old_key))
    assert_equal :moved, Original.find(original.id).move_to_folder
    assert_equal bytes, Original.find(original.id).file.download
  end

  test "keeps the old file when its copy does not match the sha256" do
    original = originals(:planta_reforma)
    old_key = original.file.key
    Original.where(id: original.id).update_all(sha256: "0" * 64)

    report = Original.move_to_folders

    assert_equal [ 4, [ "SRC-0902" ] ], [ report[:moved], report[:failed] ]
    assert_equal old_key, original.reload.file.key
    assert File.exist?(ActiveStorage::Blob.service.path_for(old_key))
    assert_not File.exist?(stored_at("2026/12/documents/planta-da-reforma.md"))
  end

  test "leaves an original whose file is missing where it is, and says so" do
    original = originals(:manual_forno)
    old_key = original.file.key
    File.delete(ActiveStorage::Blob.service.path_for(old_key))

    report = Original.move_to_folders

    assert_equal [ 4, [ "SRC-0905" ] ], [ report[:moved], report[:missing] ]
    assert_equal old_key, original.reload.file.key
  end

  test "reclassifying moves the file to the new kind's folder" do
    original = capture("Ata da obra, salva como documento", filename: "x.md", captured_at: Time.utc(2026, 12, 3, 12))
    assert_equal "2026/12/documents/x.md", original.file.key

    acting_as(:owner) { original.reclassify(kind: "meetings") }

    assert_equal "2026/12/meetings/x.md", original.reload.file.key
    assert_equal "Ata da obra, salva como documento", File.read(stored_at("2026/12/meetings/x.md"))
    assert_not File.exist?(stored_at("2026/12/documents/x.md"))
    assert_not original.file_missing?
  end

  test "reclassifying the reference alone keeps the file where it is" do
    original = capture("Manual da batedeira", filename: "manual.pdf")

    acting_as(:owner) { original.reclassify(reference: true) }

    assert_equal "2026/12/documents/manual.pdf", original.reload.file.key
    assert File.exist?(stored_at("2026/12/documents/manual.pdf"))
  end

  test "knows an original whose file was renamed or moved by hand" do
    original = capture("Receita do pão de mel", filename: "pao-de-mel.md")
    assert_not original.file_missing?

    File.rename(stored_at(original.file.key), stored_at("2026/12/documents/pao-de-mel-renomeado.md"))

    assert original.file_missing?
    assert_equal [ original ], Original.with_missing_file
  end

  private
    def capture(content, filename:, **options)
      acting_as(:owner) { Original.capture(io: StringIO.new(content), filename:, **options) }
    end

    def fixture_originals
      originals(:reuniao_obra, :planta_reforma, :receitas_natal, :slack_forno, :manual_forno)
    end

    def stored_at(key)
      File.join(ActiveStorage::Blob.service.root, key)
    end
end
