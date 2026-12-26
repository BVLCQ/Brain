require "test_helper"

# Pular (U6, P8-04b): one task of his for the step, found by its address, closed by doing the step.
class Setup::SkipTest < ActiveSupport::TestCase
  setup { @step = Setup.new.find("sobre") }

  test "offers it on what only he knows, never on who he is or on a step that asks nothing" do
    assert_equal %w[ sobre agente conectores planejamento ], Setup.new.steps.select(&:skippable?).map(&:key)
  end

  test "leaves one task of his, however many times he skips" do
    task = skip

    assert_equal [ "Completar seu perfil", "mine", "/configuracao/sobre", "Configuração", Person.owner ], [ task.title, task.list, task.link, task.origin, task.owner ]
    assert_no_difference([ -> { Task.count }, -> { Event.count } ]) { assert_equal task, skip }
  end

  test "finds the task another tab left after this request had read there was none" do
    Task.cache do
      assert_empty Setup::Skip.tasks([ @step ])
      raw = Task.lease_connection.raw_connection
      raw.execute(<<~SQL)
        INSERT INTO tasks (code, title, list, status, priority, owner_id, link, opened_on, created_at, updated_at)
        VALUES ('TASK-9999', 'Completar seu perfil', 'mine', 'aberta', 'normal', #{Person.owner.id}, '/configuracao/sobre', '2026-08-11', '2026-08-11', '2026-08-11')
      SQL
      other = Task.uncached { Task.last }
      raw.execute(<<~SQL)
        INSERT INTO events (action, eventable_type, eventable_id, presence, actor_kind, source, occurred_on, created_at)
        VALUES ('task_opened', 'Task', #{other.id}, 'owner', 'owner', '#{Setup::Skip::SOURCE}', '2026-08-11', '2026-08-11')
      SQL
      assert_no_difference(-> { Task.uncached { Task.count } }) { assert_equal other, skip }
    end
  end

  test "is closed by doing the step, with what he gave as its documents, and skipped again opens another" do
    task = skip
    acting_as(:owner) { Setup::Skip.new(@step).settle(documents: [ "SRC-0901" ]) }

    assert_equal [ "fechada", "Feito na Configuração, no passo “Sobre você”" ], [ task.reload.status, task.closure.how ]
    assert_equal [ "SRC-0901" ], task.events.where(action: "task_closed").sole.particulars["documents"]
    assert_not_equal task, skip
  end

  test "opens beside a task of the same words that is not the step's, which doing the step leaves alone" do
    his = acting_as(:owner) { Task.open(title: "Completar seu perfil") }
    task = skip

    assert_not_equal his, task
    acting_as(:owner) { Setup::Skip.new(@step).settle }
    assert_equal %w[ aberta fechada ], [ his, task ].map { it.reload.status }
  end

  test "is no task an agent opened with the same link, nor one he linked by hand, and closes neither" do
    agents = acting_as(:agent) { Task.open(title: "Ligar para a contadora", link: @step.path, prov: "doc", source: Setup::Skip::SOURCE) }
    relayed = acting_as(:relay) { Task.open(title: "Medir o forno novo", link: @step.path, source: Setup::Skip::SOURCE, not_duplicate_of: [ agents.code ]) }
    his = acting_as(:owner) { Task.open(title: "Rever o meu perfil com a sócia", link: @step.path, not_duplicate_of: [ agents.code, relayed.code ]) }
    others = [ agents, relayed, his ]
    assert_equal :missing, Setup.new.lines.find { it.step == @step }.standing

    task = skip
    assert_not_includes others, task
    acting_as(:owner) { Setup::Answers.new(work: "Cuido da padaria").save }
    assert_equal %w[ aberta aberta aberta fechada ], [ *others, task ].map { it.reload.status }
  end

  test "is refused before he said who he is, and writes nothing" do
    Person.where(owner: true).update_all(owner: false)

    assert_no_difference [ -> { Task.count }, -> { Event.count } ] do
      assert_equal "Primeiro diga quem é você: a tarefa precisa de um dono.", assert_raises(Brain::Error::Validation) { skip }.message
    end
  end

  test "says where he stands in each step, and does not resume at one he skipped" do
    acting_as(:owner) { Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save }
    assert_equal [ [ "sobre", :missing, nil ] ], stand("sobre")
    assert_equal "sobre", Setup.new.resume.key

    task = skip
    assert_equal [ [ "sobre", :skipped, task ] ], stand("sobre")
    assert_equal Setup.new.steps.last, Setup.new.resume
    acting_as(:owner) { Setup::Answers.new(work: "Cuido da padaria").save }
    assert_equal [ [ "sobre", :settled, nil ] ], stand("sobre")
  end

  private
    def skip
      acting_as(:owner) { Setup::Skip.new(@step).open }
    end

    def stand(key)
      Setup.new.lines.select { it.step.key == key }.map { [ it.step.key, it.standing, it.task ] }
    end
end
