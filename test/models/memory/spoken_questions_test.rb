require "test_helper"

# Questions of state as they are said aloud (issue #368), beside the table of Memory::QuestionsOfStateTest: the first 81 are the
# independent reviewer's own. On Monday 14 December 2026, with what is late: the alvará, the gás and the cardápio.
class Memory::SpokenQuestionsTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper

  TASKS = {
    "TASK-7001" => [ "Pagar o IR da padaria", "sonia-demo", "2026-12-30" ],
    "TASK-7002" => [ "Pagar o aluguel da loja", "voce", "2026-12-20" ],
    "TASK-7003" => [ "Pagar a conta de luz", "marina-demo", "2026-12-19" ],
    "TASK-7004" => [ "Pagar a NF 42", "voce", "2026-12-21" ],
    "TASK-7005" => [ "Assinar o contrato", "fulano-moleiro-demo", "2026-12-22" ],
    "TASK-7006" => [ "Revisar o contrato", "fulano-padeiro-demo", "2026-12-23" ],
    "TASK-7007" => [ "Renovar o alvará", "marina-demo", "2026-12-10" ],
    "TASK-7008" => [ "Mandar os cartões das lojas", "xo-demo", "2026-12-28" ],
    "TASK-7013" => [ "Comprar o gás", "voce", "2026-12-11" ],
    "TASK-7014" => [ "Abrir a conta no banco", "luz-demo", "2026-12-27" ]
  }.freeze
  PEOPLE = { "fulano-moleiro-demo" => "Fulano Moleiro-demo", "fulano-padeiro-demo" => "Fulano Padeiro-demo", "xo-demo" => "Xô",
    "luz-demo" => "Luz Moleira-demo", "parado-demo" => "Parado Semtarefa-demo" }.freeze

  LATE, MINE, MINE_LATE = %w[ TASK-7007 TASK-7013 TASK-0908 ], %w[ TASK-7013 TASK-0908 TASK-0901 ], %w[ TASK-7013 TASK-0908 ]
  MARINA, CARDAPIO = %w[ TASK-7007 TASK-7003 ], %w[ TASK-0908 PROJ-92.2 PROJ-92 ]

  REVIEWER = {
    "quando vence o gás?" => %w[ TASK-7013 ],
    "o gás tá atrasado?" => %w[ TASK-7013 ],
    "quando vence a luz?" => %w[ TASK-7003 ],
    "quando vence o pagamento do aluguel?" => %w[ TASK-7002 ],
    "o pagamento do aluguel está atrasado?" => %w[ TASK-7002 ],
    "quando vence a fatura de luz?" => [],
    "quando vence a renovação do alvará?" => %w[ TASK-7007 ],
    "quando vence a assinatura do contrato?" => %w[ TASK-7005 ],
    "qual o prazo da NF 42?" => %w[ TASK-7004 ],
    "a NF 42 vence quando?" => %w[ TASK-7004 ],
    "quando que vence o IR?" => %w[ TASK-7001 ],
    "o meu IR vence quando?" => [],
    "quando vence o meu IR?" => [],
    "quais tarefas minhas vencem esta semana?" => MINE,
    "o que eu tenho pendente para fazer?" => MINE,
    "o que falta eu fazer?" => MINE,
    "o que falta entregar?" => LATE,
    "o que falta terminar?" => LATE,
    "quais pendências preciso resolver hoje?" => LATE,
    "quais tarefas atrasadas tenho que resolver?" => LATE,
    "me dá um resumo do que está atrasado" => LATE,
    "resuma as pendências" => LATE,
    "me passa o que está atrasado" => LATE,
    "o que está atrasado há mais tempo?" => LATE,
    "o que está mais atrasado?" => LATE,
    "tem tarefa atrasada?" => LATE,
    "estou atrasado com alguma coisa?" => LATE,
    "estou devendo alguma coisa? o que está vencido?" => LATE,
    "o que está atrasado na padaria?" => LATE,
    "o que está atrasado na empresa?" => LATE,
    "quais projetos estão atrasados?" => LATE,
    "quais entregas estão atrasadas?" => LATE,
    "quais tarefas urgentes estão atrasadas?" => LATE,
    "tem algo vencendo essa semana?" => LATE,
    "o que vence nos próximos dias?" => LATE,
    "o que vence em dezembro?" => LATE,
    "o que vence antes do Natal?" => LATE,
    "quem está atrasado?" => LATE,
    "quem está com tarefa atrasada?" => LATE,
    "quais os prazos do Parado?" => [],
    "o que está atrasado com o Parado Semtarefa-demo?" => [],
    "quais os prazos do Fulano Moleiro-demo e do Caio-demo?" => %w[ TASK-0903 TASK-7005 ],
    "o Fulano Moleiro-demo está atrasado?" => [],
    "a Marina-demo está atrasada com o alvará?" => %w[ TASK-7007 ],
    "a Marina-demo está devendo o quê? o que está pendente?" => MARINA,
    "o que a Marina-demo tem pendente?" => MARINA,
    "quais as pendências da Mari-demo?" => MARINA,
    "quando a sonia-demo paga o IR? qual o prazo?" => %w[ TASK-7001 ],
    "qual o prazo da Sônia-demo Contadora para o IR?" => %w[ TASK-7001 ],
    "quando vence a conta de luz?" => %w[ TASK-7003 ],
    "quando vence a conta do banco?" => %w[ TASK-7014 ],
    "quais os prazos da Luz?" => %w[ TASK-7014 ],
    "quais as pendências comigo?" => MINE,
    "o que a Marina-demo me deve? está atrasado?" => %w[ TASK-7007 ],
    "quando vence o contrato do Moleiro-demo?" => %w[ TASK-7005 ],
    "quando o Fulano entrega o contrato?" => %w[ TASK-7005 TASK-7006 ],
    "quando vence o contrato do Caio-demo?" => [],
    "quando vence o cardapio?" => CARDAPIO,
    "qual o status da reforma?" => %w[ PROJ-91 ],
    "qual o andamento da reforma da loja?" => %w[ PROJ-91 ],
    "como está o progresso do cardápio?" => CARDAPIO,
    "quais tarefas estão em aberto?" => LATE,
    "quais tarefas estão abertas da reforma?" => %w[ PROJ-91 ],
    "o que já foi concluído?" => %w[ TASK-0906 ],
    "o que tá atrasado?" => LATE,
    "o que tá pendente?" => LATE,
    "o aluguel tá atrasado?" => %w[ TASK-7002 ],
    "me fala o que está atrasado" => LATE,
    "me lembra o que vence hoje" => LATE,
    "o que tá vencendo?" => LATE,
    "oq está atrasado?" => LATE,
    "me diz o que está atrasado" => LATE,
    "o que está atrasado comigo?" => MINE_LATE,
    "quais as tarefas pendentes para resolver?" => LATE,
    "o que eu preciso fazer que está atrasado?" => MINE_LATE,
    "tem alguma conta vencida?" => [],
    "quais contas vencem esta semana?" => %w[ TASK-7003 TASK-7014 ],
    "o que está atrasado e é urgente?" => LATE,
    "quando vence a rosa?" => [],
    "o que está concluído?" => %w[ TASK-0906 ],
    "o que foi fechado hoje?" => %w[ TASK-0906 ]
  }.freeze

  # Forty more, written with their answers before the rule was ever asked them.
  FRESH = {
    "cade as tarfas atrasadas" => LATE,
    "me fala aí o que tá vencendo essa semana" => LATE,
    "que que tá atrasado" => LATE,
    "tá tudo em dia ou tem coisa atrasada" => LATE,
    "o que que falta pagar" => %w[ TASK-7003 TASK-7002 TASK-7004 ],
    "O ALUGUEL JÁ VENCEU" => %w[ TASK-7002 ],
    "aluguel tá pra vencer quando" => %w[ TASK-7002 ],
    "quando vence o alugel" => %w[ TASK-7002 ],
    "que que tá atrazado" => LATE,
    "o que a marina-demo tá devendo pra mim que já venceu" => %w[ TASK-7007 ],
    "me vê as pendências do caio-demo" => %w[ TASK-0903 ],
    "to com alguma conta pra vencer" => %w[ TASK-7003 TASK-7014 ],
    "quando é que vence a conta de luz mesmo" => %w[ TASK-7003 ],
    "a luz tá vencida" => %w[ TASK-7003 ],
    "cadê o orçamento do forno, tá atrasado" => %w[ TASK-0903 ],
    "qual o prazo pra assinar o contrato" => %w[ TASK-7005 ],
    "até quando dá pra pagar a NF 42" => %w[ TASK-7004 ],
    "quais boletos vencem essa semana" => LATE,
    "o boleto da luz vence quando" => [],
    "o seguro da loja tá vencido" => [],
    "tem alguma coisa atrasada com o contador" => [],
    "O QUE TÁ PENDENTE DA REFORMA" => %w[ PROJ-91 ],
    "quanto tempo falta pro prazo do alvará" => %w[ TASK-7007 ],
    "me lembra dos prazos do heitor-demo" => [],
    "o que vence primeiro" => LATE,
    "dá uma olhada no que tá atrasado e me fala" => LATE,
    "quero saber se o gás tá atrasado" => %w[ TASK-7013 ],
    "vê pra mim quando vence o ir" => %w[ TASK-7001 ],
    "quais as minhas pendencias" => MINE,
    "o que eu deixei atrasar" => MINE_LATE,
    "qual tarefa ta mais atrasda" => LATE,
    "o contrato do fulano moleiro-demo vence qdo" => %w[ TASK-7005 ],
    "quando vense o gás" => %w[ TASK-7013 ],
    "QUAIS OS PRAZOS DA SEMANA" => LATE,
    "tem prazo pra hoje" => LATE,
    "algum prazo estourado com a mari-demo" => %w[ TASK-7007 ],
    "a vitrine nova atrasou" => %w[ PROJ-91.4 ],
    "e o cardápio de natal, venceu" => %w[ TASK-0908 PROJ-92 ],
    "que contas a gente tem pra pagar que tão vencendo" => %w[ TASK-7003 ],
    "passa pra mim o que tá vencido" => LATE
  }.freeze

  # And forty after what those had shown was put right.
  FRESHER = {
    "kd as tarefas que já venceram" => LATE,
    "me manda a lista do que venceu" => LATE,
    "tem coisa vencendo hj" => LATE,
    "e aí, alguma pendência" => LATE,
    "fala pra mim as pendências da marina-demo" => MARINA,
    "o que o caio-demo ficou de entregar e tá atrasado" => [],
    "quando o caio-demo entrega o orcamento" => %w[ TASK-0903 ],
    "o orçamento do caio-demo já era pra ter chegado, tá atrasado" => %w[ TASK-0903 ],
    "quanto falta pra vencer a nota 42" => [],
    "vence quando a nf 42" => %w[ TASK-7004 ],
    "NF 42 VENCE QUANDO" => %w[ TASK-7004 ],
    "qual conta vence antes" => %w[ TASK-7003 TASK-7014 ],
    "o que a gente tem de mais urgente atrasado" => LATE,
    "me ajuda a ver o que tá pendente" => LATE,
    "queria saber o prazo do contrato" => %w[ TASK-7005 TASK-7006 PROJ-93.1 ],
    "quando que a gente tem que assinar o contrato, qual o prazo" => %w[ TASK-7005 ],
    "tá pendente o quê" => LATE,
    "o que ta pendente no cardapio" => CARDAPIO,
    "a reforma tá em que andamento" => %w[ PROJ-91 ],
    "como anda a reforma, qual o status" => %w[ PROJ-91 ],
    "status da reforma da loja" => %w[ PROJ-91 ],
    "prazos do caio-demo" => %w[ TASK-0903 ],
    "pendencias da marina-demo" => MARINA,
    "alvará vencido" => %w[ TASK-7007 ],
    "alvara atrasado ou nao" => %w[ TASK-7007 ],
    "o gas ja venceu né" => %w[ TASK-7013 ],
    "esqueci o prazo do aluguel, qual é" => %w[ TASK-7002 ],
    "a conta de agua vence quando" => [],
    "quando vence o iptu" => [],
    "quem tá devendo tarefa atrasada" => LATE,
    "quais pendências do fulano padeiro-demo tão vencendo" => %w[ TASK-7006 ],
    "tô com o quê atrasado" => LATE,
    "as cobranças do fornecedor estão atrasadas" => [],
    "o que ficou pra trás e tá atrasado" => LATE,
    "vcs tem algum prazo apertado" => LATE,
    "me atualiza das pendências" => LATE,
    "quando vence o contratto" => %w[ TASK-7005 TASK-7006 PROJ-93.1 ],
    "o que tá travado, bloqueado" => LATE,
    "quais prazos eu perdi" => MINE_LATE,
    "dezembro tá cheio, o que vence" => LATE
  }.freeze

  # Forty with somebody or something left out, or said to be somewhere, written with their answers before the rule for either.
  LEFT_OUT = {
    "o que tá atrasado que não é meu" => %w[ TASK-7007 ],
    "quais pendências não são da marina-demo" => MINE_LATE,
    "fora as da marina-demo, o que tá vencido" => MINE_LATE,
    "tirando o que é meu, o que mais tá atrasado" => %w[ TASK-7007 ],
    "o que tá atrasado menos o gás" => %w[ TASK-7007 TASK-0908 ],
    "sem contar a marina-demo, quem tá atrasado" => MINE_LATE,
    "quais prazos não dependem de mim" => LATE,
    "o que a marina-demo ainda não entregou e já venceu" => %w[ TASK-7007 ],
    "o que eu não fiz e tá atrasado" => MINE_LATE,
    "o que ainda não venceu pra mim" => %w[ TASK-0901 TASK-7002 TASK-7004 ],
    "a marina-demo não tem nada atrasado não" => %w[ TASK-7007 ],
    "além do cardápio, o que tá atrasado" => %w[ TASK-7007 TASK-7013 ],
    "exceto eu, quem tá com tarefa atrasada" => %w[ TASK-7007 ],
    "o que tá atrasado e não tá com a marina-demo" => MINE_LATE,
    "não esquece: quais as pendências da marina-demo" => MARINA,
    "o que vence essa semana que não seja meu nem da marina-demo" => %w[ TASK-0903 TASK-7005 TASK-7006 ],
    "tirando a marina-demo e o gás, o que tá atrasado" => %w[ TASK-0908 ],
    "quais tarefas atrasadas não são só minhas" => LATE,
    "o alvará não é meu, mas tá atrasado?" => %w[ TASK-7007 ],
    "não tem nada meu atrasado" => MINE_LATE,
    "o que tá atrasado de outra pessoa que não eu" => %w[ TASK-7007 ],
    "o que tá atrasado lá na padaria" => LATE,
    "tem algo vencido na loja" => LATE,
    "me fala o que tá pendente no trabalho" => LATE,
    "quais as pendências da cozinha" => LATE,
    "o que tá atrasado na nossa loja" => LATE,
    "o que vence essa semana no escritório" => LATE,
    "quem tá atrasado na firma" => LATE,
    "o que tá atrasado no financeiro" => LATE,
    "tirando a marina-demo, o que tá atrasado na padaria" => MINE_LATE,
    "o que eu tenho atrasado na loja" => MINE_LATE,
    "o que tá atrasado na Forno & Farinha" => LATE,
    "o que a marina-demo tem pendente na cozinha" => MARINA,
    "o que tá pendente na reforma da loja" => %w[ PROJ-91 ],
    "o que a Sicrana tem pendente" => [],
    "quais prazos a Sicrana perdeu" => [],
    "o que o Sicrano ainda não entregou e tá atrasado" => [],
    "quando vence o contato" => [],
    "quando vence o contrrato" => %w[ TASK-7005 TASK-7006 PROJ-93.1 ],
    "o aluguel da loja não venceu ainda" => %w[ TASK-7002 ]
  }.freeze

  # Twenty that leave out a thing, written with their answers before the rule for things was changed.
  THINGS_OUT = {
    "tem coisa atrasada que não seja o alvará" => %w[ TASK-7013 TASK-0908 ],
    "quais tarefas atrasadas não são o gás" => %w[ TASK-7007 TASK-0908 ],
    "o que tá atrasado, mas não o cardápio" => %w[ TASK-7007 TASK-7013 ],
    "não o alvará, o que mais tá atrasado" => %w[ TASK-7013 TASK-0908 ],
    "esquece o alvará, o que mais tá atrasado" => %w[ TASK-7013 TASK-0908 ],
    "o que vence essa semana que não é o orçamento" => LATE,
    "deixa o gás de lado, o que tá atrasado" => %w[ TASK-7007 TASK-0908 ],
    "quais pendências não são nem o gás nem o alvará" => %w[ TASK-0908 ],
    "tem algo atrasado e não é o cardápio" => %w[ TASK-7007 TASK-7013 ],
    "qualquer coisa atrasada que não o gás" => %w[ TASK-7007 TASK-0908 ],
    "pula o cardápio, o que tá vencido" => %w[ TASK-7007 TASK-7013 ],
    "o que mais tá atrasado, fora o gás" => %w[ TASK-7007 TASK-0908 ],
    "não me fala do alvará, o que mais tá atrasado" => %w[ TASK-7013 TASK-0908 ],
    "quais contas vencem que não é a de luz" => %w[ TASK-7014 ],
    "não contando o cardápio, o que tá atrasado" => %w[ TASK-7007 TASK-7013 ],
    "o que tá atrasado que não tem a ver com o alvará" => %w[ TASK-7013 TASK-0908 ],
    "o que vence que não seja a NF 42" => LATE,
    "sem o gás, o que tá atrasado" => %w[ TASK-7007 TASK-0908 ],
    "o gás não, o que mais tá atrasado" => %w[ TASK-7007 TASK-0908 ],
    "o que tá atrasado não sendo o alvará" => %w[ TASK-7013 TASK-0908 ]
  }.freeze

  setup do
    PEOPLE.each { |slug, name| Person.create!(slug:, name:) }
    now = Time.current
    Task.insert_all!(TASKS.map do |code, (title, owner, due_on)|
      { code:, title:, owner_id: Person.find_by!(slug: owner).id, due_on:, status: "aberta", list: "mine", priority: "normal", opened_on: "2026-12-01",
        prov: "declarado", source: "painel", parked: false, created_at: now, updated_at: now }
    end)
  end

  test "answers the reviewer's questions, a list with the list and a thing with the thing" do
    assert_answers REVIEWER
  end

  test "answers forty fresh questions, with their slips, their capitals and no question mark" do
    assert_answers FRESH
  end

  test "answers forty more" do
    assert_answers FRESHER
  end

  test "leaves out who and what he says to, and reads his workplace as everything" do
    Profile.create!(name: "Você (demo)", role: "sócio-padeiro na Forno & Farinha")
    assert_answers LEFT_OUT
  end

  test "leaves out a thing, however he says so" do
    assert_answers THINGS_OUT
  end

  test "tells a no to whose it is from a no to the state, and drops who is named when it cannot tell" do
    others = %w[ TASK-7007 ]
    assert_answers "a Marina-demo não terminou o quê?" => MARINA, "o que ainda não venceu para mim?" => %w[ TASK-0901 TASK-7002 TASK-7004 ],
      "o que ainda não recebi da Marina-demo e está atrasado?" => others, "o que não foi feito pela Marina-demo e está atrasado?" => others,
      "o que não tem da Marina-demo atrasado?" => others, "não sei o que a Marina-demo tem pendente" => MARINA,
      "o que está atrasado que não é meu mas da Marina-demo?" => others, "quais tarefas atrasadas são da Marina-demo e não minhas?" => others,
      "quais tarefas atrasadas são minhas e não da Marina-demo?" => MINE_LATE, "quem não é a Marina-demo e está atrasado?" => MINE_LATE,
      "o que está atrasado que não depende da Marina-demo?" => MINE_LATE, "o que está atrasado que não é só da Marina-demo?" => LATE,
      "o que está atrasado e não foi a Marina-demo que pediu?" => LATE, "o gás não é meu, está atrasado?" => %w[ TASK-7013 ],
      "o que está atrasado que não é da Marina-demo nem o gás?" => %w[ TASK-0908 ], "o que está atrasado e não é nem meu nem da Marina-demo?" => [],
      "o que está atrasado que não tem a ver com a Marina-demo?" => MINE_LATE, "o que está atrasado e não está na minha mão?" => others,
      "o que está atrasado na minha mão?" => MINE_LATE, "nem eu nem a Marina-demo entregamos, o que está atrasado?" => LATE, "quando vence o contrato que não é do Fulano Moleiro-demo?" => %w[ TASK-7006 PROJ-93.1 ],
      "o que não foi entregue da Marina-demo e está atrasado?" => others,
      "o que não ficou com a Marina-demo e está atrasado?" => MINE_LATE
  end

  test "excepts all of what a word that excepts takes, and nothing when it excepts nothing" do
    assert_answers "tirando a Marina-demo, o gás e o Caio-demo, o que está atrasado?" => %w[ TASK-0908 ],
      "tirando a Marina-demo, o que o Caio-demo e a Marina-demo têm pendente?" => %w[ TASK-0903 ],
      "o que vence menos o orçamento do Caio-demo e o alvará?" => %w[ TASK-7013 TASK-0908 TASK-0901 ],
      "o que está atrasado com exceção da Marina-demo?" => MINE_LATE, "além da Marina-demo quem está atrasado?" => MINE_LATE,
      "tirando a Marina-demo, quando vence o alvará?" => [], "tirando a reforma, o que está pendente?" => LATE,
      "além do cardápio, o que está pendente?" => %w[ TASK-7007 TASK-7013 ],
      "fora isso o que a Marina-demo tem atrasado?" => %w[ TASK-7007 ], "o que está fora do prazo com a Marina-demo?" => %w[ TASK-7007 ],
      "o que tem pelo menos da Marina-demo atrasado?" => %w[ TASK-7007 ], "a Marina-demo está tirando o alvará atrasado?" => %w[ TASK-7007 ],
      "o que está atrasado sem as da Marina-demo?" => MINE_LATE, "tira as da Marina-demo, o que está atrasado?" => MINE_LATE,
      "a Marina-demo tira o alvará hoje, está atrasado?" => %w[ TASK-7007 ], "o que está atrasado ignorando as minhas?" => %w[ TASK-7007 ]
    assert_answers "tirando a Marina-demo, o gás está atrasado?" => %w[ TASK-7013 ], "o que não foi feito pela Marina-demo nem pelo Caio-demo e está atrasado?" => %w[ TASK-7007 ]
    assert_answers "tirando a Marina-demo, a, o que está atrasado?" => %w[ TASK-7013 TASK-0908 ], "tirando a Marina-demo, o, gás está atrasado?" => %w[ TASK-7013 ]
    assert_empty Memory::Question.new("tirando a Marina-demo, o que está atrasado?").people
    assert_empty Memory::Question.new("o que não depende da Marina-demo e está atrasado?").people
    assert_equal [ people(:marina_demo) ], Memory::Question.new("o que não é só da Marina-demo e está atrasado?").people
  end

  test "a workplace narrows nothing, unless it goes on to another name or he keeps something in an area of that name" do
    Profile.create!(name: "Você (demo)", role: "sócio-padeiro na Pão de Lua")
    assert_answers "o que está atrasado na loja do centro?" => [], "o que está pendente na loja nova?" => [], "o que a padaria tem atrasado?" => LATE,
      "o que está pendente na padaria?" => LATE, "o que está atrasado na padaria Pão de Lua?" => LATE, "o que está atrasado na Pão de Mel?" => [],
      "o que está atrasado no planejamento?" => LATE, "quando vence o alvará da loja?" => %w[ TASK-7007 ], "quando vence a padaria?" => %w[ TASK-7001 ], "quando vence a cozinha?" => [],
      "o que está atrasado do lado da Marina-demo?" => %w[ TASK-7007 ], "o que está atrasado nas compras?" => %w[ TASK-7013 ],
      "o que está atrasado na minha empresa?" => LATE, "tem coisa atrasada na cozinha da padaria?" => LATE

    Task.create!(title: "Pintar a cozinha", code: "TASK-7031", owner: people(:voce), due_on: "2026-12-13", opened_on: "2026-12-01")
    assert_answers "o que está atrasado na cozinha?" => %w[ TASK-7031 ]
  end

  test "leaves out of a list the thing its records have nothing to do with, and not what a no only speaks of" do
    others = %w[ TASK-7007 TASK-0908 ]
    assert_answers "o que está atrasado que não envolve o gás?" => others, "o que está atrasado e não inclui o gás?" => others, "o que está atrasado que não tem o gás?" => others,
      "quem não tem nada com o gás está atrasado?" => LATE, "não quero saber do gás, o que mais está atrasado?" => others, "mas não é o gás que está atrasado?" => LATE,
      "o que está atrasado, o gás não?" => others, "não é o aluguel, o que mais vence?" => LATE, "o que não paguei do gás e está atrasado?" => %w[ TASK-7013 ],
      "não esquece o aluguel, quando vence?" => %w[ TASK-7002 ], "o que está atrasado que não tem nada a ver com o gás?" => others,
      "o que está atrasado que não faz parte do cardápio?" => %w[ TASK-7007 TASK-7013 ], "o que está atrasado que não é relacionado ao gás?" => others,
      "o que está atrasado que não vai depender da Marina-demo?" => MINE_LATE, "o que está atrasado e não esquece o gás?" => LATE,
      "o que está atrasado que não posso adiar por causa do gás?" => LATE, "o que está pendente e não precisa da Marina-demo nem do gás?" => %w[ TASK-0908 ]
  end

  test "says what somebody has to deliver, with somebody unknown beside them too" do
    assert_answers "o que o Caio-demo tem pra entregar?" => %w[ TASK-0903 ], "o que a Marina-demo e o Sicrano têm atrasado?" => %w[ TASK-7007 ],
      "o que o Sicrano tem pra entregar?" => []
  end

  test "what is to be done names no thing, and a real word is no slip of another" do
    { "Comprar o fermento" => "TASK-7021", "Conferir o caixa semanal" => "TASK-7022", "Conferir o caixa do mês" => "TASK-7023",
      "Montar a escala dos feriados" => "TASK-7024", "Montar a escala da cozinha" => "TASK-7025" }.each { |title, code| Task.create!(title:, code:, owner: people(:voce), due_on: "2026-12-29", opened_on: "2026-12-01") }
    assert_answers "o que está atrasado para comprar?" => %w[ TASK-7013 ], "o que está atrasado para arrumar?" => LATE, "o que eu tenho atrasado pra vender?" => MINE_LATE,
      "os pratos estão atrasados?" => [], "o relatório semanal está atrasado?" => [], "quando vence o caixa semanal?" => %w[ TASK-7022 ],
      "quando vence a escala dos feriados?" => %w[ TASK-7024 ]
  end

  # Issue #421, line by line, each with the question beside it that must keep its answer.
  ON_TIME = %w[ TASK-0903 TASK-0901 TASK-7003 ].freeze

  test "reads a no before a word of state as the other state, in a list" do
    assert_answers "Quais tarefas não estão atrasadas?" => ON_TIME, "quais tarefas estão atrasadas?" => LATE,
      "o que não está pendente?" => %w[ TASK-0906 ], "o que está pendente?" => LATE, "o que ainda não foi concluído?" => LATE,
      "quais tarefas pendentes não estão vencidas?" => ON_TIME, "o que não tá pendente nem atrasado" => %w[ TASK-0906 ], "me mostra as tarefas não atrasadas" => ON_TIME,
      "quais tarefas da Marina-demo não estão atrasadas?" => %w[ TASK-7003 ], "o que não está atrasado com a Marina-demo?" => %w[ TASK-7003 ],
      "quais contas não estão atrasadas?" => %w[ TASK-7003 TASK-7014 ], "o que está sem atraso?" => ON_TIME, "o que está atrasado e não está concluído?" => LATE,
      "O QUE NÃO ESTÁ ATRASADO" => ON_TIME, "o que na\u0303o esta\u0301 atrasado" => ON_TIME
    assert_answers "a Marina-demo não está atrasada?" => %w[ TASK-7007 ], "as tarefas da Marina-demo não estão atrasadas?" => %w[ TASK-7007 ], "o alvará não está atrasado?" => %w[ TASK-7007 ], "por que o alvará não está atrasado?" => %w[ TASK-7007 ],
      "não tem nada pendente?" => LATE, "a Marina-demo não tem pendências?" => MARINA, "quais tarefas não estão tão atrasadas?" => LATE,
      "o gás não está atrasado, o que mais está atrasado?" => %w[ TASK-7007 TASK-0908 ]
  end

  test "lists what is not late with what has no date last, and only what is not late" do
    Task.where.not(code: "TASK-0902").where(due_on: Current.today..).update_all(due_on: "2026-12-13")
    Task.find_by!(code: "TASK-0901").update_columns(due_on: Current.today)
    cited = leg("quais tarefas não estão atrasadas?").map(&:code)
    assert_equal [ "TASK-0901", %w[ TASK-0902 TASK-0904 ] ], [ cited.first, cited.drop(1).sort ]
    assert_answers "a reforma não está atrasada?" => %w[ PROJ-91 ], "o que não está atrasado na vitrine?" => %w[ PROJ-91.4 ],
      "o que não está atrasado na precificação?" => [], "o que não está pendente na reforma?" => %w[ PROJ-91.1 ], "qual o status da reforma?" => %w[ PROJ-91 ]
  end

  test "knows it cannot tell who is not late, what is not due by a day, nor what has no date" do
    assert_unread "quem não está atrasado?", "quem da equipe ainda não está atrasado?", "quem não tem tarefa atrasada?", "quem está sem pendência?", "o que não vence hoje?", "o que não está bloqueado?",
      "quais tarefas não têm prazo?", "o que está sem prazo?", "tarefas sem prazo", "quais tarefas concluídas não estão atrasadas?"
    assert_answers "quem está atrasado?" => LATE, "o que vence hoje?" => LATE, "o aluguel não vence hoje?" => %w[ TASK-7002 ]
  end

  test "reads not on time as late, and not done yet as open, of whoever it names" do
    assert_answers "O que a Marina-demo não entregou no prazo?" => %w[ TASK-7007 ], "o que não foi entregue dentro do prazo?" => LATE, "não sei o que está no prazo da Marina-demo" => MARINA, "quais os prazos da Marina-demo?" => MARINA,
      "o que a Marina-demo ainda não terminou?" => MARINA, "o que o Caio-demo não entregou?" => %w[ TASK-0903 ], "o que eu ainda não fiz?" => MINE,
      "o que a marina-demo ainda não entregou e já venceu?" => %w[ TASK-7007 ], "o que não fizemos na reunião da Marina-demo?" => %w[ TASK-7007 ], "o que não terminou bem na reunião?" => []
  end

  # Known: a task closed after its date was not delivered on time either, and Brain does not tell it here.
  test "tells no task closed late of what was not delivered on time" do
    Task.find_by!(code: "TASK-0906").update_columns(due_on: "2026-12-01")
    assert_answers "o que eu não entreguei no prazo?" => MINE_LATE
  end

  test "reads what somebody has to do as what is open of theirs, and not how a thing is done" do
    assert_answers "o que a Marina-demo precisa entregar?" => MARINA, "o que o Caio-demo tem que entregar?" => %w[ TASK-0903 ], "o que o Caio-demo precisa fazer?" => %w[ TASK-0903 ],
      "o que o Fulano deve terminar?" => %w[ TASK-7005 TASK-7006 ], "o que eu tenho que entregar?" => MINE, "o que eu preciso fazer hoje?" => MINE,
      "o que eu preciso fazer para renovar o alvará?" => [], "o que precisa fazer para fermentar o centeio?" => [], "quem precisa entregar?" => []
    assert_not_predicate Memory::Question.new("o que eu preciso fazer para renovar o alvará?"), :record?
  end

  # The independent review of #421: 663 questions, with what was answered before and lost. A "não" of another sentence denies nothing here.
  OF_ANOTHER_SENTENCE = {
    "o que está atrasado porque não chega o alvará?" => LATE, "o que está atrasado enquanto não abre a loja?" => LATE, "o que está atrasado e a loja não abre sem o alvará?" => LATE,
    "o que está atrasado que não anda sem a Marina-demo?" => LATE, "o que está atrasado e não deixa a Marina-demo trabalhar?" => LATE, "o que está atrasado já que não depende da Marina-demo?" => LATE,
    "o que está atrasado porque não responde a Marina-demo?" => LATE, "o que está atrasado que não pode ficar sem o alvará?" => LATE, "o que está atrasado que não avança com a Marina-demo?" => LATE,
    "o que está atrasado e trava a loja se não paga o gás?" => %w[ TASK-7013 ],
    "não vou na loja hoje, o que mais está atrasado?" => LATE, "não consegui falar com a Marina-demo, o que mais está atrasado?" => LATE, "não posso esquecer o gás, o que mais está atrasado?" => LATE,
    "não encontro o alvará, o que mais está atrasado?" => LATE, "não paguei o gás, o que mais está atrasado?" => LATE, "a loja não está aberta, o que mais está atrasado?" => LATE,
    "não quero esquecer o gás, o que mais está atrasado?" => LATE, "não quero comprar, o que mais está atrasado?" => LATE, "o que está atrasado que não tem o gás pra entregar?" => LATE, "não quero falar com a Marina-demo, o que mais está atrasado?" => LATE,
    "não vou na loja hoje, o que está atrasado?" => LATE, "não falo com a Marina-demo hoje, o que está atrasado?" => LATE, "não posso esquecer o gás, o que está atrasado?" => LATE, "não gosto do gás, o que está atrasado?" => LATE,
    "o que está atrasado, não o alvará" => MINE_LATE, "quais estão atrasadas, não as da Marina-demo" => MINE_LATE, "não o alvará, o que está atrasado" => MINE_LATE, "não as minhas, quais estão atrasadas" => %w[ TASK-7007 ],
    "o que está atrasado e não vence hoje?" => LATE, "o que está atrasado sem prazo novo?" => LATE, "o que não vence hoje mas já está atrasado?" => LATE, "o que está atrasado e não está bloqueado?" => LATE,
    "o que está atrasado e não está pendente?" => LATE, "quem está atrasado e não está bloqueado?" => LATE, "não preciso mandar nada pra Marina-demo hoje, o que está pendente?" => LATE
  }.freeze

  test "answers what is asked when a no is of another sentence, and denies nothing of the answer" do
    assert_answers OF_ANOTHER_SENTENCE
    # Known: who or what a sentence before it is of is still asked about, as when nothing is denied.
    assert_answers "o alvará não está fechado, o que mais está atrasado?" => %w[ TASK-7007 ]
  end

  test "says it could not read what he does not have to do, or refuses, and never that nothing is recorded" do
    assert_unread "o que eu não preciso fazer hoje?", "o que eu não tenho que fazer?", "o que a Marina-demo não precisa entregar?", "o que eu não preciso mandar pra Marina-demo?", "não me mostre o que não está atrasado",
      "não quero saber do que não está atrasado", "me poupe do que não está atrasado", "tirando o que não está atrasado, o que tem?", "menos as que não estão atrasadas, quais tarefas tem?", "não me diga o que está no prazo",
      "tirando o que não está pendente, o que vence?", "não me fala do alvará, o que está atrasado?", "não quero saber da TASK-0908, o que está atrasado?"
    assert_answers "o que eu preciso fazer hoje?" => MINE, "não sei o que não está atrasado" => ON_TIME, "não esquece o que não está atrasado" => ON_TIME, "me diz pelo menos o que não está atrasado" => ON_TIME, "não me mostre o que não está atrasado, me mostre o que está atrasado" => LATE,
      "o que tenho que mandar pra Marina-demo?" => %w[ TASK-7007 ], "o que não mandei pra Marina-demo?" => %w[ TASK-7007 ], "o que a Marina-demo tem que mandar?" => MARINA
    # He refuses what the first three lines do not have, though the records do.
    assert_answers "não quero saber da conta de luz, o que está atrasado?" => LATE, "não me fala do IR, o que falta pagar?" => %w[ TASK-7003 TASK-7002 TASK-7004 ]
  end

  test "reads what is on time, however he says so of a list" do
    assert_answers "o que não está fora do prazo?" => ON_TIME, "o que não passou do prazo?" => ON_TIME, "qual tarefa não está atrasada?" => ON_TIME, "quantas tarefas não estão atrasadas?" => ON_TIME,
      "só as que não estão atrasadas" => ON_TIME, "tarefas sem atraso" => ON_TIME, "o que está no prazo?" => ON_TIME, "tarefas no prazo" => ON_TIME, "o que não está mais atrasado?" => ON_TIME, "o que não está ainda atrasado?" => ON_TIME
    assert_answers "o que está fora do prazo?" => LATE, "o que não está mais no prazo?" => LATE, "o aluguel está no prazo?" => %w[ TASK-7002 ], "acho que o alvará está no prazo, confere?" => %w[ TASK-7007 ], "qual tarefa está atrasada?" => LATE, "sem atraso, por favor: o que está pendente?" => LATE
    # Whether a project is on time, Brain does not tell.
    assert_answers "o que não está atrasado na reforma?" => []
  end

  test "leaves out what a sentence of its own turns down before what else he asks, and tells no list that may have it" do
    assert_answers "Não quero saber da Marina-demo, o que mais está pendente?" => MINE_LATE, "não quero saber do gás nem do alvará, o que mais está atrasado?" => %w[ TASK-0908 ],
      "não esquece do gás, o que mais está atrasado?" => LATE
    assert_answers "não quero o gás atrasado, o que mais está atrasado?" => LATE, "não me mostra o gás pra Marina-demo, o que mais está atrasado?" => LATE,
      "não consigo abrir o Jira, o que está atrasado?" => LATE, "não esquece do gás, o que está atrasado?" => LATE
  end

  test "leaves out a code, with what is of the project or goal it names, and answers the one he asks about" do
    assert_answers "Tirando a TASK-0908, o que está atrasado?" => %w[ TASK-7007 TASK-7013 ], "Tirando a TASK-0901, o que está atrasado?" => LATE,
      "tirando a TASK-0908 e a TASK-7007, o que está atrasado?" => %w[ TASK-7013 ], "o que está atrasado que não é a TASK-0908?" => %w[ TASK-7007 TASK-7013 ],
      "não quero a TASK-0908, o que mais está atrasado?" => %w[ TASK-7007 TASK-7013 ], "o que está atrasado, menos o A-0908?" => %w[ TASK-7007 TASK-7013 ],
      "tirando a TASK-0908, quando vence a TASK-0903?" => %w[ TASK-0903 ], "quando vence a TASK-0908?" => %w[ TASK-0908 ],
      "não é a TASK-0901 que vence amanhã?" => %w[ TASK-0901 ], "a TASK-0901 não é minha, quando vence?" => %w[ TASK-0901 ], "tirando a TASK-9999, o que está atrasado?" => LATE

    Task.where(code: "TASK-0901").update_all(due_on: "2026-12-01", project_id: projects(:reforma).id, deliverable_id: deliverables(:forno_instalado).id)
    assert_answers "o que vence?" => %w[ TASK-0901 TASK-7007 TASK-7013 ], "tirando o PROJ-91, o que vence?" => LATE, "tirando a GOAL-91, o que vence?" => %w[ TASK-7007 TASK-7013 TASK-7003 ],
      "sem a PROJ-91.3, o que vence?" => LATE, "sem a PROJ-91.1, o que vence?" => %w[ TASK-0901 TASK-7007 TASK-7013 ]
  end

  test "reads a page that lists his tasks as everything" do
    assert_answers "o que está atrasado na tela de Tarefas?" => LATE, "Na página Tarefas, o que está atrasado?" => LATE, "o que está pendente na aba do Planejamento?" => LATE,
      "o que está atrasado na tela do forno?" => []
    # Known: the leg reads tasks and the plan, and these pages hold something else, so late tasks would be no answer.
    assert_answers "o que está atrasado no Portfólio?" => [], "o que está atrasado na tela de Pessoas?" => []
  end

  test "reads the workplace he tells of in his profile" do
    Profile.create!(name: "Você (demo)", about: "Compro farinha no Moinho Sul.\nTrabalho no hospital da vila e, aos sábados, trabalho na Clínica Aurora. Já não trabalho na farmácia.")
    assert_answers "o que está atrasado no hospital?" => LATE, "o que está atrasado na Clínica Aurora?" => LATE, "o que está atrasado no hospital novo?" => [],
      "o que está atrasado no Moinho Sul?" => [], "o que está atrasado na farmácia?" => []

    Task.create!(title: "Pintar o hospital", code: "TASK-7031", owner: people(:voce), due_on: "2026-12-13", opened_on: "2026-12-01")
    assert_answers "o que está atrasado no hospital?" => %w[ TASK-7031 ]
  end

  # Known: the words for a place where one works never end, so one the profile does not tell of is a thing Brain does not have.
  test "gives nothing for a place nobody told Brain he works at" do
    assert_answers "o que está atrasado no hospital?" => []
  end

  test "takes whoever it says has something for somebody, however the name is written" do
    assert_answers "zuleica-demo tem algo atrasado?" => [], "o que a zuleica tem atrasado?" => [], "me diz se Zuleica Silva tem algo atrasado?" => [], "aluguel tem algo atrasado?" => []
    openers = %w[ afinal escuta beleza sexta segunda-feira dezembro claude ].map { "#{it} tem algo atrasado?" }
    assert_answers [ *openers, "Afinal tem algo atrasado?", "essa sexta tem algo atrasado?", "o sistema tem algo atrasado?" ].index_with(LATE)
    assert_answers "marina-demo tem algo atrasado?" => %w[ TASK-7007 ], "hoje tem algo atrasado?" => LATE, "a gente tem algo atrasado?" => LATE, "padaria tem algo atrasado?" => LATE,
      "o alvará tem algo atrasado?" => %w[ TASK-7007 ], "o que exatamente tem pendente?" => LATE, "que conta tem vencida?" => LATE
    # Known: said with nothing around it that tells, a name in small letters is like any other word, and so is one that opens what he says.
    assert_answers "tarefas atrasadas zuleica" => LATE, "zuleica silva tem algo atrasado?" => LATE, "Zuleica tem algo atrasado?" => LATE
  end

  test "answers for the person it knows beside somebody it does not" do
    assert_answers "Quais as pendências da Marina-demo e do contador?" => MARINA, "quais as pendências do contador e da Marina-demo?" => MARINA, "quais as pendências do contador?" => [],
      "quais as pendências da Marina-demo, do contador e do Caio-demo?" => [ "TASK-7007", "TASK-0903", "TASK-7003" ],
      "quais as pendências da Marina-demo e do alvará?" => %w[ TASK-7007 ], "quais as pendências da Marina-demo no contador?" => []
    assert_equal [ [ "contador" ], [ "contador novo" ], [ "seguro" ], [ "Zé" ], [], [], [] ], [ "Quais as pendências da Marina-demo e do contador?", "quais as pendências do contador novo e da Marina-demo?", "quais as pendências da Marina-demo e do seguro?",
      "o que a Marina-demo e o Zé têm atrasado?", "quais as pendências da Marina-demo?", "quais as pendências do contador?", "o que está com a Marina-demo no contador?" ].map { Memory::Question.new(it).missing }
    # What joins the two is the same word, or it is of something else.
    assert_answers "quais as pendências no contador e da Marina-demo?" => []
    # Known: beside a thing Brain has, it still asks for what is of both.
    assert_answers "quais as pendências da reforma e da Marina-demo?" => []
  end

  test "puts right in the thing only the slips that make no other word" do
    assert_answers "quando vence o alugel?" => %w[ TASK-7002 ], "O CONTRATTO VENCE QUANDO" => %w[ TASK-7005 TASK-7006 PROJ-93.1 ], "quando vence a contta de luz?" => %w[ TASK-7003 ],
      "quando vence o contato?" => [], "quando vence o Contratto?" => []
    # Known: any other slip of a letter may be another word, and other words for the same thing never end.
    assert_answers "quando vence o contarto?" => [], "quando vence o aluguer?" => [], "quando vence a nota 42?" => []

    Task.create!(title: "Pagar a cantina Contratto", code: "TASK-7032", owner: people(:voce), status: "fechada", opened_on: "2026-12-01")
    Task.create!(title: "Separar o caroço", code: "TASK-7033", owner: people(:voce), due_on: "2026-12-29", opened_on: "2026-12-01")
    assert_answers "quando vence o contratto?" => [], "quando vence o carroço?" => [], "quando vence o caroço?" => %w[ TASK-7033 ]
  end

  test "answers for the one thing parked that he names, says where it is, and never calls it late" do
    Task.create!(title: "Assinar o seguro do forno", code: "TASK-7034", owner: people(:voce), due_on: "2026-12-05", opened_on: "2026-12-01", parked: true)
    Task.create!(title: "Revisar o contrato antigo", code: "TASK-7035", owner: people(:voce), due_on: "2026-12-05", opened_on: "2026-12-01", parked: true)
    line = 'Assinar o seguro do forno · aberta · em "Depois" · vence 2026-12-05 · dono voce'
    [ "quando vence o seguro do forno?", "o seguro do forno está atrasado?", "qual o status do seguro do forno?", "e a TASK-7034?" ].each { assert_equal [ line ], leg(it).map(&:excerpt), it }

    assert_answers "o que está atrasado?" => LATE, "o que está atrasado no seguro?" => [], "o que vence?" => LATE, "quais tarefas de seguro estão pendentes?" => [],
      "quais tarefas não estão atrasadas?" => ON_TIME, "quando vence o contrato?" => %w[ TASK-7005 TASK-7006 PROJ-93.1 ], "quando vence o contrato antigo?" => %w[ TASK-7035 ], "e o Você (demo), o seguro?" => MINE_LATE
  end

  # The work is counted in calls, and not in time: what a long question adds is for its words, not for its words on each record.
  test "a long question works no more on each record than a short one" do
    long = "o que vence #{(1..300).map { |n| n.digits(26).map { |digit| ("a".ord + digit).chr }.join.then { "pal#{it}" } }.join(" ")}?"
    assert_operator long.size, :<=, 2000
    short = "quando vence o aluguel?"
    [ short, long ].each { leg(it) } # What is loaded and remembered once is no work of a question.
    few = [ calls(short), calls(long) ]
    now = Time.current
    Task.insert_all!((1..200).map do |n|
      { code: "TASK-#{8000 + n}", title: "Conferir a bandeja #{n}", owner_id: people(:voce).id, due_on: "2027-01-10", status: "aberta", list: "mine", priority: "normal",
        opened_on: "2026-12-01", prov: "declarado", source: "painel", parked: false, created_at: now, updated_at: now }
    end)
    short_more, long_more = [ calls(short), calls(long) ].zip(few).map { |many, before| many - before }

    assert_operator long_more, :<, short_more * 2
  end

  private
    def leg(text) = Memory::RecordLeg.new(Memory::Question.new(text)).parts

    # The leg says it could not read the question, and tells no record.
    def assert_unread(*texts)
      assert_empty texts.reject { |text| Memory::RecordLeg.new(Memory::Question.new(text)).then { it.unread? && it.parts.empty? } }
    end

    def calls(text)
      count = 0
      TracePoint.new(:call, :c_call) { count += 1 }.enable { leg(text) }
      count
    end

    def assert_answers(table)
      wrong = table.filter_map do |text, expected|
        cited = leg(text).map(&:code)
        "#{text}\n  expected #{expected.inspect}\n  cited    #{cited.inspect}" unless cited == expected
      end
      assert_empty wrong, "#{wrong.size} of #{table.size}\n#{wrong.join("\n")}"
    end
end
