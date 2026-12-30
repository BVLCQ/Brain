require "test_helper"

# The rule of issue #368 as a table of questions and the records each may cite, on Monday 14 December 2026: with a thing or a
# person in the question, only what has it; with neither, the general list; else nothing, and the answer is "Não consta". The
# order is the answer's: the first is what is read first.
class Memory::QuestionsOfStateTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper

  # Beside the fixtures: TASK-0901 (voce, 18/12), TASK-0902 (voce, no date), TASK-0903 (caio-demo, 16/12), TASK-0904 (sonia-demo, no
  # date), TASK-0905 (parked), TASK-0906 (closed), TASK-0907 (dropped), TASK-0908 (voce, late since 12/12), and the deliverables.
  TASKS = {
    "TASK-7001" => [ "Pagar o IR da padaria", "sonia-demo", "2026-12-30" ],
    "TASK-7002" => [ "Pagar o aluguel da loja", "voce", "2026-12-20" ],
    "TASK-7003" => [ "Pagar a conta de luz", "marina-demo", "2026-12-19" ],
    "TASK-7004" => [ "Pagar a NF 42", "voce", "2026-12-21" ],
    "TASK-7005" => [ "Assinar o contrato", "fulano-moleiro-demo", "2026-12-22" ],
    "TASK-7006" => [ "Revisar o contrato", "fulano-padeiro-demo", "2026-12-23" ],
    "TASK-7007" => [ "Renovar o alvará", "marina-demo", "2026-12-10" ],
    "TASK-7008" => [ "Mandar os cartões das lojas", "xo-demo", "2026-12-28" ],
    "TASK-7009" => [ "Ir ao cartório", "heitor-demo", "2026-12-29" ],
    "TASK-7010" => [ "Imprimir o convite", "beltrana-nata-demo", "2026-12-24" ],
    "TASK-7011" => [ "Escolher o convite", "beltrana-canela-demo", "2026-12-25" ],
    "TASK-7012" => [ "Dobrar o convite", "beltrana-curta-demo", "2026-12-26" ]
  }.freeze
  PEOPLE = { "fulano-moleiro-demo" => "Fulano Moleiro-demo", "fulano-padeiro-demo" => "Fulano Padeiro-demo", "xo-demo" => "Xô",
    "beltrana-nata-demo" => "Beltrana Nata Creme-demo", "beltrana-canela-demo" => "Beltrana Canela-demo", "beltrana-curta-demo" => "Beltrana Nata" }.freeze

  LATE, SOON = %w[ TASK-7007 TASK-0908 ], %w[ TASK-7007 TASK-0908 TASK-0903 ]

  TABLE = {
    "nobody and nothing: the general list" => {
      "o que está atrasado?" => LATE,
      "O QUE ESTÁ ATRASADO?" => LATE,
      "me mostra as tarefas atrasadas" => LATE,
      "quais são as pendências?" => LATE,
      "o que falta fazer?" => LATE,
      "tem alguma coisa atrasada hoje?" => LATE,
      "quem deve o quê a mim?" => LATE,
      "¿qué tareas están vencidas?" => LATE,
      "o que já venceu?" => LATE,
      "o que vence esta semana?" => SOON,
      "o que vence na sexta-feira?" => SOON,
      "o que vence até dia 20?" => SOON,
      "quais os próximos 3 prazos?" => SOON,
      "você sabe me dizer o que vence amanhã?" => SOON
    },
    "a thing, with the words in any order" => {
      "quando vence o aluguel?" => %w[ TASK-7002 ],
      "o aluguel vence quando?" => %w[ TASK-7002 ],
      "o aluguel vence que dia?" => %w[ TASK-7002 ],
      "que dia vence o aluguel?" => %w[ TASK-7002 ],
      "o aluguel vence hoje?" => %w[ TASK-7002 ],
      "o aluguel vence amanhã?" => %w[ TASK-7002 ],
      "qual o prazo do aluguel?" => %w[ TASK-7002 ],
      "até quando tenho para pagar o aluguel?" => %w[ TASK-7002 ],
      "até quando posso mandar o aluguel?" => %w[ TASK-7002 ],
      "qual a data de vencimento do aluguel da loja?" => %w[ TASK-7002 ],
      "QUANDO VENCE O ALUGUEL?" => %w[ TASK-7002 ],
      "¿cuándo vence el aluguel?" => %w[ TASK-7002 ]
    },
    "a thing of one, two or three letters or digits" => {
      "quando vence o IR?" => %w[ TASK-7001 ],
      "quando vence o ir?" => %w[ TASK-7001 ],
      "o IR está atrasado?" => %w[ TASK-7001 ],
      "quando vence a NF 42?" => %w[ TASK-7004 ],
      "quando vence a NF 43?" => [],
      "quando vence a 42?" => %w[ TASK-7004 ],
      "quando vence o plano B?" => [],
      "quando vence o DAS?" => [],
      "QUANDO VENCE O DAS?" => [],
      "quando vence a OS 42?" => []
    },
    "singular and plural" => {
      "quando vencem os aluguéis?" => %w[ TASK-7002 ],
      "quando vence o cartão?" => %w[ TASK-7008 ],
      "quando vencem as contas de luz?" => %w[ TASK-7003 ],
      "quando vencem os contratos?" => %w[ TASK-7005 TASK-7006 PROJ-93.1 ]
    },
    "late, pending and done" => {
      "o aluguel está atrasado?" => %w[ TASK-7002 ],
      "o alvará está atrasado?" => %w[ TASK-7007 ],
      "o seguro está atrasado?" => [],
      "o que está atrasado no aluguel?" => [],
      "o que está atrasado na reforma?" => [],
      "quais contas estão atrasadas?" => [],
      "o forno novo está pendente?" => %w[ TASK-0903 TASK-0902 ],
      "a farinha de trigo está atrasada?" => [],
      "quando vence a farinha de trigo?" => [],
      "a farinha de trigo está concluída?" => %w[ TASK-0906 ],
      "o centeio está atrasado?" => %w[ TASK-0905 ],
      "quando vence a segunda parcela?" => [],
      "quando vence a entrega?" => []
    },
    "somebody Brain knows" => {
      "quando vence o orçamento do Caio-demo?" => %w[ TASK-0903 ],
      "o orçamento do Caio-demo vence quando?" => %w[ TASK-0903 ],
      "até quando o Caio-demo tem para mandar o orçamento?" => %w[ TASK-0903 ],
      "quando o Caio-demo vai entregar o meu orçamento?" => %w[ TASK-0903 ],
      "quais os prazos do Caio-demo?" => %w[ TASK-0903 ],
      "quais as pendências do CAIO-DEMO?" => %w[ TASK-0903 ],
      "¿qué tareas tiene pendientes Caio-demo?" => %w[ TASK-0903 ],
      "o que está atrasado com o Caio-demo?" => [],
      "o que está atrasado com a Marina-demo?" => %w[ TASK-7007 ],
      "quando vence o aluguel da Marina-demo?" => [],
      "o aluguel da Marina-demo está atrasado?" => [],
      "quais os prazos do Caio-demo e da Sônia-demo?" => %w[ TASK-0903 TASK-7001 ],
      "quais os prazos da Xô?" => %w[ TASK-7008 ]
    },
    "a name of several words, and one two people share" => {
      "quando vence o contrato do Fulano Moleiro-demo?" => %w[ TASK-7005 ],
      "quando vence o contrato do FULANO MOLEIRO-DEMO?" => %w[ TASK-7005 ],
      "quais os prazos do fulano moleiro-demo?" => %w[ TASK-7005 ],
      "quais os prazos do fulano-padeiro-demo?" => %w[ TASK-7006 ],
      "quando vence o contrato do Fulano?" => %w[ TASK-7005 TASK-7006 ],
      "quais as pendências do fulano?" => %w[ TASK-7005 TASK-7006 ],
      "quando vence o contrato do Fulano Confeiteiro-demo?" => [],
      "quando vence o convite da Beltrana Canela-demo?" => %w[ TASK-7011 ],
      "quando vence o convite da Beltrana Nata?" => %w[ TASK-7012 ],
      "quando vence o convite da Beltrana Creme-demo?" => %w[ TASK-7010 ],
      "quando vence o alvará do Chef-demo?" => %w[ TASK-7007 ],
      "quando vence o aluguel do Chef-demo?" => []
    },
    "somebody Brain does not know" => {
      "quais as pendências do Sicrano?" => [],
      "o que está atrasado com o Sicrano?" => [],
      "qual o status do Sicrano?" => [],
      "quando vence o contrato do Sicrano?" => [],
      "quais os prazos do Vencelino?" => [],
      "quais os prazos do Zó?" => []
    },
    "the owner" => {
      "quando vencem as minhas tarefas?" => %w[ TASK-0908 TASK-0901 TASK-7002 ],
      "quais são os meus prazos?" => %w[ TASK-0908 TASK-0901 TASK-7002 ],
      "o que eu tenho atrasado?" => %w[ TASK-0908 ],
      "o que vence para mim esta semana?" => %w[ TASK-0908 TASK-0901 TASK-7002 ],
      "quando vence o meu aluguel?" => %w[ TASK-7002 ],
      "quando vence a minha conta de luz?" => [],
      "o meu alvará está atrasado?" => []
    },
    "a deliverable, a project and a goal" => {
      "quando vence o forno instalado?" => %w[ PROJ-91.3 ],
      "quando vence a vitrine nova?" => %w[ PROJ-91.4 ],
      "a planta da reforma está atrasada?" => [],
      "a precificação está atrasada?" => %w[ PROJ-92.2 ],
      "o que está atrasado na precificação?" => %w[ PROJ-92.2 ],
      "quando vence o cardápio de Natal?" => %w[ TASK-0908 PROJ-92 ],
      "a reforma da loja está atrasada?" => %w[ PROJ-91 ],
      "quando vence a parceria com os produtores?" => %w[ GOAL-92 ],
      "quando vence o contrato com produtores locais?" => [],
      "qual o status do contrato com os produtores?" => %w[ PROJ-93.1 ],
      "qual o progresso do segundo ponto da padaria?" => %w[ GOAL-93 PROJ-94 ]
    },
    "a code" => {
      "quando vence a TASK-0903?" => %w[ TASK-0903 ],
      "a TASK-0903 vence quando?" => %w[ TASK-0903 ],
      "quando vence a TASK-9999?" => [],
      "qual o status da TASK-9999?" => []
    }
  }.freeze

  setup do
    PEOPLE.each { |slug, name| Person.create!(slug:, name:) }
    now = Time.current
    Task.insert_all!(TASKS.map do |code, (title, owner, due_on)|
      { code:, title:, owner_id: Person.find_by!(slug: owner).id, due_on:, status: "aberta", list: "mine", priority: "normal", opened_on: "2026-12-01",
        prov: "declarado", source: "painel", parked: false, created_at: now, updated_at: now }
    end)
  end

  test "cites only what has all that the question asks about, the general list when it asks about nothing, else nothing" do
    questions = TABLE.values.reduce(:merge)
    assert_operator questions.size, :>=, 40

    wrong = questions.filter_map do |text, expected|
      cited = codes_for(text)
      "#{text}\n  expected #{expected.inspect}\n  cited    #{cited.inspect}" unless cited == expected
    end
    assert_empty wrong, wrong.join("\n")
  end

  test "says by when a goal is wanted only to who asks for a date" do
    assert_match(/ · horizonte 2027-02-28 · /, parts_for("quando vence a parceria com os produtores?").sole.excerpt)
    assert_no_match(/horizonte/, parts_for("qual o status da parceria com produtores locais?").first.excerpt)
  end

  test "says the date of a thing asked about as late that is not, and marks the one that is" do
    assert_equal "Pagar o aluguel da loja · aberta · vence 2026-12-20 · dono voce", parts_for("o aluguel está atrasado?").sole.excerpt
    assert_equal "Renovar o alvará · atrasada (vence 2026-12-10) · dono marina-demo", parts_for("o alvará está atrasado?").sole.excerpt
  end

  test "is sure of who is named by a whole name, or by a first name written as one that is nobody else's" do
    fulano, beltrana = Person.find_by!(slug: "fulano-moleiro-demo"), Person.find_by!(slug: "beltrana-canela-demo")

    assert_equal [ fulano ], people_in("o que combinamos com o fulano moleiro-demo?")
    assert_equal [ beltrana ], people_in("o que combinamos com a Beltrana Canela-demo?")
    assert_empty people_in("o que combinamos com o Fulano?"), "two people are called so"
    fulano.update!(name: "Sicrano Moleiro-demo")
    assert_equal [ fulano ], people_in("o que combinamos com o Sicrano?")
    assert_empty people_in("o que combinamos com o sicrano?"), "a small word may be no name"
  end

  private
    def people_in(text) = Memory::Question.new(text).people
    def parts_for(text) = Memory::RecordLeg.new(Memory::Question.new(text)).parts
    def codes_for(text) = parts_for(text).map(&:code)
end
