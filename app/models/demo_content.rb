# The bakery demo, "Forno & Farinha" (A-07; Brain 2's demo.py, the mockups' data.js, Writebook's DemoContent): the owner
# and the cast of test/fixtures/people.yml, three goals with projects and deliverables, tasks in every list and status,
# decisions, wins, proposals and questions (one with a thread), processed originals with their artifacts, and the
# portfolio. Every record is written through its domain method, in the voice that may write it, so the demo carries
# its history like the owner's own instance would. Dates are offsets from today, so the demo never goes stale.
#
# `reset` wipes this checkout's primary database first (events refuse to be deleted, so it reloads the schema) and is
# idempotent: run twice, it leaves the same counts. Never on the owner's data: production refuses, except the
# bakery-demo preview (A-13) and the throwaway demo, in its own folder (P-17).
class DemoContent
  CAST = [
    { slug: "voce", name: "Você (demo)", role: "sócio-padeiro", relation: "dono", owner: true },
    { slug: "marina-demo", name: "Marina-demo", role: "sócia, chef de confeitaria", relation: "sócia", email: "marina-demo@example.com",
      aliases: [ "Mari-demo", "Chef-demo" ] },
    { slug: "heitor-demo", name: "Heitor-demo", role: "padeiro-chefe", relation: "equipe", aliases: [ "Chef-demo" ] },
    { slug: "sonia-demo", name: "Sônia-demo", role: "contadora externa", relation: "externa", email: "sonia-demo@example.com",
      aliases: [ "Sônia-demo Contadora" ] },
    { slug: "caio-demo", name: "Caio-demo", role: "empreiteiro da reforma", relation: "externo" }
  ].freeze

  AGENT = { presence: "agent", actor_name: "claude-code", quote: nil }.freeze
  OWNER = { presence: "owner", actor_name: nil, quote: nil }.freeze
  ORIGINALS = Rails.root.join("db/demo/originals")
  EXTENSIONS = %w[ processes opportunities ].freeze
  # The sample of a declarative extension (Q-53), in the repository alone: no release has the folder.
  SAMPLE = Rails.root.join("samples/encomendas")

  class << self
    # The demo's hundreds of events keep quiet, and the open pages refresh once at the end (Event::Broadcastable).
    def reset
      refuse_owner_data
      wipe
      Event.suppressing_turbo_broadcasts { create }
      Event.broadcast_refresh
    end

    def create
      new.create
    end

    # The package a preview is of, on, in the demo's own folder and nowhere else. Who asked for the preview is the one who sees it, so
    # its skills and what it reads are taken as read.
    def preview
      raise Brain::Error::Usage, "a preview is of a demo's own folder" unless throwaway? && (folder = Demo.previewed)

      name = folder.basename.to_s
      Brain::Extensions::Declarative.install(folder)
      Current.set(presence: "owner", via: "ui") { Extension.turn_on(name, skills: Extension::Activation.new(name).skills.map(&:token), reads: Extension::Reads.tokens(name)) }
    end

    # How many rows each table holds: what `demo:reset` prints, and what running it twice must leave the same.
    def counts
      connection = ActiveRecord::Base.connection
      tables = connection.tables - [ ActiveRecord::Base.schema_migrations_table_name, ActiveRecord::Base.internal_metadata_table_name ]
      tables.sort.index_with { connection.select_value("SELECT COUNT(*) FROM #{connection.quote_table_name(it)}") }
    end

    # The demo, then `count` generated tasks and the decisions, wins and documents around them (DemoContent::Scale).
    def scale(count)
      reset
      Event.suppressing_turbo_broadcasts { DemoContent::Scale.new(count).create }
      Event.broadcast_refresh
    end

    private
      def refuse_owner_data
        if Rails.env.production? && !Rails.configuration.x.preview && !throwaway?
          raise Brain::Error::Usage, "the bakery demo replaces the database: never in production, except the preview and the demo's own folder"
        end
      end

      # The demo's Brain, whose data folder and database are inside a folder that proves to be a demo's (Brain::Demo::Folder).
      def throwaway?(database = ActiveRecord::Base.connection_db_config.database)
        return false unless Demo.inside?

        folder = Brain::Demo::Folder.new(Health::Checks.machine.data_dir.dirname)
        folder.proven? && File.realpath(database).start_with?("#{folder.data.realpath}/")
      end

      # Events refuse UPDATE and DELETE, so the database is emptied by loading the schema into a fresh file. The files of
      # the originals go first, while their blobs still name them.
      def wipe
        db_config = ActiveRecord::Base.connection_db_config
        ActiveStorage::Blob.find_each { it.service.delete(it.key) } if ActiveRecord::Base.connection.table_exists?(:active_storage_blobs)

        ActiveRecord::Tasks::DatabaseTasks.purge(db_config)
        ActiveRecord::Tasks::DatabaseTasks.load_schema(db_config)
        ActiveRecord::Base.descendants.each(&:reset_column_information)
      end
  end

  def create
    Current.set(**OWNER) do
      capture_originals

      ApplicationRecord.transaction do
        create_cast
        create_settings
        create_plan
        write_artifacts
        create_decisions
        create_tasks
        create_outcomes
        create_review_items
        create_portfolio
        create_orders if sample?
      end
    end
  end

  private
    def today
      @today ||= Current.today
    end

    def day(offset)
      today + offset
    end

    def as_agent(&)
      Current.set(**AGENT, &)
    end

    def as_owner(&)
      Current.set(**OWNER, &)
    end

    # The source an agent's fact names: the original it read.
    def observed(slug)
      { prov: "observado", source: @originals.fetch(slug).code }
    end

    # People have no domain verb yet (spec/02 §4): the owner's record is created once, with the cast, like the fixtures.
    def create_cast
      CAST.each do |attributes|
        person = Person.create!(attributes.except(:aliases))
        Array(attributes[:aliases]).each { person.aliases.create!(name: it) }
      end
    end

    def create_settings
      Profile.create!(name: "Você (demo)", role: "sócio-padeiro",
        about: "Perfil fictício para demonstrar o Brain. Sócio-padeiro de uma padaria artesanal de bairro que abre o segundo ponto.")
      (1..5).each { Shift.create!(weekday: it, start_time: "04:00", end_time: "11:00") }
      Shift.create!(weekday: 1, start_time: "22:00", end_time: "23:30")
    end

    def create_plan
      @goals = {
        segundo_ponto: Goal.add(title: "Abrir o segundo ponto da Forno & Farinha", horizon: day(75),
          why: "o primeiro ponto esgotou a capacidade; o novo bairro amplia a clientela"),
        sem_sustos: Goal.add(title: "Primeiro ponto sem sustos", horizon: day(90),
          why: "abrir o segundo ponto não pode degradar a operação que paga as contas"),
        produtores: Goal.add(title: "Parceria com produtores locais", horizon: day(60),
          why: "insumos frescos e história pra contar no balcão")
      }

      reforma = @goals[:segundo_ponto].add_project(title: "Reforma do novo ponto", owner: "voce")
      cardapio = @goals[:segundo_ponto].add_project(title: "Cardápio do novo ponto", owner: "marina-demo")
      processos = @goals[:sem_sustos].add_project(title: "Padronizar processos", owner: "heitor-demo")
      acordos = @goals[:produtores].add_project(title: "Acordos com produtores", owner: "voce")

      deliver reforma, "Projeto executivo aprovado", due: -8, weight: 2, done: -8
      deliver reforma, "Alvenaria da esquina", cancelled: -3
      deliver reforma, "Reforma da galeria", due: 45, weight: 4
      deliver reforma, "Licença de funcionamento", due: 65, weight: 2
      deliver cardapio, "Testes de receitas", due: -5, weight: 2, done: -5
      deliver cardapio, "Cardápio e precificação", due: -1, weight: 3, started: -6
      deliver cardapio, "Fornada noturna", cancelled: -6
      deliver processos, "Manual de rotinas v1", due: -4, weight: 2, done: -4
      deliver processos, "Treinar a equipe no manual", due: 50, weight: 3
      deliver acordos, "Contratos com 3 produtores", due: 30, weight: 3
    end

    def deliver(project, title, due: nil, weight: 1, done: nil, started: nil, cancelled: nil)
      deliverable = project.add_deliverable(title:, due: due && day(due), weight:, occurred_on: day(-14))

      if done
        deliverable.mark("feito", on: day(done), occurred_on: day(done))
      elsif started
        deliverable.mark("em-andamento", occurred_on: day(started))
      elsif cancelled
        deliverable.mark("cancelado", occurred_on: day(cancelled))
      end
    end

    # The owner drops each source in the inbox. Each capture commits on its own, so its file is stored before the agent
    # processes it: an original keeps the file it was captured with (ADR-0006 §3).
    def capture_originals
      @originals = {}

      capture "vistoria-imovel", kind: "meetings", offset: -12
      capture "fornos-pesquisa", kind: "documents", offset: -8
      capture "1a1-marina-demo", kind: "meetings", offset: -6
      capture "reuniao-numeros", kind: "meetings", offset: -3
      capture "slack-padaria-socios", offset: -1
    end

    def capture(slug, offset:, kind: nil)
      path = ORIGINALS.join("#{slug}.md")
      captured_at = day(offset).in_time_zone(Current.zone) + 10.hours

      @originals[slug] = Original.capture(io: StringIO.new(path.binread), filename: path.basename.to_s, kind:, captured_at:,
        extracted_text: path.read)
    end

    # The agent writes each artifact and marks its original processed. The channel read stays in the inbox, waiting for
    # its artifact.
    def write_artifacts
      write_artifact "vistoria-imovel", kind: "reuniao", title: "Vistoria do imóvel da esquina",
        people: %w[ voce marina-demo caio-demo ], projects: %w[ PROJ-1 ],
        summary: "Ponto novo fica na loja da esquina (aluguel 8.200); contrato passa pela Sônia-demo antes de assinar."
      write_artifact "fornos-pesquisa", kind: "documento", title: "Pesquisa: forno a lenha vs elétrico",
        people: %w[ voce ], projects: %w[ PROJ-1 ],
        summary: "Lenha (R$ 32 mil + duto de R$ 6 mil) vs elétrico (R$ 18 mil); decisão: lenha, com o duto na reforma."
      write_artifact "1a1-marina-demo", kind: "reuniao", title: "1:1 com Marina-demo",
        people: %w[ voce marina-demo ], projects: %w[ PROJ-2 PROJ-4 ], deliverable: "PROJ-2.2",
        summary: "Estreia do cardápio: 70% clássicas, 30% novas (8 receitas prontas); degustação com os produtores antes de contratar."
      write_artifact "reuniao-numeros", kind: "reuniao", title: "Reunião de números do ponto novo",
        people: %w[ voce marina-demo sonia-demo ], projects: %w[ PROJ-1 ],
        summary: "Galeria vence a esquina (break-even no 9º mês, reforma de até 25 mil); ponto novo é o espaço da galeria."
    end

    def write_artifact(slug, **attributes)
      original = @originals.fetch(slug)

      as_agent do
        Artifact.write(original:, **attributes, prov: "observado")
        captured_on = original.captured_at.in_time_zone(Current.zone).to_date
        original.process(prov: "observado", source: original.code, occurred_on: captured_on)
      end
    end

    def create_decisions
      as_agent do
        Decision.make title: "Ponto novo fica na loja da esquina", decided_by: %w[ voce marina-demo ], project: "PROJ-1",
          context: "vistoria do imóvel", occurred_on: day(-12), **observed("vistoria-imovel")
        Decision.make title: "Forno principal do novo ponto será a lenha", decided_by: %w[ voce ], project: "PROJ-1",
          rationale: "assinatura da casa; duto orçado dentro da reforma", occurred_on: day(-8), prov: "doc",
          source: @originals.fetch("fornos-pesquisa").code
        Decision.make title: "Estreia do cardápio: 70% clássicas, 30% novas", decided_by: %w[ marina-demo ], project: "PROJ-2",
          rationale: "não assusta o freguês no primeiro mês; o mix troca conforme vender", occurred_on: day(-6), **observed("1a1-marina-demo")
      end

      Decision.make title: "Contratação temporária só depois da licença", decided_by: %w[ voce ], project: "PROJ-1", occurred_on: day(-3)

      as_agent do
        Decision.make title: "Trocar a esquina pelo espaço da galeria", decided_by: %w[ voce marina-demo ], project: "PROJ-1",
          rationale: "break-even no 9º mês (contra o 14º) e reforma de até 25 mil", supersedes: %w[ DEC-0001 ], occurred_on: day(-3),
          **observed("reuniao-numeros")
      end
    end

    # TASK-0001 … TASK-0013: every list (mine, waiting, watching) and every status (aberta, fazendo, aguardando, fechada,
    # descartada), with one blocked, one parked, one late and one whose due date the agent suggested.
    def create_tasks
      as_agent do
        Task.open title: "Enviar projeto executivo para a Marina-demo", due_on: day(-9), due_reason: "a Marina-demo pediu para aquela semana", effort: 90,
          deliverable: "PROJ-1.1", people: %w[ marina-demo ], occurred_on: day(-12), **observed("vistoria-imovel")
        Task.open title: "Montar cardápio com precificação", due_on: day(4), due_reason: "antes da degustação com os produtores", effort: 180,
          deliverable: "PROJ-2.2", priority: "alta", people: %w[ marina-demo ], occurred_on: day(-6), **observed("1a1-marina-demo")
        Task.open title: "Comprar bancada fria da confeitaria", effort: 60, occurred_on: day(-12), **observed("vistoria-imovel")
        Task.open title: "Agendar degustação com os produtores", deliverable: "PROJ-4.1", effort: 45, due_on: day(12),
          due_reason: "antes do entregável PROJ-4.1", occurred_on: day(-6), **observed("1a1-marina-demo")
        Task.open title: "Entregar fechamento mensal revisado", owner: "sonia-demo", due_on: day(3), due_reason: "a Sônia-demo prometeu no 1:1",
          people: %w[ sonia-demo ], occurred_on: day(-6), **observed("1a1-marina-demo")
        Task.open title: "Concluir alvenaria da esquina", project: "PROJ-1", people: %w[ caio-demo ], occurred_on: day(-12),
          **observed("vistoria-imovel")
        Task.open title: "Aprovar as 8 receitas novas para escala", owner: "marina-demo", due_on: day(2), due_reason: "o cardápio espera por elas",
          project: "PROJ-2", unblocks: %w[ TASK-0002 ], occurred_on: day(-6), **observed("1a1-marina-demo")
        Task.open title: "Revisar orçamento da reforma da galeria", owner: "caio-demo", due_on: day(-1), due_reason: "o Caio-demo disse que fechava nesse dia",
          deliverable: "PROJ-1.3", people: %w[ caio-demo ], occurred_on: day(-3), **observed("reuniao-numeros")
      end

      # The owner made firm every date the agent suggested but one, TASK-0004's, which waits for him.
      { "TASK-0001" => -12, "TASK-0002" => -6, "TASK-0005" => -6, "TASK-0007" => -6, "TASK-0008" => -3 }.each do |code, on|
        task(code).confirm_due occurred_on: day(on)
      end

      Task.open title: "Novo regulamento de exaustão da prefeitura", list: "watching", occurred_on: day(-5)
      Task.open title: "Entrevistar Heitor-demo sobre fermentação natural", due_on: day(-7), effort: 60, deliverable: "PROJ-3.1",
        people: %w[ heitor-demo ], occurred_on: day(-10)
      Task.open title: "Pedir três orçamentos de exaustão", due_on: day(2), effort: 90, project: "PROJ-1", occurred_on: day(-3)
      Task.open title: "Revisar contrato de aluguel da galeria", due_on: day(20), effort: 120, priority: "baixa", project: "PROJ-1",
        occurred_on: day(-3)
      Task.open title: "Confirmar com o fornecedor a entrega do forno a lenha", deliverable: "PROJ-1.3", effort: 30, occurred_on: day(-2)

      task("TASK-0001").close how: "aprovado sem ressalvas", occurred_on: day(-8)
      task("TASK-0010").close how: "entrevista feita", outcome: "alimentou o manual de rotinas", occurred_on: day(-7)
      task("TASK-0006").drop reason: "ponto trocado para a galeria — DEC-0005", occurred_on: day(-3)
      task("TASK-0002").edit status: "fazendo", occurred_on: day(-1)
      task("TASK-0002").add_note "começou a precificar as clássicas", occurred_on: day(-1)
      task("TASK-0011").edit status: "fazendo", occurred_on: day(-1)
      task("TASK-0012").park occurred_on: day(-2)
      task("TASK-0013").edit status: "aguardando", occurred_on: day(-1)
    end

    def task(code)
      Task.find_by_code!(code)
    end

    def create_outcomes
      Win.record title: "Manual de rotinas v1 publicado", ref: "PROJ-3.1", result: "14 páginas, 6 rotinas",
        impact: "treino da equipe nova sai 3 semanas mais rápido", occurred_on: day(-4)
      Win.record title: "Fechamento do mês conferido", result: "conferido, 2 ajustes", impact: "livra a abertura de multa",
        occurred_on: day(-2)

      @goals[:segundo_ponto].declare_progress 40, note: "projeto aprovado; reforma da galeria nem começou", occurred_on: day(-1)

      as_agent do
        Narrative.write kind: "brief", prov: "observado", body: <<~MARKDOWN
          ## Hoje
          - TASK-0011: pedir três orçamentos de exaustão, vence em 2 dias.
          - PROJ-2.2: o cardápio venceu ontem e depende da aprovação da Marina-demo (TASK-0007).

          ## Me devem
          - TASK-0008: o orçamento da reforma, com o Caio-demo, está 1 dia atrasado.
        MARKDOWN
      end
    end

    # Open proposals and questions are Revisão's queue; one question carries its dialog thread. They come after every
    # change to their tasks, which would sweep them.
    def create_review_items
      as_agent do
        Proposal.propose kind: "atualizar-acao", target: "TASK-0003", evidence: @originals.fetch("reuniao-numeros").code,
          summary: "A reunião de números fixou o ponto na galeria — a compra da bancada fria (TASK-0003, sem prazo) pode ganhar prazo ligado à reforma (PROJ-1.3)?",
          **observed("reuniao-numeros")
        Proposal.propose kind: "fechar-acao", target: "TASK-0009", evidence: @originals.fetch("reuniao-numeros").code,
          summary: "A galeria já tem exaustão instalada: o regulamento novo da prefeitura deixa de pesar no ponto novo. Parar de observar?",
          **observed("reuniao-numeros")
        Proposal.propose kind: "reestimar", target: "TASK-0012", evidence: @originals.fetch("reuniao-numeros").code,
          summary: "Revisar o contrato da galeria leva 4h, não 2h: a Sônia-demo pediu 48h para revisar.", occurred_on: day(-2),
          **observed("reuniao-numeros")
      end
      Proposal.find_by_code!("PROP-0003").reject reason: "2h bastam; a revisão da Sônia-demo corre por fora", occurred_on: day(-1)

      ask_who_the_contractor_is
      ask_how_to_file_the_research
      resume_the_session_and_be_denied_a_tool
    end

    # P4-10: the questions loop. Claude Code's row is there for the owner's Conectar (demo:reset seeds its folder in the
    # scratch home); a session Brain resumed once, with the owner's answer to the pesquisa question, ended by the agent
    # being denied a tool, which became the permission question waiting in Revisão. Both point at that run, so once the
    # owner connects the agent the question's page offers Responder e retomar.
    def resume_the_session_and_be_denied_a_tool
      harness = Harness.find_or_create_by!(slug: "claude-code") { it.name = Harness::Agent.fetch("claude-code").name; it.agent_kind = "claude-code" }
      pesquisa = Question.find_by!(text: "A pesquisa de fornos é um documento do projeto ou uma referência para consultas futuras?")
      run = Run.create!(kind: "question_resume", status: Run::STATUSES[:succeeded], arguments: { question: pesquisa.code, harness: harness.id,
        session: "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d", url: "http://127.0.0.1:3000" }, attempts: 1, presence: "owner", actor_kind: "owner",
        created_at: day(-7).to_time.in_time_zone, updated_at: day(-7).to_time.in_time_zone)
      run.steps.create!(position: 0, key: "agent", label: Run.kinds.fetch("question_resume").label("agent"), state: Run::Step::STATES[:done],
        started_at: day(-7).to_time.in_time_zone, finished_at: day(-7).to_time.in_time_zone)
      pesquisa.update_column(:run, run.code)

      Current.set(presence: "system", actor_kind: nil, actor_name: nil, quote: nil) do
        Question.record_denials([ Harness::AllowRule::Denial.new(tool: "mcp__github__get_issue", detail: nil) ], run:)
      end
    end

    def ask_who_the_contractor_is
      vistoria = @originals.fetch("vistoria-imovel")
      question = as_agent do
        Question.ask text: "A ata da vistoria cita “o empreiteiro” duas vezes. É o Caio-demo ou outra pessoa?", kind: "identidade",
          options: [ "É o Caio-demo", "É outra pessoa (vou dizer quem)" ], context: [ vistoria.code ], **observed("vistoria-imovel")
      end

      question.reply "Em que trecho da ata?"
      as_agent do
        question.reply "“O empreiteiro disse que, se a planta passar, começa a alvenaria em duas semanas.” A ata não diz o nome.",
          **observed("vistoria-imovel")
      end
    end

    def ask_how_to_file_the_research
      pesquisa = @originals.fetch("fornos-pesquisa")
      question = as_agent do
        Question.ask text: "A pesquisa de fornos é um documento do projeto ou uma referência para consultas futuras?", kind: "classificacao",
          options: [ "Documento do projeto", "Referência" ], context: [ pesquisa.code ], occurred_on: day(-8), **observed("fornos-pesquisa")
      end

      question.respond answer: "Documento do projeto", occurred_on: day(-7)
      as_agent { question.apply how: "mantida como documento do PROJ-1, no banco de memória", occurred_on: day(-7), **observed("fornos-pesquisa") }
    end

    def create_portfolio
      turn_on_extensions
      create_areas
      create_processes
      create_opportunities
    end

    # The official portfolio extensions, installed and on (P1-14).
    def turn_on_extensions
      EXTENSIONS.each do |name|
        Extension.create!(name:, version: Brain::Extensions.registry.manifest(name).version).turn_on
      end
    end

    def create_areas
      Area.add slug: "producao", name: "Produção", aliases: [ "cozinha", "forno" ], occurred_on: day(-9)
      Area.add slug: "atendimento", name: "Atendimento", aliases: [ "balcão" ], occurred_on: day(-9)
      Area.add slug: "financeiro", name: "Financeiro", aliases: [ "contas" ], occurred_on: day(-9)
    end

    def create_processes
      Processes::Process.add title: "Fornada da manhã", area: "producao", owner: "heitor-demo", executors: %w[ heitor-demo voce ],
        recurrence: "diaria", duration: "3h", tools: [ "forno a lenha", "balança" ], io: "massa fermentada → pães prontos às 7h",
        pains: [ "rendimento varia sem registro" ], maturity: 4, occurred_on: day(-9)
      Processes::Process.add title: "Atendimento no balcão", area: "atendimento", owner: "marina-demo", executors: %w[ marina-demo ],
        recurrence: "diaria", duration: "2h", io: "pedido do freguês → venda registrada", pains: [ "pedidos antecipados anotados em papel" ],
        maturity: 2, occurred_on: day(-9)
      Processes::Process.add title: "Fechamento mensal", area: "financeiro", owner: "sonia-demo", recurrence: "mensal", duration: "4h",
        tools: [ "planilha" ], io: "extratos e notas → fechamento conferido", maturity: 3, occurred_on: day(-9)

      DocLink.link target: "PROC-0001", kind: "playbook", ref: "https://example.com/playbooks/fornada-da-manha",
        title: "Playbook da fornada", occurred_on: day(-9)
    end

    # Six opportunities across the stages: one promoted into the plan (PROJ-5), one waiting, one suggested by the agent.
    def create_opportunities
      fornada = opportunity "Registrar o rendimento de cada fornada", area: "producao", process: "PROC-0001", goal: "GOAL-2",
        problem: "o rendimento varia e ninguém sabe por quê", suggestion: "planilha simples preenchida ao fim da fornada",
        gain: "menos perda de massa", hours_saved: 3, occurred_on: day(-8)
      pedidos = as_agent do
        opportunity "Planilha de pedidos antecipados", area: "atendimento", process: "PROC-0002",
          problem: "encomendas anotadas em papel se perdem", suggestion: "uma planilha compartilhada com o atendimento",
          occurred_on: day(-6), **observed("1a1-marina-demo")
      end
      caixa = opportunity "Conciliação automática do caixa", area: "financeiro", process: "PROC-0003", goal: "GOAL-2",
        problem: "o fechamento consome uma manhã inteira", suggestion: "importar o extrato e cruzar com as vendas do dia",
        gain: "fechamento em 1h", hours_saved: 6, occurred_on: day(-5)
      cardapio = opportunity "Cardápio digital no balcão", area: "atendimento", kind: "novo-processo",
        problem: "o freguês pergunta preço toda hora", suggestion: "QR code com cardápio e preços", gain: "balcão mais livre", occurred_on: day(-4)
      compra = opportunity "Compra coletiva de insumos", area: "financeiro", kind: "estruturante",
        problem: "cada ponto compra farinha separado", suggestion: "negociar em conjunto com outras padarias do bairro", occurred_on: day(-3)
      as_agent do
        opportunity "Painel de desperdício", area: "producao", problem: "sobra de pães no fim do dia sem medição", occurred_on: day(-2),
          **observed("reuniao-numeros")
      end

      fornada.rate impact: 4, confidence: 4, ease: 3, occurred_on: day(-1)
      as_agent do
        pedidos.rate impact: 4, confidence: 3, ease: 4, reason: "planilha simples; o atendimento já pediu", occurred_on: day(-1),
          **observed("1a1-marina-demo")
      end
      caixa.rate impact: 5, confidence: 3, ease: 3, occurred_on: day(-1)
      cardapio.rate impact: 3, confidence: 4, ease: 5, occurred_on: day(-1)
      compra.rate impact: 4, confidence: 2, ease: 2, occurred_on: day(-1)

      fornada.change_status "priorizada", occurred_on: day(-1)
      cardapio.change_status "triagem", occurred_on: day(-1)
      compra.change_status "em-espera", reason: "depende do segundo ponto abrir", occurred_on: day(-1)
      as_agent { caixa.add_evidence source: @originals.fetch("reuniao-numeros").code, prov: "observado", occurred_on: day(-3) }
      promote caixa

      DocLink.link target: cardapio.code, kind: "artefato", ref: "https://example.com/artefatos/cardapio-digital",
        title: "Protótipo do cardápio", occurred_on: day(-1)
    end

    # Only in a checkout's own data folder, never in one that is named to it: that could be an installed Brain's.
    def sample?
      Rails.env.local? && ENV["BRAIN_DATA_DIR"].blank? && SAMPLE.directory? && !Brain::Extensions::Declarative.root.nil?
    end

    # The orders of the counter (the owner's pick A of `encomendas`), each written by a command of the package and moved to its state.
    def create_orders
      Brain::Extensions::Declarative.install(SAMPLE)
      Extension.turn_on("encomendas")

      order "Bolo de fubá × 2", "Sônia-demo", day(2), "10:00", "96.00", sinal: true
      order "Pão de fermentação natural × 6", "Caio-demo", today, "17:00", "108.00", moves: %w[ comecar ]
      order "Torta de limão grande × 1", "Marina-demo", day(4), "15:00", "85.00", sinal: true
      order "Cento de pão de queijo × 3", "Heitor-demo", day(-1), "09:00", "270.00", sinal: true, observacao: "Ligar antes de entregar.", moves: %w[ comecar marcar_pronta ]
      order "Bolo de aniversário 2 kg", "Sônia-demo", day(-3), "14:00", "180.00", sinal: true, moves: %w[ comecar marcar_pronta marcar_retirada ]
    end

    def order(itens, cliente, retirada, hora, valor, moves: [], **fields)
      made = run_sample("create", "itens" => itens, "cliente" => cliente, "retirada" => retirada.iso8601, "hora" => hora, "valor" => valor, **fields.stringify_keys)
      moves.each { run_sample(it, made.slice("code")) }
    end

    def run_sample(command, params)
      ExtensionCommand.new(Brain::Extensions.registry.command("encomendas.#{command}")).call(params)
    end

    def opportunity(title, area:, kind: "melhoria-de-processo", prov: nil, source: nil, occurred_on: nil, **fields)
      Opportunities::Opportunity.add(title:, area:, kind:, prov:, source:, occurred_on:, **fields)
    end

    # The cash reconciliation becomes a project under GOAL-2, already importing the bank statement.
    def promote(opportunity)
      opportunity.promote level: "project", goal: "GOAL-2", occurred_on: day(-1)

      project = Project.find_by_code!(opportunity.project_code)
      project.add_deliverable(title: "Importar o extrato do banco", due: day(10), weight: 2).mark("em-andamento", occurred_on: day(-1))
      project.add_deliverable(title: "Cruzar o extrato com as vendas do dia", due: day(25), weight: 3)
    end
end
