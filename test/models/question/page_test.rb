require "test_helper"

# A question's page (D-09; the owner's pick L of `pergunta`): the question and its thread read as agent text, the
# records its context names, its place among its run's open questions and the item that comes next.
class Question::PageTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "reads the question and its thread as agent text, each message with its side" do
    question = questions(:empreiteiro)
    acting_as(:owner) { question.reply("É o da obra vizinha, não a TASK-0902.") }
    page = Question::Page.new("ASK-0901")

    assert_equal question, page.question
    assert_equal "Quem é \"o empreiteiro\"?", page.text.sections.sole.blocks.sole.lines.sole.sole.text
    assert_equal %w[ agent owner ], page.thread.map(&:author)
    assert_kind_of AgentText, page.thread.last.text
    assert_equal %w[ TASK-0902 ], page.thread.last.text.codes
  end

  test "finds the question by any accepted form of its code, and raises for none" do
    assert_equal "ASK-0901", Question::Page.new("ask-901").question.code
    assert_raises(ActiveRecord::RecordNotFound) { Question::Page.new("ASK-9999") }
  end

  test "names the records its context carries, and the codes Brain does not hold" do
    questions(:empreiteiro).update_column(:context, [ "TASK-0902", "SRC-0001" ])
    context = Question::Page.new("ASK-0901").context

    assert_equal %w[ TASK-0902 SRC-0001 ], context.map(&:code)
    assert_equal "Encomendar o forno novo", context.first.record.title
    assert_nil context.last.record
  end

  test "lists only the codes of its context, never a permission's allow rule" do
    questions(:empreiteiro).update_columns(kind: "permissao", context: [ "TASK-0902", "allow:Bash(ls)" ])

    assert_equal %w[ TASK-0902 ], Question::Page.new("ASK-0901").context.map(&:code)
  end

  test "gives the title, how it was applied and why it was dropped cleaned of escapes and odd line breaks" do
    questions(:empreiteiro).update_columns(text: "Quem\e[31m assina\u2028hoje\u0085?", how: "Na TASK-0902\e[2J.",
      drop_reason: "já\u2028decidido\e]0;x\a")
    page = Question::Page.new("ASK-0901")

    assert_equal "Quem assina hoje ?", page.title
    assert_equal %w[ TASK-0902 ], page.how.codes
    assert_equal "já decidido", page.drop_reason
  end

  test "places an open question among the open questions of its run, and an answered one nowhere" do
    asked = acting_as(:agent) { Question.ask(text: "Quem traz a lenha?", run: "run-0901", **provenance_of(:agent)) }
    alone = acting_as(:agent) do
      Question.ask(text: "De outro run?", run: "run-0902", **provenance_of(:agent))
      Question.ask(text: "Sem run?", run: nil, **provenance_of(:agent))
    end

    assert_equal [ 1, 2 ], Question::Page.new("ASK-0901").position
    assert_equal [ 2, 2 ], Question::Page.new(asked.code).position
    assert_equal [ 1, 1 ], Question::Page.new(alone.code).position
    assert_nil Question::Page.new("ASK-0902").position
  end

  test "links the source only when Brain holds the original, and says what comes next" do
    assert_nil Question::Page.new("ASK-0901").source_path

    questions(:empreiteiro).update_column(:source, "SRC-0901")
    assert_equal "/documentos/SRC-0901", Question::Page.new("ASK-0901").source_path
    # The permission question Brain recorded from a denial (ASK-0904) is open after it in the queue.
    assert_equal "ASK-0904", Question::Page.new("ASK-0901").next_item.code
    assert_nil Question::Page.new("ASK-0904").next_item
    assert_equal "PROP-0901", Question::Page.new("ASK-0902").next_item.code
  end

  test "knows whether the question can be resumed, and the run that resumed it last" do
    page = Question::Page.new("ASK-0904")

    assert page.resumable?, "its run (run-9107) holds a session of a connected, restrictable agent"
    assert_nil page.resume_run
    resumed = Question::Page.new("ASK-0902")
    assert resumed.resumable?
    assert_equal runs(:resumed_agent), resumed.resume_run
    assert_not Question::Page.new("ASK-0901").resumable?, "asked in the owner's own session: no session to resume"
  end

  test "gives the question's history from its events, in order" do
    question = questions(:empreiteiro)
    acting_as(:agent) { question.reply("Mais contexto.", **provenance_of(:agent)) }
    acting_as(:owner) { question.respond(answer: "caio-demo") }

    assert_equal %w[ question_replied question_answered ], Question::Page.new("ASK-0901").events.map(&:action)
  end

  test "reads a long thread in the same number of queries as a short one" do
    question = questions(:empreiteiro)
    read = -> { Question::Page.new("ASK-0901").then { [ it.text, it.thread, it.context, it.position ] } }
    acting_as(:agent) { question.reply("Olhei a TASK-0902.", **provenance_of(:agent)) }

    before = queries_in { read.call }
    acting_as(:agent) { 3.times { question.reply("TASK-0901 e TASK-0905, mensagem #{it}", **provenance_of(:agent)) } }

    assert_equal before, queries_in { read.call }
  end
end
