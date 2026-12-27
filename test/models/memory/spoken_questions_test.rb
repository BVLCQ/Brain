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
    "quando vence o alugel" => [],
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
    "quando vence o contratto" => [],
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
    "o que ainda não venceu pra mim" => MINE_LATE,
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
    "quando vence o contrrato" => [],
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
    "não me fala do alvará, o que mais tá atrasado" => LATE,
    "quais contas vencem que não é a de luz" => %w[ TASK-7014 ],
    "não contando o cardápio, o que tá atrasado" => %w[ TASK-7007 TASK-7013 ],
    "o que tá atrasado que não tem a ver com o alvará" => LATE,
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
    assert_answers "a Marina-demo não terminou o quê?" => %w[ TASK-7007 ], "o que ainda não venceu para mim?" => MINE_LATE,
      "o que ainda não recebi da Marina-demo e está atrasado?" => others, "o que não foi feito pela Marina-demo e está atrasado?" => others,
      "o que não tem da Marina-demo atrasado?" => others, "não sei o que a Marina-demo tem pendente" => MARINA,
      "o que está atrasado que não é meu mas da Marina-demo?" => others, "quais tarefas atrasadas são da Marina-demo e não minhas?" => others,
      "quais tarefas atrasadas são minhas e não da Marina-demo?" => MINE_LATE, "quem não é a Marina-demo e está atrasado?" => MINE_LATE,
      "o que está atrasado que não depende da Marina-demo?" => LATE, "o que está atrasado que não é só da Marina-demo?" => LATE,
      "o que está atrasado e não foi a Marina-demo que pediu?" => LATE, "o gás não é meu, está atrasado?" => %w[ TASK-7013 ],
      "o que está atrasado que não é da Marina-demo nem o gás?" => %w[ TASK-0908 ], "o que está atrasado e não é nem meu nem da Marina-demo?" => [],
      "o que está atrasado que não tem a ver com a Marina-demo?" => LATE, "o que está atrasado e não está na minha mão?" => others,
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
      "fora isso o que a Marina-demo tem atrasado?" => %w[ TASK-7007 ], "o que está fora do prazo com a Marina-demo?" => MARINA,
      "o que tem pelo menos da Marina-demo atrasado?" => %w[ TASK-7007 ], "a Marina-demo está tirando o alvará atrasado?" => %w[ TASK-7007 ],
      "o que está atrasado sem as da Marina-demo?" => MINE_LATE, "tira as da Marina-demo, o que está atrasado?" => MINE_LATE,
      "a Marina-demo tira o alvará hoje, está atrasado?" => %w[ TASK-7007 ], "o que está atrasado ignorando as minhas?" => %w[ TASK-7007 ]
    assert_answers "tirando a Marina-demo, o gás está atrasado?" => %w[ TASK-7013 ], "o que não foi feito pela Marina-demo nem pelo Caio-demo e está atrasado?" => %w[ TASK-7007 ]
    assert_answers "tirando a Marina-demo, a, o que está atrasado?" => %w[ TASK-7013 TASK-0908 ], "tirando a Marina-demo, o, gás está atrasado?" => %w[ TASK-7013 ]
    assert_empty Memory::Question.new("tirando a Marina-demo, o que está atrasado?").people
    assert_equal [ people(:marina_demo) ], Memory::Question.new("o que não depende da Marina-demo e está atrasado?").people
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

  test "gives the general list when a no is near a thing and it cannot tell what it denies" do
    assert_answers "o que está atrasado que não envolve o gás?" => LATE, "o que está atrasado e não inclui o gás?" => LATE, "o que está atrasado que não tem o gás?" => LATE,
      "quem não tem nada com o gás está atrasado?" => LATE, "não quero saber do gás, o que mais está atrasado?" => LATE, "mas não é o gás que está atrasado?" => LATE,
      "o que está atrasado, o gás não?" => %w[ TASK-7007 TASK-0908 ], "não é o aluguel, o que mais vence?" => LATE, "o que não paguei do gás e está atrasado?" => %w[ TASK-7013 ],
      "não esquece o aluguel, quando vence?" => %w[ TASK-7002 ], "o que está atrasado que não tem nada a ver com o gás?" => LATE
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

  private
    def assert_answers(table)
      wrong = table.filter_map do |text, expected|
        cited = Memory::RecordLeg.new(Memory::Question.new(text)).parts.map(&:code)
        "#{text}\n  expected #{expected.inspect}\n  cited    #{cited.inspect}" unless cited == expected
      end
      assert_empty wrong, "#{wrong.size} of #{table.size}\n#{wrong.join("\n")}"
    end
end
