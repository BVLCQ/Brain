require "test_helper"

# The question router (P5-05, spec/05 §4), the cases of Brain 2's test_route.py `ClassifyTests` and `LiteralSignalTests`
# on the bakery's records: a code that exists, current or legacy, routes to the records and one that does not stays
# silent; a bare one-letter code needs a short question or the words of state; a person or a project's title routes;
# a question of context does not; the literal signal is its own.
class Memory::QuestionTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper

  test "routes a code that exists, in its current or legacy form, and stays silent on one that does not" do
    assert_question "como está a TASK-0901?", codes: %w[ TASK-0901 ], why: :code
    assert_question "o que aconteceu com A-901?", codes: %w[ TASK-0901 ]
    assert_question "e o G91?", codes: %w[ GOAL-91 ]
    assert_question "e a entrega P91.2?", codes: %w[ PROJ-91.2 ]
    assert_question "como está a DEC-0901 e a WIN-0902?", codes: %w[ DEC-0901 WIN-0902 ]

    assert_not Memory::Question.new("como está a TASK-9999?").record?, "no invented record"
    assert_not Memory::Question.new("e a entrega PROJ-91.9?").record?
  end

  test "routes a bare one-letter code only when it exists, in a short question or one with the words of state" do
    assert_not Memory::Question.new("P1 é prioridade alta no Jira").record?
    assert_not Memory::Question.new("R2 do plano foi feito?").record?
    assert_not Memory::Question.new("lembra que o G91 apareceu na conversa sobre o ponto novo de ontem?").codes.include?("GOAL-91")
    assert_question "qual o status do G91 depois da conversa de ontem com o pessoal?", codes: %w[ GOAL-91 ]
  end

  test "routes the words of state and time, in Portuguese and Spanish" do
    [ "o que está atrasado com a Marina-demo?", "quais os prazos da semana?", "quem deve o quê a mim?", "qué tareas están vencidas?",
      "PENDÊNCIAS da reforma", "o que falta fazer no cardápio?" ].each do |text|
      assert Memory::Question.new(text).record?, text
      assert Memory::Question.new(text).state?, text
    end
  end

  test "names the people a state question is about, by any of their names, and nobody for a name two people share" do
    assert_equal [ people(:marina_demo) ], Memory::Question.new("o que está atrasado com a Mari-demo?").people
    assert_equal [ people(:caio_demo) ], Memory::Question.new("o que o caio-demo me deve?").people
    assert_equal [ people(:sonia_demo) ], Memory::Question.new("e a Sônia-demo?").people

    shared = Memory::Question.new("o que está atrasado com o Chef-demo?")
    assert_empty shared.people, "Chef-demo names Marina-demo and Heitor-demo: Brain never guesses"
    assert shared.record?, "still a question of state"
  end

  test "routes a question that carries a project's or goal's title, whole, by two of its words, or by one long one" do
    assert_question "como anda o projeto de reforma da loja?", codes: %w[ PROJ-91 ], why: :title
    assert_question "e os acordos com os produtores?", codes: %w[ PROJ-93 GOAL-92 ]
    assert_question "o cardápio já saiu?", codes: %w[ PROJ-92 ]
    assert_not Memory::Question.new("a loja abriu?").record?, "one short word is not a title"
  end

  test "keeps a question of context out of the records" do
    [ "por que escolhemos o forno misto?", "o que exatamente foi dito sobre o forno?", "qual a nossa estratégia de preços?" ].each do |text|
      assert_not Memory::Question.new(text).record?, text
    end
  end

  test "reads the literal signal in Portuguese, Spanish and quotes, on its own" do
    [ "o que exatamente foi dito sobre o forno?", "me dá a transcrição da reunião", "o que foi dito sobre o SLA?",
      'o que ele quis dizer com "rever o contrato de aluguel"?', "qué se dijo literalmente en la reunión?" ].each do |text|
      assert Memory::Question.new(text).literal?, text
    end
    [ "qual a nossa estratégia de cardápio?", "por que escolhemos o forno misto?" ].each do |text|
      assert_not Memory::Question.new(text).literal?, text
    end

    literal = Memory::Question.new("o que exatamente foi dito sobre o forno?")
    assert literal.literal?
    assert_not literal.record?
  end

  # When it does, the knowledge bank is asked with nothing in the memory bank to go by (Memory::Router).
  test "tells a question that asks for a document" do
    [ "o que diz o manual do forno?", "me mostra o guia de fermentação", "NO PLAYBOOK TEM A HIDRATAÇÃO?", "qual livro fala de levain?", "tem algum documento sobre o fermento?",
      "¿qué dice la guía de masa madre?", "what does the sourdough guide say?", "e o\u2028manual?",
      "tem apostila de confeitaria?", "qual o procedimento para abrir a loja?", "a cartilha de higiene fala de touca?", "me mostra o regulamento interno" ].each { assert Memory::Question.new(it).document?, it }

    [ "como limpar o forno a lenha?", "senha do wifi", "a massa é feita manualmente?", "o livro-caixa fechou?", "já paguei a guia do INSS?", "a nossa guia do INSS chegou?", "", nil ].each { assert_not Memory::Question.new(it).document?, it.inspect }
  end

  test "takes a document in a question of state for one only when the answer is said to be in it" do
    [ "o que diz o manual sobre o prazo de validade?", "segundo o guia, qual o prazo da massa?", "¿qué plazo dice el manual?", "no manual, qual o prazo?",
      "o que o manual diz sobre o prazo de validade?", "o que o manual do forno diz sobre o prazo?", "de acordo com o manual, qual o prazo?", "pelo manual, qual o prazo da massa?",
      "o que diz o nosso manual sobre o prazo?", "o que diz este guia sobre o prazo?", "nesse manual, qual o prazo?", "o que diz a cartilha sobre massa vencida?",
      "what does the manual say about o prazo?" ].each { assert Memory::Question.new(it).document?, it }
    [ "quais documentos estão pendentes?", "quando vence o contrato do manual?", "quando vence a guia do INSS?" ].each { assert_not Memory::Question.new(it).document?, it }
  end

  test "reads a question with line and paragraph separators, and an empty one" do
    assert_equal [ people(:marina_demo) ], Memory::Question.new("o que está atrasado com a\u0085Mari-demo? ").people
    assert_not Memory::Question.new("").record?
    assert_not Memory::Question.new(nil).literal?
  end

  test "reads the same for every presence, and writes nothing" do
    PRESENCE_CASES.each_key do |who|
      assert_no_difference -> { Event.count } do
        assert_equal %w[ TASK-0901 ], acting_as(who) { Memory::Question.new("como está a TASK-0901?").codes }, who
      end
    end
  end

  private
    def assert_question(text, codes:, why: nil)
      question = Memory::Question.new(text)
      assert question.record?, text
      codes.each { assert_includes question.codes, it, text }
      assert_equal why, question.why, text if why
    end
end
