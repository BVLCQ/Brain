# What stands around the generated tasks (DemoContent::Scale), each at the pace of its EVERY: how many tasks go by before the
# next one. Everything is written through its domain method, but for the rounds and the register's rows, which the app itself
# writes as they happen and no verb makes afterwards. TASK-0003, which every list shows, gathers a long history.
class DemoContent::Scale::Around
  EVERY = { person: 50, goal: 250, conversation: 20, question: 40, proposal: 40, process: 100, opportunity: 50, doc_link: 50, note: 20 }.freeze
  # The newest of each that still wait for the owner.
  WAITING = { question: 5, proposal: 10 }.freeze
  STEPS = %w[ services repositories agent focus folders memory exports backup brief update ].freeze
  LONG = "TASK-0003"

  # What memory answers with here, in the shape of Memory::Recall: a conversation keeps the answer it was given.
  Router = Struct.new(:answer) do
    def recall(_question) = answer
  end

  def initialize(count, scale:)
    @count, @scale = count, scale
    @random = Random.new(count)
  end

  # What the tasks of the batch may name.
  def before(batch)
    each(:person, batch) do |index|
      name = "#{@scale.word(index).capitalize}-demo"
      Person.add(name:, role: "equipe", relation: "equipe", aliases: [ "Dona #{name}" ])
    end
    each(:goal, batch) { add_goal(it) }
  end

  def after(batch)
    each(:conversation, batch) { converse(it) }
    each(:question, batch) { ask(it) }
    each(:proposal, batch) { propose(it) }
    each(:process, batch) { add_process(it) }
    each(:opportunity, batch) { add_opportunity(it) }
    each(:doc_link, batch) { DocLink.link(target: "PROC-0001", kind: "outro", ref: "https://example.com/#{@scale.word(it)}", title: "Página #{@scale.word(it)}") }
    each(:note, batch) { Task.find_by_code!(LONG).add_note("andou mais um pouco: #{@scale.word(it)}") }
    batch.map { @scale.day_of(it) }.uniq.each { live_through(it) }
  end

  private
    def each(kind, batch)
      batch.select { (it % EVERY.fetch(kind)).zero? }.each { |index| @scale.on(@scale.day_of(index)) { yield index } }
    end

    def waiting?(kind, index)
      index >= @count - (WAITING.fetch(kind) * EVERY.fetch(kind))
    end

    # Three projects of four deliverables. A past goal's are delivered.
    def add_goal(index)
      name, day = @scale.word(index), Current.today
      goal = Goal.add(title: "Meta #{name}", horizon: day + 90, why: "gerada para volume")
      3.times do |number|
        project = goal.add_project(title: "Projeto #{name} #{number}", owner: "voce")
        4.times do |part|
          deliverable = project.add_deliverable(title: "Entregável #{name} #{number}.#{part}", due: day + (20 * (part + 1)), weight: part + 1)
          deliverable.mark("feito", on: day) if @scale.past?(index) || part.zero?
        end
      end
    end

    def converse(index)
      answer = { "parts" => [ { "leg" => "record", "text" => "Gerada para volume.", "source" => LONG } ], "legs" => { "record" => "answered" } }
      conversation = Conversation.ask("O que ficou decidido sobre #{@scale.word(index)}?", router: Router.new(answer)).conversation
      (index / 20 % 3).times { Conversation.ask("E depois?", conversation:, router: Router.new(answer)) }
    end

    def ask(index)
      question = as_agent { Question.ask(text: "Quem cuida de #{@scale.word(index)}?", kind: "outro", options: %w[ Eu Outra ], prov: "observado", source: "SRC-0001") }
      question.respond(answer: "Eu") unless waiting?(:question, index)
    end

    # For a task each its own, so no two are one proposal.
    def propose(index)
      target = Task.active.order(id: :desc).offset(index % 7).first
      proposal = as_agent { Proposal.propose(kind: "atualizar-acao", target: target.code, evidence: "SRC-0001", summary: "Vale rever #{@scale.word(index)}?", prov: "observado", source: "SRC-0001") }
      proposal.reject(reason: "fica como está") unless waiting?(:proposal, index)
    end

    def add_process(index)
      Processes::Process.add title: "Rotina #{@scale.word(index)}", area: %w[ producao atendimento financeiro ][index / 100 % 3], owner: "heitor-demo",
        executors: %w[ heitor-demo voce ], recurrence: "mensal", duration: "1h", maturity: 1 + (index / 100 % 5)
    end

    def add_opportunity(index)
      Opportunities::Opportunity.add title: "Oportunidade #{@scale.word(index)}", area: %w[ producao atendimento financeiro ][index / 50 % 3],
        problem: "demora", suggestion: "planilha", hours_saved: @random.rand(1..20)
    end

    # A day of the app by itself: two rounds, the calls they made, and the morning's brief.
    def live_through(day)
      return if day >= Current.today || Narrative.exists?(kind: "brief", written_on: day)

      @scale.on(day) do
        ApplicationRecord.transaction do
          as_agent { Narrative.write(kind: "brief", body: "## Hoje\n- #{LONG} segue aberta.", prov: "observado") }
          2.times { keep_round }
          4.times { EgressEntry.create!(purpose: "update.check", host: "example.com", classification: "remote", allowed: true, bytes_out: 0, payload_class: "none") }
        end
      end
    end

    def keep_round
      now = Time.current
      run = Run.create!(kind: AutoSync::KIND, status: Run::STATUSES[:succeeded], arguments: {}, attempts: 1, presence: "system", actor_kind: "system")
      STEPS.each_with_index do |key, position|
        run.steps.create!(position:, key:, label: Run.kinds.fetch(AutoSync::KIND).label(key), state: Run::Step::STATES[:done], message: "sem novidade", started_at: now, finished_at: now)
      end
    end

    def as_agent(&) = Current.set(**DemoContent::AGENT, &)
end
