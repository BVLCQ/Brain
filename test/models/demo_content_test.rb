require "test_helper"
require "support/package_fixtures"

# The bakery demo (P1-19, A-07). `reset` replaces the database it runs in, so each test builds it in a scratch database
# of its own and puts the test database back afterwards.
class DemoContentTest < ActiveSupport::TestCase
  include PackageFixtures

  self.use_transactional_tests = false

  setup do
    @connected = ActiveRecord::Base.connection_db_config
    @scratch = Rails.root.join("tmp/demo_content_test-#{Process.pid}.sqlite3")
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: @scratch.to_s)
  end

  teardown do
    Rails.env = "test"
    ActiveStorage::Blob.find_each { it.service.delete(it.key) } if ActiveStorage::Blob.table_exists?
  ensure
    ActiveRecord::Base.establish_connection(@connected)
    ScratchDatabase.remove(@scratch)
  end

  test "previews no package outside a demo's own folder" do
    assert_raises(Brain::Error::Usage) { DemoContent.preview }
  end

  test "resets to the same counts every time" do
    DemoContent.reset
    first = DemoContent.counts
    DemoContent.reset

    assert_equal first, DemoContent.counts
    assert_equal 1, Person.where(owner: true).count
    assert_equal [ 5, 3, 5, 13 ], [ Person.count, Goal.count, Project.count, Task.count ]
    assert_equal({ "TASK" => 13, "DEC" => 5, "SRC" => 5, "PROJ" => 5 }, IdSequence.where(prefix: %w[ TASK DEC SRC PROJ ]).to_h { [ it.prefix, it.last_number ] })
  end

  # In a folder of the test's own: a checkout's own data folder is the only one the sample goes to.
  test "installs the sample extension with its orders, twice with the same result, and nowhere a data folder is named" do
    with_sample do
      2.times do
        DemoContent.reset
        assert_empty Brain::Extensions.registry.broken
        assert_equal %w[ encomendas opportunities processes ], Extension.on.order(:name).pluck(:name)
        assert_equal %w[ recebida producao recebida pronta retirada_feita ], ExtensionRecord.order(:code).pluck(:state)
        assert_equal %w[ ENC-0001 ENC-0005 ], ExtensionRecord.order(:code).pluck(:code).values_at(0, -1)
        assert_equal DemoContent::SAMPLE.glob("**/*").select(&:file?).map { it.relative_path_from(DemoContent::SAMPLE).to_s }.sort,
          @packages.join("encomendas").glob("**/*").select(&:file?).map { it.relative_path_from(@packages.join("encomendas")).to_s }.sort
      end
      assert_equal [ [ "Pão de fermentação natural × 6", true, true ] ], ExtensionRecord.all.map(&:reading).filter_map { [ it["title"], *it["computed"].values_at("sem_sinal", "retira_hoje") ] if it["computed"]["sem_sinal"] }
      assert_match "Bolo de fubá × 2", Export::Kind.find("encomendas_resumo").build.call.sections.to_s

      FileUtils.rm_rf(@packages.join("encomendas"))
      ENV["BRAIN_DATA_DIR"] = @packages.to_s
      DemoContent.reset
      assert_not @packages.join("encomendas").exist?
      ENV.delete("BRAIN_DATA_DIR")
      assert DemoContent.new.send(:sample?)
      environment, Rails.env = Rails.env, "production"
      assert_not DemoContent.new.send(:sample?), "never in an installed Brain, the preview's included, where the folder is his"
    ensure
      Rails.env = environment if environment
      ENV.delete("BRAIN_DATA_DIR")
    end
  end

  test "builds the plan, the tasks, the review items, the documents and the portfolio" do
    DemoContent.reset

    assert Goal.all.all? { it.projects.any? { |project| project.deliverables.any? } }, "every goal has a project with deliverables"
    assert_equal Task::LISTS.sort, Task.distinct.pluck(:list).sort
    assert_equal Task::STATUSES.sort, Task.distinct.pluck(:status).sort
    assert_equal [ "TASK-0002" ], Task.blocked.pluck(:code)
    assert_equal [ "TASK-0012" ], Task.parked.pluck(:code)
    assert Task.where(due_suggested: true).exists?
    assert_equal [ "TASK-0008" ], Task.late.pluck(:code)

    assert_equal "substituida", Decision.find_by_code!("DEC-0001").status
    assert_equal 2, Win.count
    assert_equal [ "proposal", "proposal", "ask", "ask" ], ReviewQueue.new.items.map(&:kind), "the second ask: the denied permission of a resumed session (P4-10)"
    assert_equal %w[ agent system ], Question.pending.order(:id).map { it.events.find_by!(action: "question_asked").presence }, "asked by the agent, and recorded by the system"
    permission = Question.find_by!(kind: "permissao")
    assert_equal [ "ASK-0003", "run-#{permission.run_record.id}" ], [ permission.code, permission.run ], "born from the run that was denied"
    assert_equal "mcp__github__get_issue", permission.allow_rule, "the rule its liberar sempre would grant"

    processed = Original.where(status: "processed")
    assert_equal 4, processed.count
    assert processed.all? { it.artifact.present? && it.file.attached? }
    assert_equal 1, Original.awaiting_artifact.count

    assert_equal %w[ opportunities processes ], Extension.on.order(:name).pluck(:name)
    assert_equal 3, Processes::Process.count
    assert_equal 6, Opportunities::Opportunity.count
    assert_equal "PROJ-5", Opportunities::Opportunity.find_by!(status: "em-andamento").project_code
  end

  test "records every change with its event, in the voice that may make it" do
    DemoContent.reset

    assert_equal %w[ agent owner system ], Event.distinct.pluck(:presence).sort
    assert_equal "system", Event.where(action: "question_asked").where.not(actor_kind: "agent").sole.presence, "a denied permission is recorded by the system"
    assert Event.where(presence: "agent").all? { it.prov.present? }, "an agent always states its provenance"
    assert_equal Task.count, Event.where(action: "task_opened").count
  end

  # Issue #232: an original is captured at 10:00 of its day in the machine's zone, which at UTC+14 is the day before in
  # UTC, so its processed event is dated in that zone too.
  test "dates each processed original on its capture day in the machine's zone" do
    zone = ActiveSupport::TimeZone["Pacific/Kiritimati"]
    Current.set(zone:) { DemoContent.reset }

    processed = Original.where(status: "processed").includes(:events)
    assert_equal 4, processed.size
    processed.each do |original|
      captured_on = original.captured_at.in_time_zone(zone).to_date
      assert_not_equal original.captured_at.utc.to_date, captured_on, "#{original.code} is captured on another day in UTC"
      assert_equal captured_on, original.events.find_by!(action: "original_processed").occurred_on, original.code
    end
  end

  test "scales with generated tasks around the demo" do
    DemoContent.scale(20)

    assert_equal 13 + 20, Task.count
    assert_equal 5 + 5, Decision.count
    assert_equal 5 + 2, Original.count
    assert_equal Task::STATUSES.sort, Task.where("code > ?", "TASK-0013").distinct.pluck(:status).sort
  end

  test "scales every kind of record a page lists, not the tasks alone (P10-04)" do
    DemoContent.reset
    kinds = [ TaskNote, Conversation, Question, Proposal, Person, Win, Goal, Project, Processes::Process, Opportunities::Opportunity, Run ]
    before = kinds.index_with(&:count)

    DemoContent.scale(100)

    kinds.each { |kind| assert_operator kind.count, :>, before[kind], kind.name }
  end

  test "dates nothing generated later than now" do
    scale, morning = DemoContent::Scale.new(1), Time.utc(2026, 12, 14, 12)

    Current.set(zone: "America/Sao_Paulo") do
      assert_equal morning, scale.moment_of(Date.new(2026, 12, 14), now: morning)
      assert_equal Time.utc(2026, 12, 13, 15), scale.moment_of(Date.new(2026, 12, 13), now: morning)
    end
  end

  test "refuses to replace a production database, except the preview's" do
    DemoContent.reset
    Rails.env = "production"

    assert_raises(Brain::Error::Usage) { DemoContent.reset }
    assert_equal 13, Task.count
  end

  test "casts the people of the test fixtures" do
    fixtures = YAML.load_file(Rails.root.join("test/fixtures/people.yml"))
    aliases = YAML.load_file(Rails.root.join("test/fixtures/person_aliases.yml"))

    cast = fixtures.map do |label, person|
      { slug: person["slug"], name: person["name"], role: person["role"], relation: person["relation"], email: person["email"],
        owner: person["owner"] || nil, aliases: aliases.values.select { it["person"] == label }.map { it["name"] }.presence }.compact
    end

    assert_equal cast, DemoContent::CAST
  end
end
