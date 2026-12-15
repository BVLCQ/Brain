require "test_helper"

# What the banks should hold (P5-03, spec/05 §2): one document per original, decision and win, with its code as its id,
# its bank from the kind and the reference flag (H-04), and Brain 2's tags. A stored file is never read through a
# symlink.
class Memory::CorpusTest < ActiveSupport::TestCase
  test "keeps one document per original, decision and win, each under its code" do
    ids = Memory::Corpus.new.documents.map(&:id)

    assert_equal ids.uniq, ids
    assert_equal Original.where.not(status: "descartado").pluck(:code).sort, ids.grep(/\ASRC-/).sort
    assert_equal Decision.pluck(:code).sort, ids.grep(/\ADEC-/).sort
    assert_equal Win.pluck(:code).sort, ids.grep(/\AWIN-/).sort
  end

  test "routes a reference document to the knowledge bank and every conversation to the memory bank" do
    banks = documents.transform_values(&:bank)

    assert_equal "knowledge", banks["SRC-0905"], "the oven's manual is a reference"
    assert_equal %w[ memory ], banks.except("SRC-0905").values.uniq
  end

  test "moves an original between banks when its reference flag changes, never by its text" do
    acting_as(:owner) { originals(:manual_forno).reclassify(reference: false) }
    assert_equal "memory", documents["SRC-0905"].bank

    acting_as(:owner) { originals(:receitas_natal).reclassify(reference: true) }
    assert_equal "knowledge", documents["SRC-0903"].bank
  end

  test "tags each document with Brain 2's vocabulary" do
    assert_equal %w[ classe:meetings goal:GOAL-91 pessoa:caio-demo pessoa:marina-demo proj:PROJ-91 prov:doc ], documents["SRC-0901"].tags
    assert_equal %w[ classe:slack prov:doc ], documents["SRC-0904"].tags
    assert_equal %w[ pessoa:caio-demo pessoa:voce prov:observado tipo:decisao ], documents["DEC-0902"].tags
    assert_equal %w[ prov:declarado tipo:entrega ], documents["WIN-0901"].tags.grep_v(/\A(?:proj|goal):/)
  end

  test "writes an original's artifact and its stored text, a decision's reasons and a win's result" do
    meeting = documents["SRC-0901"]
    assert_equal "Reunião da obra", meeting.title
    assert meeting.content.start_with?("Reunião da obra\n\nCaio-demo mostrou o **cronograma**")
    assert_includes meeting.content, file_fixture("reuniao-da-obra.md").read.strip

    assert_includes documents["DEC-0901"].content, I18n.t("decisions.superseded_by", code: "DEC-0902")
    assert_includes documents["DEC-0901"].content, "Decidido por:"
    assert_includes documents["WIN-0901"].content, "Estoque do moinho para o mês inteiro"
  end

  test "leaves out a discarded original, and one with no text to send" do
    acting_as(:owner) { originals(:slack_forno).discard(reason: "duplicado do canal") }
    photo = acting_as(:owner) { Original.capture(io: StringIO.new("\x89PNG fake"), filename: "vitrine.png") }

    assert_not documents.key?("SRC-0904")
    assert_not documents.key?(photo.code)
  end

  test "keeps unicode text, the line separators included, and signs it" do
    text = "Pão de queijo\u2028da heitor-demo\u2029com polvilho\u0085azedo"
    original = acting_as(:owner) { Original.capture(io: StringIO.new(text), filename: "nota-receita.md") }

    document = documents[original.code]
    assert_equal text, document.content
    assert_match(/\A\h{64}\z/, document.signature)
  end

  test "changes the signature when the text, the tags or the bank change, and only then" do
    before = documents
    assert_equal before.transform_values(&:signature), documents.transform_values(&:signature), "rebuilt the same"

    acting_as(:owner) { wins(:farinha).revise(impact: "Pão todo dia no Natal") }
    acting_as(:owner) { originals(:manual_forno).reclassify(reference: false) }
    after = documents

    assert_equal %w[ SRC-0905 WIN-0901 ], before.keys.reject { before[it].signature == after[it].signature }.sort
  end

  test "skips a stored file that is a symlink, and never reads what it points to" do
    secret = Rails.root.join("tmp", "memory-corpus-#{SecureRandom.hex(4)}.md").tap { it.write("segredo-fora-do-cofre") }
    original = acting_as(:owner) { Original.capture(io: StringIO.new("anotação do forno #{SecureRandom.hex(4)}"), filename: "forno-nota.md") }
    path = ActiveStorage::Blob.service.path_for(original.file.blob.key)
    File.delete(path)
    File.symlink(secret, path)

    corpus = Memory::Corpus.new

    assert_not corpus.documents.map(&:id).include?(original.code)
    assert corpus.documents.none? { it.content.include?("segredo-fora-do-cofre") }
    assert_equal [ original.code ], corpus.skipped
  ensure
    File.delete(path) if path && File.symlink?(path)
    secret&.delete if secret&.exist?
  end

  test "keeps an artifact's text, but not the file, when the stored file is a symlink" do
    secret = Rails.root.join("tmp", "memory-corpus-#{SecureRandom.hex(4)}.md").tap { it.write("segredo-fora-do-cofre") }
    original = acting_as(:owner) { Original.capture(io: StringIO.new("ata #{SecureRandom.hex(4)}"), filename: "reuniao-fornecedor.md") }
    acting_as(:owner) { Artifact.write(original:, kind: "reuniao", title: "Reunião com o moinho", summary: "Preço da farinha mantido.") }
    path = ActiveStorage::Blob.service.path_for(original.file.blob.key)
    File.delete(path)
    File.symlink(secret, path)

    corpus = Memory::Corpus.new
    document = corpus.documents.find { it.id == original.code }

    assert_equal "Reunião com o moinho\n\nPreço da farinha mantido.", document.content
    assert_equal [ original.code ], corpus.skipped
  ensure
    File.delete(path) if path && File.symlink?(path)
    secret&.delete if secret&.exist?
  end

  private
    def documents
      Memory::Corpus.new.documents.index_by(&:id)
    end
end
