require "test_helper"

# Brain 2's `brain ask` (test_brain.py::AskTests) and the dialog thread (D-09): the agent asks, only the owner answers,
# the agent applies the answer; Auto-sync may ask and never answers.
class QuestionTest < ActiveSupport::TestCase
  include TaskTestHelper

  AGENT = { prov: "observado", source: "chat" }.freeze

  def ask(text = "Qual Marina? A Marina-demo ou a Mari-demo?", who: :agent, **attributes)
    acting_as(who) do
      Question.ask(text:, options: %w[ marina-demo mari-demo ], context: [ "TASK-0901" ], kind: "identidade", run: "run-1", **AGENT,
        **attributes)
    end
  end

  # test_lifecycle_and_states
  test "goes from aberta to respondida to aplicada, or to descartada, and records each step" do
    question = ask

    assert_equal [ "ASK-0001", "aberta", "identidade", "run-1", [ "TASK-0901" ] ], [ question.code, question.status, question.kind, question.run, question.context ]
    assert_equal [ "observado", "chat", Date.new(2026, 12, 14) ], [ question.prov, question.source, question.asked_on ]

    acting_as(:owner) { question.respond(answer: "marina-demo") }
    assert_equal [ "respondida", "marina-demo", false, Date.new(2026, 12, 14) ], [ question.status, question.answer, question.free, question.answered_on ]

    acting_as(:agent) { question.apply(how: "apelido registrado na Marina-demo", **AGENT) }
    assert_equal [ "aplicada", "apelido registrado na Marina-demo" ], [ question.status, question.how ]

    other = ask("Outra dúvida?", options: [], context: [])
    acting_as(:owner) { other.drop(reason: "não importa mais") }
    assert_equal [ "descartada", "não importa mais" ], [ other.status, other.drop_reason ]

    assert_equal %w[ question_asked question_answered question_applied ], question.events.order(:id).pluck(:action)
    assert_equal({ "answer" => "marina-demo", "free" => false }, question.events.find_by(action: "question_answered").particulars)
    assert_equal "ASK-0003", ask("Terceira?").code
  end

  # test_duplicate_open_question_returns_the_existing_one
  test "returns the open question when asked again with the same text and context, recording nothing" do
    question = ask("Qual Marina?", context: [ "TASK-0901", "marina-demo" ])
    again = ask("  qual   MARINA? ", context: [ "marina-demo", "a-901" ], options: %w[ a b ], run: "run-2")

    assert_equal question, again
    assert_not again.newly_asked?
    assert_equal 1, Event.where(action: "question_asked").count
    assert_equal "run-1", again.run

    assert ask("Qual Marina?", context: [ "TASK-0902" ]).newly_asked?, "another context is another question"
    acting_as(:owner) { question.respond(answer: "marina-demo") }
    assert ask("Qual Marina?", context: [ "TASK-0901", "marina-demo" ]).newly_asked?, "a closed question can be asked again"
  end

  test "lets Auto-sync and the system ask, never the owner" do
    assert ask(who: :unattended).persisted?
    assert acting_as(:system) { Question.ask(text: "Quem é o fornecedor da manteiga?") }.persisted?

    %i[ owner relay ].each do |who|
      error = assert_raises(Brain::Error::Validation, who.to_s) { ask("Quem decide o cardápio?", who:) }
      assert_equal "question_asked: só o agente pergunta; quem responde é o dono", error.message
    end
  end

  # test_rules: an agent without a source; an unknown kind; options that are not texts.
  test "refuses an agent's question without a source, an unknown kind and options that are not texts" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { Question.ask(text: "?", prov: "observado") } }
    assert_equal "source", error.details[:field]

    error = assert_raises(Brain::Error::Validation) { ask(kind: "qualquer") }
    assert_equal "question_asked: kind de pergunta inválido: 'qualquer' — identidade, classificacao, permissao, confirmacao, outro", error.message
    assert_raises(Brain::Error::Validation) { ask(options: [ "sim", " " ]) }
    assert_raises(Brain::Error::Validation) { ask(options: [ "sim", 2 ]) }
    assert_raises(ActiveRecord::RecordInvalid) { ask(" \u2028") }
    assert_empty Event.all
  end

  # Brain 2 #221: an agent does not plant an allow rule nor the "liberar sempre" option.
  test "strips the allow context and the always-allow option an agent plants" do
    question = ask("Posso rodar o comando?", kind: "permissao", options: [ "liberar uma vez", "liberar sempre" ],
      context: [ "allow:Bash(ls)", "TASK-0901" ])

    assert_equal [ [ "liberar uma vez" ], [ "TASK-0901" ] ], [ question.options, question.context ]
  end

  test "lets only the owner answer, in person or relayed" do
    question = questions(:empreiteiro)

    error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { question.respond(answer: "caio-demo", **AGENT) } }
    assert_equal [ "question_answered: quem responde é o dono (o agente só repassa a fala literal dele)", "ASK-0901" ],
      [ error.message, error.details[:review_code] ]
    assert_raises(Brain::Error::GateRequired) { acting_as(:system) { question.respond(answer: "caio-demo") } }
    error = assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { question.respond(answer: "caio-demo", **AGENT) } }
    assert_match "proibido no noturno", error.message
    assert_equal "aberta", question.reload.status
    assert_empty Event.all

    acting_as(:relay) { question.respond(answer: "caio-demo") }
    assert_equal [ "respondida", "pode registrar" ], [ question.status, question.events.sole.quote ]
  end

  # test_rules: free text outside the options, an answer to an answered question.
  test "takes an answer outside the options, or to a question without options, as free text" do
    acting_as(:owner) do
      questions(:empreiteiro).respond(answer: "o primo do caio-demo")
      assert questions(:empreiteiro).free?

      error = assert_raises(Brain::Error::Validation) { questions(:empreiteiro).respond(answer: "caio-demo") }
      assert_equal "question_answered: ASK-0901 está 'respondida' — só pergunta aberta recebe resposta", error.message
      assert_raises(Brain::Error::Validation) { ask("Resposta vazia?").respond(answer: " ") }
    end

    free = ask("Sem opções?", options: [])
    acting_as(:owner) { free.respond(answer: "sim") }
    assert free.free?
  end

  test "lets an agent or Auto-sync apply an answered question, saying how, and never the owner" do
    question = questions(:farinha_centeio)

    acting_as(:agent) do
      assert_raises(Brain::Error::Validation) { question.apply(how: " ", **AGENT) }
      error = assert_raises(Brain::Error::Validation) { questions(:empreiteiro).apply(how: "x", **AGENT) }
      assert_equal "question_applied: ASK-0901 está 'aberta' — só pergunta respondida pode ser aplicada", error.message
    end
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { question.apply(how: "x") } }
    assert_equal "question_applied: quem registra o efeito é o agente", error.message

    acting_as(:unattended) { question.apply(how: "farinha integral anotada no teste", **AGENT) }
    assert_equal "aplicada", question.status
  end

  test "drops an open or answered question with a reason, never from Auto-sync, and reopens it as it was" do
    answered = questions(:farinha_centeio)

    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { answered.drop(reason: "já foi", **AGENT) } }
    assert_equal "respondida", answered.reload.status

    # What he answered is his (D-11): an agent alone applies it, and drops only a question that waits.
    error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { answered.drop(reason: "o teste foi cancelado", **AGENT) } }
    assert_match "aplique a resposta e diga como (questions.applied)", error.message
    acting_as(:agent) { questions(:empreiteiro).then { it.drop(reason: "resolvido", **AGENT) && it.reopen(reason: "voltou", **AGENT) } }
    assert_equal "aberta", questions(:empreiteiro).reload.status

    acting_as(:owner) do
      assert_raises(Brain::Error::Validation) { answered.drop(reason: "") }
      answered.drop(reason: "o teste foi cancelado")
      error = assert_raises(Brain::Error::Validation) { answered.drop(reason: "de novo") }
      assert_equal "question_dropped: ASK-0902 já está 'descartada'", error.message

      answered.reopen(reason: "o teste voltou")
    end

    assert_equal [ "respondida", "integral", nil ], [ answered.status, answered.answer, answered.drop_reason ]
    assert_equal({ "reason" => "o teste voltou", "before" => { "status" => "descartada", "drop_reason" => "o teste foi cancelado" } },
      answered.events.order(:id).last.particulars)
  end

  test "reopens a dropped question as open only while no twin is open" do
    dropped = questions(:domingo_natal)
    twin = acting_as(:agent) { Question.ask(text: "abrimos no DOMINGO de natal?", **AGENT) }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { dropped.reopen(reason: "voltou") } }
    assert_equal "question_reopened: pergunta igual já aberta: #{twin.code}", error.message
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { questions(:empreiteiro).reopen(reason: "x") } }

    acting_as(:owner) do
      twin.drop(reason: "repetida")
      dropped.reopen(reason: "voltou")
    end
    assert_equal "aberta", dropped.status
  end

  test "retracts an answer the agent has not applied, as its inverse" do
    question = questions(:farinha_centeio)

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { question.retract_answer(reason: "x", **AGENT) } }
    acting_as(:owner) { question.retract_answer(reason: "respondi a pergunta errada") }

    assert_equal [ "aberta", nil, false, nil ], [ question.status, question.answer, question.free, question.answered_on ]
    assert_equal({ "answer" => "integral", "free" => false, "answered_on" => "2026-12-09" }, question.events.sole.particulars["before"])
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { question.retract_answer(reason: "de novo") } }
  end

  test "keeps a dialog thread both sides write to, while the question is open or answered" do
    question = questions(:empreiteiro)

    acting_as(:owner) { question.reply("Qual reunião?") }
    acting_as(:unattended) { question.reply("A da obra de 10/12, com a planta da reforma.", **AGENT) }
    acting_as(:relay) { question.reply("Então é o caio-demo.") }

    assert_equal [ [ "agent", "Citado em três reuniões da obra sem nome. É o caio-demo, da reforma?" ], [ "owner", "Qual reunião?" ],
      [ "agent", "A da obra de 10/12, com a planta da reforma." ], [ "owner", "Então é o caio-demo." ] ],
      question.messages.reload.map { [ it.author, it.body ] }
    assert_equal({ "author" => "owner", "body" => "Qual reunião?" }, question.events.order(:id).first.particulars)
    assert_equal "aberta", question.status, "a reply is not an answer"

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { questions(:domingo_natal).reply("e agora?") } }
    assert_equal "question_replied: ASK-0903 já está 'descartada' — a conversa terminou", error.message
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { question.reply(" \u0085") } }
  end

  test "keeps a text with unicode separators as given" do
    question = ask("Forno\u2028misto\u0085ou lenha\u2029?")

    assert_equal "Forno\u2028misto\u0085ou lenha\u2029?", question.reload.text
    assert_equal question, ask("forno misto ou lenha ?")
  end

  test "finds a question by any form of its code" do
    assert_equal questions(:empreiteiro), Question.find_by_code!("ask-901")
  end

  test "refuses a second open question with the same text and context in the database too" do
    assert_raises(ActiveRecord::RecordNotUnique) do
      Question.create!(text: "x", dedupe_key: questions(:empreiteiro).dedupe_key, asked_on: Date.new(2026, 12, 14))
    end
  end
end
