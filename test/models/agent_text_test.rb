require "test_helper"

# Agent text is untrusted (E-22, M-06, U13; Brain 2's briefHtml): read into sections, lists and pieces of text, with
# tags only for the codes that name records Brain holds, their title and status from the record, and a line with a
# code span left open kept as the agent wrote it.
class AgentTextTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "reads ## sections, lists and paragraphs, and drops a leading # title" do
    text = AgentText.new("# Resumo\nAbertura do dia.\n\n## Hoje\n- primeira\n- segunda\n\n## Depois\n1. um\n2) dois\n\nfecho")

    assert_equal [ nil, "Hoje", "Depois" ], text.sections.map { it.title&.map(&:text)&.join }
    assert_equal [ [ "Abertura do dia." ] ], text.sections.first.blocks.first.lines.map { it.map(&:text) }
    assert_equal [ false, [ "primeira", "segunda" ] ], list_of(text.sections.second)
    assert_equal [ true, [ "um", "dois" ] ], list_of(text.sections.third)
    assert_equal "fecho", text.sections.third.blocks.second.lines.sole.sole.text
    assert_equal 2, text.titled_sections.size
  end

  test "keeps a line under a list item in that item, and leaves out empty sections" do
    text = AgentText.new("## Vazia\n\n## Hoje\n- TASK-0908 atrasada\n  porque falta a Marina-demo\n### detalhe\ntexto")

    assert_equal [ "Hoje" ], text.titled_sections.map { it.title.sole.text }
    list, label, paragraph = text.sections.sole.blocks
    assert_equal 2, list.items.sole.size
    assert_equal [ "detalhe", "texto" ], [ label.line.sole.text, paragraph.lines.sole.sole.text ]
  end

  test "tags a code that names a record with the record's title, status and page" do
    pieces = AgentText.new("TASK-0908 atrasada, PROJ-92.2 e ASK-0901 (GOAL-91)").sections.sole.blocks.sole.lines.sole
    tags = pieces.grep(AgentText::Tag).index_by(&:code)

    assert_equal %w[ TASK-0908 PROJ-92.2 ASK-0901 GOAL-91 ], tags.keys
    assert_equal [ tasks(:cardapio).title, "venceu há 2d", :late, "/tarefas/TASK-0908" ], tags["TASK-0908"].to_h.values_at(:title, :status, :tone, :path)
    assert_equal [ "venceu há 1d", :late, "/planejamento/PROJ-92.2" ], tags["PROJ-92.2"].to_h.values_at(:status, :tone, :path)
    assert_equal [ questions(:empreiteiro).text, "aberta", nil, "/revisao/ASK-0901" ], tags["ASK-0901"].to_h.values_at(:title, :status, :tone, :path)
    assert_equal goals(:sem_sustos).title, tags["GOAL-91"].title
  end

  test "shows a blocked task as blocked" do
    tag = AgentText.new("TASK-0902").sections.sole.blocks.sole.lines.sole.sole

    assert_equal [ "bloqueada", :blocked ], [ tag.status, tag.tone ]
  end

  test "keeps a code no record holds, or with no page, as the text the agent wrote" do
    pieces = AgentText.new("TASK-9999, FOCUS-0001 e task-0908 em minúsculas").sections.sole.blocks.sole.lines.sole

    assert_equal [ "TASK-9999, FOCUS-0001 e ", "TASK-0908", " em minúsculas" ], pieces.map { it.try(:text) || it.code }
    assert_equal [ AgentText::Text, AgentText::Tag, AgentText::Text ], pieces.map(&:class)
  end

  test "reads a code span as code, and a whole code in one as its tag" do
    pieces = AgentText.new("rode `<b>x</b>` e veja `TASK-0901`").sections.sole.blocks.sole.lines.sole

    assert_equal [ AgentText::Text, AgentText::Code, AgentText::Text, AgentText::Tag ], pieces.map(&:class)
    assert_equal "<b>x</b>", pieces.second.text
  end

  test "keeps a line with a code span left open as plain text, and the rest renders" do
    text = AgentText.new(file_fixture("agent_text/malformed.md").read)
    hoje, amanha = text.titled_sections
    items = hoje.blocks.sole.items.map(&:sole)

    assert_equal [ AgentText::Text ], items.first.map(&:class)
    assert_equal "`TASK-0908 sem fechar o código", items.first.sole.text
    assert_equal [ AgentText::Tag, AgentText::Text, AgentText::Code, AgentText::Text ], items.second.map(&:class)
    assert_equal "crase vazia `` e mais nada", items.third.sole.text
    assert_equal [ "dupla com ` dentro" ], items.fourth.grep(AgentText::Code).map(&:text)
    assert_equal "```", amanha.blocks.first.lines.sole.sole.text
    assert_equal [ AgentText::Tag ], amanha.blocks.second.items.sole.sole.grep(AgentText::Tag).map(&:class)
  end

  test "strips terminal escapes, control characters and bidi overrides, and breaks lines on U+2028, U+0085 and U+2029" do
    text = AgentText.new(file_fixture("agent_text/untrusted.md").read)
    preamble = text.sections.first.blocks
    words = preamble.flat_map { it.lines.flatten.map(&:text) }

    assert_equal [ "<script>alert(\"brief\")</script> Bom dia, <b>equipe</b> & <img src=x onerror=alert(1)>", "vermelho e link fim",
      "linha", "separada", "próxima" ], words.first(5)
    assert_equal [ "parágrafo novo" ], preamble.second.lines.map { it.sole.text }
    assert_no_match(/[\e\a\u0000\u202e\u2028\u2029\u0085]/, words.join)
  end

  test "keeps the agent's markup as text, never as markup" do
    text = AgentText.new(file_fixture("agent_text/untrusted.md").read)
    hoje = text.titled_sections.sole

    assert_equal "Hoje <i>em itálico</i>", hoje.title.sole.text
    assert_includes hoje.blocks.sole.items.second.sole.map { it.try(:text) }, "[clique](javascript:alert(1)) e TASK-9999, que não existe"
  end

  test "falls back to the whole text as plain lines when reading it fails" do
    text = BrokenAgentText.new("## Hoje\n- TASK-0908 `x`\n\n<b>fim</b>")

    assert_equal [ nil ], text.sections.map(&:title)
    assert_equal [ "## Hoje", "- TASK-0908 `x`", "<b>fim</b>" ], text.sections.sole.blocks.sole.lines.map { it.sole.text }
  end

  test "gives the whole text as one clean line for a title" do
    assert_equal "Quem assina hoje ? Fim.", AgentText.new("Quem\e[31m assina\u2028hoje\u0085?\n\n\u202eFim.", tags: {}).line
    assert_equal "", AgentText.new(nil, tags: {}).line
  end

  test "reads nothing from an empty or missing text" do
    assert_empty AgentText.new(nil).sections
    assert_empty AgentText.new(" \n\u2028\n").sections
  end

  test "asks the database once per kind of record, however many codes" do
    one = queries_in { AgentText.new("TASK-0908") }
    many = queries_in { AgentText.new("TASK-0908 TASK-0901 TASK-0902 TASK-0905 TASK-9999") }

    assert_equal one, many
  end

  test "reads several texts together, their codes looked up in one pass" do
    one = queries_in { AgentText.read_all([ "TASK-0908" ]) }
    texts = nil
    many = queries_in { texts = AgentText.read_all([ "TASK-0908 e `TASK-0901`", "nada aqui", "TASK-0902 e TASK-9999" ]) }

    assert_equal one, many
    assert_equal [ %w[ TASK-0908 TASK-0901 ], [], %w[ TASK-0902 TASK-9999 ] ], texts.map(&:codes)
    tags = texts.flat_map { it.sections.flat_map(&:blocks).flat_map(&:lines).flatten }.grep(AgentText::Tag)
    assert_equal [ [ "TASK-0908", "Fechar o cardápio de Natal" ], [ "TASK-0901", "Conferir o forno a lenha" ], [ "TASK-0902", "Encomendar o forno novo" ] ],
      tags.map { [ it.code, it.title ] }
    assert_equal "TASK-0902 e TASK-9999", texts.third.sections.sole.blocks.sole.lines.sole.map { it.try(:code) || it.text }.join
  end

  test "loses to an escape no more than its line, whether or not it ends" do
    [ "\e]0;título some", "\e]", "\e]0;" ].each do |escape|
      assert_equal "Antes O forno", AgentText.new("Antes#{escape}\n\nO forno").line, escape.dump
      assert_equal "Antes O forno e depois", AgentText.new("Antes#{escape}\u2028O forno\a e depois").line, escape.dump
    end
    assert_equal "Antes e depois", AgentText.new("Antes\e]0;a\a e\e]b\e\\ depois").line
  end

  test "reads a long text of many codes in a moment, with accents or not" do
    started = Process.clock_gettime(Process::CLOCK_THREAD_CPUTIME_ID)
    AgentText.new("#{"é" * 200} TASK-0901 " * 3_000).sections

    assert_operator Process.clock_gettime(Process::CLOCK_THREAD_CPUTIME_ID) - started, :<, 1.5
  end

  private
    def list_of(section)
      list = section.blocks.grep(AgentText::List).sole
      [ list.ordered, list.items.map { it.sole.sole.text } ]
    end

    class BrokenAgentText < AgentText
      private
        def parse
          raise "boom"
        end
    end
end
