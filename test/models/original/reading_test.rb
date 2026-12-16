require "test_helper"

# The reader (E-17; the owner's pick C of `leitor`): one document under its Original and Resumo tabs, beside what came
# out of it and what it is linked to. Only plain text is read from a file, and it comes out without terminal escapes or
# controls; anything else is never rendered.
class Original::ReadingTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "opens a processed document on its summary and one in the inbox on its original, unless asked" do
    assert_equal "resumo", Original::Reading.new("SRC-0901").tab
    assert_equal "original", Original::Reading.new("SRC-0904").tab
    assert_equal "original", Original::Reading.new("SRC-0901", tab: "original").tab
    assert_equal "resumo", Original::Reading.new("SRC-0901", tab: "../etc").tab
  end

  test "finds the original by its code, and nothing by another" do
    assert_equal "SRC-0901", Original::Reading.new("src-901").code
    assert_raises(ActiveRecord::RecordNotFound) { Original::Reading.new("SRC-9999") }
    assert_raises(ActiveRecord::RecordNotFound) { Original::Reading.new("TASK-0901") }
  end

  test "reads one document: its summary's title and date, the agent's summary, its people and projects" do
    reading = Original::Reading.new("SRC-0901")

    assert_equal [ "Reunião da obra", Date.new(2026, 12, 10) ], [ reading.title, reading.date ]
    assert_kind_of AgentText, reading.summary
    assert_equal %w[ Caio-demo Marina-demo ], reading.people.map(&:name)
    assert_equal [ Original::Reading::ProjectLink.new(code: "PROJ-91", title: "Reforma da loja") ], reading.projects

    inbox = Original::Reading.new("SRC-0904")
    assert_equal [ "slack-forno-e-farinha.md", nil, [], [] ], [ inbox.title, inbox.summary, inbox.people, inbox.projects ]
  end

  test "lists what came out of the original, by kind, in code order" do
    decisions(:forno_misto).update!(source: "SRC-0901")
    tasks(:orcamento_forno).update!(source: "SRC-0901")
    questions(:empreiteiro).update!(source: "SRC-0901")

    facts = Original::Reading.new("SRC-0901").facts

    assert_equal %i[ decisions tasks questions ], facts.keys
    assert_equal [ "DEC-0902", "Usar um forno misto, a lenha e a gás", "observado" ], facts[:decisions].first.to_h.values
    assert_equal [ "TASK-0903" ], facts[:tasks].map(&:code)
    assert_equal [ "Quem é \"o empreiteiro\"?" ], facts[:questions].map(&:title)
    assert_empty Original::Reading.new("SRC-0902").facts
  end

  test "reads the extracted text, or the file's own text when it is plain text" do
    assert_match(/\A# Reunião da obra \(demo\)/, Original::Reading.new("SRC-0901").text)

    pdf = capture("%PDF-1.7 bytes", filename: "orcamento.pdf", extracted_text: "Total: R$ 18.400,00")
    assert_equal "Total: R$ 18.400,00", Original::Reading.new(pdf.code).text
  end

  test "never reads a web page, an image, a file that runs or a file too large for the reader" do
    page = capture("<script>alert(1)</script>", filename: "pagina.html")
    image = capture("GIF89a", filename: "vitrine.gif")
    large = capture("x" * (Original::Reading::TEXT_BYTES + 1), filename: "log-do-forno.txt")
    audio = capture("bytes", filename: "recado.m4a")
    script = capture("#!/bin/sh\necho oi", filename: "instalar.sh")

    assert_equal [ nil, :not_text ], [ Original::Reading.new(page.code).text, Original::Reading.new(page.code).no_text_reason ]
    assert_equal [ nil, :not_text ], [ Original::Reading.new(image.code).text, Original::Reading.new(image.code).no_text_reason ]
    assert_equal [ nil, :too_large ], [ Original::Reading.new(large.code).text, Original::Reading.new(large.code).no_text_reason ]
    assert_equal :transcription, Original::Reading.new(audio.code).no_text_reason
    assert_equal [ nil, :executable ], [ Original::Reading.new(script.code).text, Original::Reading.new(script.code).no_text_reason ]
  end

  test "strips terminal escapes and controls from the original's text, and keeps its lines" do
    note = capture("\e[31mvermelho\e[0m\u202E ao contrário\u2028linha\u0000 nova\r\nfim", filename: "nota.md")

    assert_equal "vermelho ao contrário\nlinha nova\nfim", Original::Reading.new(note.code).text
  end

  test "says the file is missing when it left its folder" do
    File.delete(Original::InFolder.new(originals(:reuniao_obra)).path)
    reading = Original::Reading.new("SRC-0901")

    assert_nil reading.text
    assert_equal :missing, reading.no_text_reason
    assert reading.in_folder.missing?
  end

  private
    def capture(content, filename:, **options)
      acting_as(:owner) { Original.capture(io: StringIO.new(content), filename:, **options) }
    end
end
