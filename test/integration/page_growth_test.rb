require "test_helper"

# No page costs more because Brain holds more (P10-04): with three times the goals, projects, tasks, decisions, documents, people,
# wins, questions, conversations and jobs, each page of the menu asks the same number of queries; and so does a record's page with
# three times the rows of its own. The bakery alone hides a query per project, which is five for its four and three hundred for a real
# person's. What is not grown: the versions of a document, the messages of a question, and what blocks a task.
class PageGrowthTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, QueryCounting

  # Configurações and the first setup list none of these; an extension's pages are its own tests'.
  LEFT_OUT = %r{\A/(configuracoes|configuracao|sem-conexao)}

  test "asks the same queries of every page however much there is" do
    get dev_session_path
    paths = RoutePages.core.reject { it.match?(LEFT_OUT) } + [ "/planejamento/PROJ-91", "/ir-para?q=assar", "/ir-para?q=naoconsta" ]
    grow 4
    before = paths.index_with { queries_of(it) }
    grow 8

    assert_operator paths.size, :>, 20
    assert_empty paths.filter_map { |path| queries_of(path).then { "#{path}: #{before[path]} → #{it}" if it > before[path] } }
  end

  private
    def queries_of(path)
      get path
      assert_includes 200..399, response.status, path
      queries_in { get path }
    end

    def grow(count)
      owner, today = people(:voce), Current.today
      from = @grown.to_i
      @grown = from + count

      (from...@grown).each do |index|
        code = 7000 + index
        goal = Goal.create!(code: "GOAL-#{code}", title: "Assar mais #{index}")
        project = goal.projects.create!(code: "PROJ-#{code}", title: "Assar no forno #{index}", owner:)
        deliverable = project.deliverables.create!(code: "PROJ-#{code}.1", title: "Assar a leva #{index}", due_on: today + (index % 3) - 1)
        done = project.deliverables.create!(code: "PROJ-#{code}.2", title: "Assar o teste #{index}", state: "feito", done_on: today)
        person = Person.create!(slug: "ajudante-#{index}-demo", name: "Ajudante #{index}")
        original = original_of(index)
        artifact = Artifact.create!(original:, kind: "reuniao", title: "Assar em dupla #{index}", occurred_on: today, project_codes: [ project.code ], deliverable_code: deliverable.code)
        artifact.artifact_people.create!(person:)

        task = task_of(index, owner:, project:, deliverable:, due_on: today + (index % 5) - 2, source: original.code)
        task.involvements.create!(person:)
        task_of("e#{index}", owner: person, list: "waiting", project:)
        task_of("f#{index}", owner:, project:, status: "fechada").create_closure!(how: "feito", closed_on: today)
        decision = Decision.create!(code: "DEC-#{code}", title: "Assar cedo #{index}", decided_on: today, project:, source: original.code)
        decision.deciders.create!(person:)
        [ project, done, task ].each_with_index { |ref, at| Win.create!(code: "WIN-#{code}#{at}", title: "Assou #{index} #{at}", delivered_on: today, ref:) }
        Question.create!(code: "ASK-#{code}", text: "Assar às #{index}?", dedupe_key: "assar #{index}", asked_on: today, source: original.code)
        grow_records(index, code, original)
        Proposal.create!(code: "PROP-#{code}", kind: "atualizar-acao", summary: "Vale assar #{index}?", target: task, evidence: "SRC-0901", proposed_on: today)
      end
    end

    # What the records the pages open (RoutePages::SAMPLES) list of their own: GOAL-91's projects, PROJ-91's plan, marina-demo's and
    # TASK-0902's rows, the turns of a conversation; and one more conversation and job.
    def grow_records(index, code, original)
      owner, baker, reforma, today = people(:voce), people(:marina_demo), projects(:reforma), Current.today
      theirs = goals(:sem_sustos).projects.create!(code: "PROJ-8#{index}", title: "Pintar a parede #{index}", owner:)
      part = reforma.deliverables.create!(code: "PROJ-91.#{100 + index}", title: "Pintar o teto #{index}", state: "feito", done_on: today)
      task = task_of("r#{index}", owner:, project: reforma, deliverable: part)
      [ task, tasks(:forno_novo) ].each_with_index { |of, at| of.notes.create!(body: "andou #{index} #{at}", author: "owner") }
      task.involvements.create!(person: baker)
      task_of("s#{index}", owner: baker, list: "waiting", project: reforma)
      [ reforma, theirs ].each_with_index do |project, at|
        Decision.create!(code: "DEC-8#{code}#{at}", title: "Pintar cedo #{index} #{at}", decided_on: today, project:).deciders.create!(person: baker)
        Win.create!(code: "WIN-8#{code}#{at}", title: "Pintou #{index} #{at}", delivered_on: today, ref: project)
      end
      [ "GOAL-91", "PROJ-91" ].each { PlanChange.create!(node_code: it, kind: "revised", diff: "prazo", reason: "obra #{index}", approval_presence: "owner", changed_on: today) }
      Artifact.create!(original: original_of("obra #{index}"), kind: "reuniao", title: "Obra #{index}", occurred_on: today, project_codes: [ reforma.code ]).artifact_people.create!(person: baker)
      DocLink.create!(target_code: part.code, kind: "outro", ref: "https://example.com/#{index}", title: "Planta #{index}", linked_on: today)
      [ conversations(:forno), Conversation.create!(title: "E a obra #{index}?", presence: "owner", actor_kind: "owner", last_asked_at: Time.current) ].each do |conversation|
        conversation.turns.create!(position: 100 + index, question: "E a obra #{index}?", presence: "owner", actor_kind: "owner", answer: conversation_turns(:forno_1).answer)
      end
      Run.create!(kind: "demo", status: "concluido", attempts: 1, presence: "owner", actor_kind: "owner", finished_at: Time.current)
    end

    def task_of(name, owner:, list: "mine", **attributes)
      number = 7000 + Task.where("code LIKE 'TASK-7%'").count
      Task.create!(code: "TASK-#{number}", title: "Assar #{name.to_s.tr("0-9", "g-p")}pao", owner:, list:, opened_on: Current.today - 20, **attributes)
    end

    def original_of(index)
      acting_as(:owner) { Original.capture(io: StringIO.new("assar #{index}"), filename: "assar-#{index.to_s.parameterize}.md") }
    end
end
