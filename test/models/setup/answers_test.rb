require "test_helper"

# Sobre você, answered (P8-04b): what he wrote is one original and each document another, with where it came from, and his
# profile stays as it was.
class Setup::AnswersTest < ActiveSupport::TestCase
  test "keeps the answers as one original and each document as another, and leaves the profile alone" do
    acting_as(:owner) { Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save }

    assert_no_difference -> { Event.where(eventable_type: "Profile").count } do
      assert_empty answer(work: "Cuido da padaria\r\ne da obra", now: "Abrir o segundo ponto", files: [ upload("descricao.md", "Sócio-padeiro") ]).errors
    end
    document, words = Setup::Answers.originals.to_a
    assert_equal [ "Sócio-padeiro", "descricao.md" ], [ document.file.download.force_encoding("UTF-8"), document.file.filename.to_s ]
    assert_equal "# Sobre você, na Configuração\n\n## O que você faz?\n\nCuido da padaria\ne da obra\n\n## O que importa agora?\n\nAbrir o segundo ponto\n",
      words.file.download.force_encoding("UTF-8")
    assert_equal 1, Event.where(action: "setup_given").count, "one record for what he sent together"
    assert_equal [ [ "configuração: sobre", "doc", "owner" ] ] * 2, [ document, words ].map { it.events.sole.then { |event| [ event.source, event.prov, event.presence ] } }
    assert_nil Profile.current.about
  end

  test "settles the step by an original of it or by the profile's own text, and by no other" do
    settled = -> { Setup.new.settled?(Setup::Answers.step) }
    assert_not settled.call, "the fixtures' originals are not this step's"
    acting_as(:agent) { Original.note(text: "Um texto do agente", prov: "doc", source: Setup::Answers.step.source) }
    assert_not settled.call, "nor is what an agent wrote"

    answer(work: "Cuido da padaria")
    assert settled.call
    acting_as(:owner) { Setup::Answers.originals.first.discard(reason: "engano") }
    assert_not settled.call
    acting_as(:owner) { Profile.current.revise(name: "Você (demo)", about: "Padeiro") }
    assert settled.call
  end

  test "sends the same again with nothing new, and brings back what he had discarded" do
    2.times { assert_empty answer(work: "Cuido da padaria", files: [ upload("a.md", "um") ]).errors }
    assert_equal 2, Setup::Answers.originals.count

    acting_as(:owner) { Setup::Answers.originals.each { it.discard(reason: "engano") } }
    answer(work: "Cuido da padaria", files: [ upload("a.md", "um") ])
    assert_equal 2, Setup::Answers.originals.count
  end

  test "counts a document Brain already had as given here, alone, beside a new one and sent twice" do
    known, other = %w[ um outro ].map { |text| acting_as(:agent) { Original.capture(io: StringIO.new(text), filename: "#{text}.md", source: "SRC-0901") } }
    task = acting_as(:owner) { Setup::Skip.new(Setup::Answers.step).open }

    assert_no_difference(-> { Original.count }) { assert_not_predicate answer(files: [ upload("de-novo.md", "um") ]), :captured? }
    assert_equal [ known ], Setup::Answers.originals.to_a
    assert Setup.new.settled?(Setup::Answers.step)
    assert_equal [ known.code ], task.events.where(action: "task_closed").sole.particulars["documents"]

    assert_predicate answer(files: [ upload("a.md", "novo"), upload("b.md", "outro") ]), :captured?
    given = [ known.code, Original.last.code, other.code ]
    assert_equal given, Setup::Answers.originals.pluck(:code), "in the order he gave them"
    assert_no_difference(-> { Event.count }) { answer(files: [ upload("a.md", "novo"), upload("c.md", "um") ]) }
    assert_equal given, Setup::Answers.originals.pluck(:code)
  end

  test "has an undo and a redo of what he gave, which leave the document and its own undo alone" do
    known = acting_as(:owner) { Original.capture(io: StringIO.new("um"), filename: "um.md") }
    captured = known.events.sole
    answer(files: [ upload("um.md", "um") ])
    assert_predicate captured, :undoable?

    given = Event.where(action: "setup_given").sole
    back = acting_as(:owner) { given.undo }.sole
    assert_empty Setup::Answers.originals
    acting_as(:owner) { back.undo }
    assert_equal [ known ], Setup::Answers.originals.to_a
    assert_predicate known.reload, :inbox?
  end

  test "records what he gave for him alone, never for an agent or an unattended run" do
    %i[ agent unattended ].each do |who|
      assert_raises(Brain::Error, who.to_s) { acting_as(who) { Setup::Given.record(Setup::Answers.step, [ Original.first ]) } }
    end
    assert_empty Setup::Answers.originals
  end

  test "refuses nothing at all, a text or a list too long, and a file that is empty or too large, and keeps nothing" do
    long, max = "a" * (Setup::Answers::LIMIT + 1), Setup::Answers::FILE_BYTES
    large = upload("grande.pdf", "x").tap { |file| file.define_singleton_method(:size) { max + 1 } }

    assert_no_difference [ -> { Original.count }, -> { Event.count } ] do
      assert_equal({ nothing: "Escreva sobre você ou envie um documento, ou pule este passo" }, answer(work: " \u2028\u2029\u0085\n").errors)
      assert_equal({ people: "Use até 3000 caracteres", files: "Escolha os documentos de novo: o navegador não os guarda." },
        answer(people: long, files: [ upload("a.md", "um") ]).errors)
      assert_equal({ files: "“vazio.md” está vazio. Escolha outro documento." }, answer(work: "a", files: [ upload("vazio.md", "") ]).errors)
      assert_equal({ files: "“grande.pdf” passa de 32 MB, e o Brain não o leria. Escolha um menor." }, answer(files: [ large ]).errors)
      assert_equal({ files: "Envie até 5 documentos por vez" }, answer(files: Array.new(6) { upload("#{it}.md", it.to_s) }).errors)
    end
    assert_empty answer(people: "a" * Setup::Answers::LIMIT).errors
    assert_empty answer.errors, "with something kept, Continuar asks for nothing more"
  end

  test "closes the task a skip had left" do
    task = acting_as(:owner) { Setup::Skip.new(Setup::Answers.step).open }
    answer(work: "Cuido da padaria")

    assert_equal "fechada", task.reload.status
    assert_equal Setup::Answers.originals.pluck(:code), task.events.where(action: "task_closed").sole.particulars["documents"]
  end

  test "closes the task with the newest documents a close takes" do
    task = acting_as(:owner) { Setup::Skip.new(Setup::Answers.step).open }
    originals = acting_as(:owner) { Array.new(21) { |n| Original.capture(io: StringIO.new("doc #{n}"), filename: "#{n}.md") } }
    acting_as(:owner) { Setup::Given.record(Setup::Answers.step, originals) }
    answer

    assert_equal originals.last(20).map(&:code), task.events.where(action: "task_closed").sole.particulars["documents"]
  end

  private
    def answer(**given)
      Setup::Answers.new(**given).tap { |answers| acting_as(:owner) { answers.save } }
    end

    def upload(name, content)
      file = Tempfile.new.tap { it.binmode.write(content) && it.rewind }
      ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: name)
    end
end
