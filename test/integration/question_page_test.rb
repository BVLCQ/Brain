require "test_helper"

# A question's page in Revisão (D-09, spec/04 §4; the owner's pick L of `pergunta`): the conversation with the agent,
# its steps folded into one row, the owner's messages as bubbles and the question pinned at the bottom with its options,
# each an answer in one click (P3-08), escaped, on the bakery.
class QuestionPageTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, QueryCounting

  test "asks for the owner's session before showing a question" do
    get question_path("ASK-0901")

    assert_response :unauthorized
  end

  test "shows an open question: the folded steps, the thread and the card with its options" do
    sign_in_as_owner
    get question_path("ASK-0901")

    assert_response :success
    assert_select "h1", count: 1, text: "ASK-0901 · “Quem é [\"]o empreiteiro[\"]?” (2 caracteres marcados entre [ ])"
    assert_select "header p", text: "Pergunta do agente · espera você"
    assert_select "[data-conversation]" do
      assert_select "p", text: /Perguntou sex 11\/12\s+· fonte:\s+SRC-0001\s+\[observado\]/
      assert_select "details[data-steps] summary", text: "Consultou 1 registro"
      assert_select "details[data-steps] li[data-context=SRC-0001]", text: /não está no Brain/
      assert_select "[data-message=agent] [data-agent-text]", text: "Citado em três reuniões da obra sem nome. É o caio-demo, da reforma?"
      assert_select "[data-question-text]", count: 0
    end
    assert_select "section[data-question-card][aria-label=?]", "Pergunta do agente" do
      assert_select ".badge", text: "identidade"
      assert_select "[data-position]", text: "1 de 1"
      assert_select "[data-agent-text]", text: "Quem é \"o empreiteiro\"?"
      assert_equal [ "A “caio-demo”", "B “outra pessoa”", "C “não sei”", "D Outra coisa responder com as suas palavras" ],
        css_select("li[data-option] button[data-command^=answer-option], li[data-option] summary").map { it.text.squish }
      assert_select "a[href=?]", "/revisao", text: "Pular por agora"
      assert_select "[data-gate-rule]", text: "Responda com uma das opções ou com as suas palavras."
    end
    assert_no_broken_text
  end

  test "makes each option an answer in one click: its letter is its key, and it carries the gate's ticket for that answer" do
    sign_in_as_owner
    get question_path("ASK-0901")

    %w[ caio-demo outra\ pessoa não\ sei ].each_with_index do |option, index|
      assert_select "li[data-option=?] form[action=?][method=post]", option, "/revisao/ASK-0901/resposta" do
        assert_select "input[name=answer][value=?]", option
        assert_select "input[name='gate[ticket]']"
        assert_select "button[data-command=answer-option][aria-keyshortcuts=?]", %w[ a b c ][index]
      end
    end
    assert_select "li[data-option=free] summary[aria-keyshortcuts=d]"
    assert_select "li[data-option=free] form[action=?] textarea[name=answer][required]", "/revisao/ASK-0901/resposta"
    assert_select "li[data-option=free] form input[name='gate[ticket]']", count: 0
    assert_select "[data-question-card] footer form[action=?] button[data-command=question-drop][aria-keyshortcuts=x]", "/revisao/ASK-0901/descarte", text: "Descartar"
    assert_select "form[data-question-composer][action=?] textarea[name=body][required]", "/revisao/ASK-0901/mensagens"
    assert_select "form[action=?][method=post]", "/revisao/ASK-0901/resposta", count: 4
  end

  test "offers Desfazer a resposta (u) and Descartar once answered, and neither once the agent applied it" do
    sign_in_as_owner
    get question_path("ASK-0902")

    assert_select "[data-after]" do
      assert_select "form[action=?] input[name=_method][value=delete]", "/revisao/ASK-0902/resposta"
      assert_select "form[action=?] button[data-command=answer-retract][aria-keyshortcuts=u]", "/revisao/ASK-0902/resposta", text: "Desfazer a resposta"
      assert_select "form[action=?] button[data-command=question-drop]", "/revisao/ASK-0902/descarte"
    end
    assert_select "form[data-question-composer]"

    acting_as(:agent) { questions(:farinha_centeio).apply(how: "o teste usa a farinha integral", **provenance_of(:agent)) }
    get question_path("ASK-0902")
    assert_select "[data-after]"
    assert_select "[data-after] form, form[data-question-composer]", count: 0
  end

  test "counts the open questions of the same agent run" do
    acting_as(:agent) { Question.ask(text: "Quem é o fornecedor da lenha?", run: "run-0901", **provenance_of(:agent)) }
    sign_in_as_owner

    get question_path("ASK-0901")
    assert_select "[data-position]", text: "1 de 2"
    get question_path("ASK-0001")
    assert_select "[data-position]", text: "2 de 2"
    assert_select "[data-question-card] li[data-option]", count: 1, text: /Outra coisa/
  end

  test "shows the owner's messages as bubbles and the records the context names" do
    question = questions(:empreiteiro)
    question.update_column(:context, [ "SRC-0901", "TASK-0902" ])
    acting_as(:owner) { question.reply("Acho que é o empreiteiro da obra vizinha.") }
    acting_as(:agent) { question.reply("Então crio uma pessoa nova ligada só à TASK-0902?", **provenance_of(:agent)) }
    sign_in_as_owner
    get question_path(question.code)

    assert_equal %w[ agent owner agent ], css_select("[data-message]").map { it["data-message"] }
    assert_select "[data-message=owner] .b-theirs-box", text: /Você: Acho que é o empreiteiro da obra vizinha./
    assert_select "[data-message=agent] a.b-code[data-agent-tag=TASK-0902][href=?]", "/tarefas/TASK-0902"
    assert_select "details[data-steps]" do
      assert_select "summary", text: "Consultou 2 registros"
      assert_select "li[data-context=TASK-0902] a.b-code[href=?]", "/tarefas/TASK-0902"
      assert_select "li[data-context=TASK-0902]", text: /Encomendar o forno novo/
    end
  end

  test "shows an answered question without the card, with what comes next in the queue" do
    sign_in_as_owner
    get question_path("ASK-0905")

    assert_select "header p", text: "Pergunta do agente · respondida; o agente aplica a seguir"
    assert_select "[data-question-card]", count: 0
    assert_select "[data-question-text]", text: "A sonia-demo da nota fiscal é a sócia da padaria?"
    assert_select "[data-message=answer]", text: /sim/
    assert_select "details[data-applied] summary", text: "Guardou a resposta"
    assert_select "[data-resume-run]", count: 0
    assert_select "[data-after]" do
      assert_select "a[href=?]", "/revisao/PROP-0901", text: "Próximo da fila: PROP-0901"
      assert_select "a[href=?]", "/revisao", text: "Voltar à Revisão"
      assert_select "form[action$='/retomada']", 0, "nothing resumes a question asked in the owner's own session"
    end
    assert_select "[data-note]", text: "O agente aplica a resposta e grava como aplicou. O Auto-sync pode perguntar, mas nunca responde."
  end

  test "shows a question the agent's session was resumed for: what the run did, live, and Retomar agora" do
    sign_in_as_owner
    get question_path("ASK-0902")

    assert_select "details[data-applied] summary", text: "Retomou a sessão · aplicando"
    assert_select "[data-resume-run=run-9107] #run_9107[data-controller=live-job]"
    assert_select "[data-after] form[action=?] [aria-keyshortcuts=r]", question_resumption_path("ASK-0902"), text: "Retomar agora"
    assert_select "[data-note]", text: "Ao responder, o agente retoma a sessão e aplica na hora, gravando como aplicou. O Auto-sync pode perguntar, mas nunca responde."
  end

  test "answers a resumable permission question through Retomada, each option in one click" do
    sign_in_as_owner
    get question_path("ASK-0904")

    assert_select "[data-question-card] li[data-option='liberar sempre'] form[action=?]", question_resumption_path("ASK-0904")
    assert_select "[data-question-card] li[data-option='não liberar'] form[action=?]", question_resumption_path("ASK-0904")
    assert_select "form[action=?] textarea#question-free-answer", question_resumption_path("ASK-0904")
    assert_select "span.badge", text: "permissão"
    assert_select "[data-steps]", 0, "the allow rule is not a record the agent consulted"
    assert_select "[data-note]", text: "Ao responder, o agente retoma a sessão e aplica na hora, gravando como aplicou. O Auto-sync pode perguntar, mas nunca responde."
  end

  test "says how an applied answer was applied, its codes linked, and why a dropped question was dropped" do
    question = questions(:farinha_centeio)
    acting_as(:agent) { question.apply(how: "TASK-0905 ganhou a farinha integral", **provenance_of(:agent)) }
    sign_in_as_owner

    get question_path(question.code)
    # Answered through a resume (its run, run-9107), so the fold says the session was resumed and the answer applied.
    assert_select "details[data-applied]", text: /Retomou a sessão e aplicou\s+TASK-0905\b.*ganhou a farinha integral/
    assert_select "[data-applied] [data-how] a.b-code[href=?]", "/tarefas/TASK-0905", text: /TASK-0905/
    assert_select "[data-history] li", count: 1, text: /aplicou a resposta de ASK-0902/i

    get question_path("ASK-0903")
    assert_select "[data-dropped]", text: "Descartada: “já decidimos abrir só até o meio-dia”"
    assert_select "[data-question-card], [data-steps]", count: 0
  end

  test "lists the codes a permission question carries, never its allow rule" do
    questions(:empreiteiro).update_columns(kind: "permissao", context: [ "TASK-0902", "allow:Bash(ls)" ])
    sign_in_as_owner
    get question_path("ASK-0901")

    assert_equal %w[ TASK-0902 ], css_select("[data-context]").map { it["data-context"] }
    assert_not_includes response.body, "allow:Bash(ls)"
  end

  test "answers 404 for a question that does not exist" do
    sign_in_as_owner
    get question_path("ASK-9999")

    assert_response :not_found
  end

  test "escapes the question and the thread, and strips terminal escapes" do
    question = acting_as(:agent) do
      Question.ask(text: "<b>Quem</b> assina?", options: [ "<i>eu</i>" ], **provenance_of(:agent)).tap do
        it.reply(file_fixture("agent_text/untrusted.md").read, **provenance_of(:agent))
      end
    end
    sign_in_as_owner
    get question_path(question.code)

    assert_select "main script, main img, main iframe, main b, main i", count: 0
    assert_select "h1", text: "ASK-0001 · “<b>Quem</b> assina?”"
    assert_select "[data-question-card] li[data-option=?]", "<i>eu</i>", text: /<i>eu<\/i>/
    assert_includes response.body, "&lt;script&gt;alert(&quot;brief&quot;)&lt;/script&gt;"
    assert_not_includes response.body, "<script>alert("
    assert_not_includes response.body, "\e["
  end

  test "cleans the question's title and a dropped question's reason of terminal escapes and odd line breaks" do
    question = acting_as(:agent) { Question.ask(text: "Quem\e[31m assina\u2028hoje\u0085?", **provenance_of(:agent)) }
    acting_as(:owner) { question.drop(reason: "já\u2028decidido\e[2J") }
    sign_in_as_owner
    get question_path(question.code)

    assert_select "h1", text: "ASK-0001 · “Quem assina hoje ?”"
    assert_select "[data-dropped]", text: "Descartada: “já decidido”"
    [ "\e", "\u2028", "\u0085" ].each { assert_not_includes response.body, it }
  end

  # A fixed number per kind of record the texts name (AgentText::Tags), however many messages and codes.
  test "renders a question in the same number of queries however long its thread" do
    question = questions(:empreiteiro)
    sign_in_as_owner
    reply = ->(bodies) { acting_as(:agent) { bodies.each { question.reply(it, **provenance_of(:agent)) } } }

    reply.call([ "Olhei a TASK-0902 e a SRC-0901." ])
    before = queries_in { get question_path(question.code) }
    reply.call([ "E a TASK-0906 também.", "Mais a SRC-0902 e a TASK-0901.", "Por fim, a TASK-0903." ])

    assert_equal before, queries_in { get question_path(question.code) }
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
