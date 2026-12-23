require "test_helper"

# The last run of Saúde's checks (spec/08 §6): what the page, Visão geral, `brain health --json` and `brain_health` read,
# and the one place a fix runs from, "Corrigir tudo o que é seguro" included.
class Health::ReportTest < ActiveSupport::TestCase
  include TaskTestHelper
  include ConnectedAgent

  setup { @cache, Rails.cache = Rails.cache, ActiveSupport::Cache::MemoryStore.new }
  teardown { Rails.cache = @cache }

  test "keeps a run for a while, with when it ran, then runs the checks again" do
    first = Health::Report.current
    @health_machine.mode = 0o755

    travel 14.minutes
    assert_equal "ok", Health::Report.current[:instance].level
    assert_equal first[:instance].checked_at, Health::Report.current[:instance].checked_at

    travel 2.minutes
    assert_equal "aviso", Health::Report.current[:instance].level
    assert_equal Time.current, Health::Report.current[:instance].checked_at
  end

  test "runs the checks again once a copy ended, or its door or its folder changed, and not for one dated ahead of the clock" do
    ended = ->(at) { Run.create!(kind: "backup", status: Run::STATUSES[:succeeded], presence: "system", actor_kind: "system", attempts: 1, arguments: {}, finished_at: at) }
    changes = { ended: -> { ended.(Time.current) }, door: -> { acting_as(:owner) { DoorSetting.new(door: "backup").turn_on } },
      folder: -> { Preference.current.update!(updated_at: Time.current) }, restore: -> { Backup::Restore.job.start({ "at" => "x" }) } }

    changes.each do |what, change|
      travel 1.minute
      before = Health::Report.run
      travel 1.minute
      assert_equal before[:backup].checked_at, Health::Report.current[:backup].checked_at, what
      change.call
      assert_equal Time.current, Health::Report.current[:backup].checked_at, what
    end

    travel 1.minute
    before = Health::Report.run
    ended.(2.years.from_now)
    travel 1.minute
    assert_equal before[:backup].checked_at, Health::Report.current[:backup].checked_at
  end

  test "lists the problems worst first, and the rest apart" do
    connect_agent
    @health_machine.mode = 0o755
    @health_machine.quick_checks["primary"] = "broken"

    report = Health::Report.run

    assert_equal %w[ database instance ], report.problems.map(&:check)
    assert_not_includes report.in_order.map(&:check), "instance"
  end

  test "runs one check's fix and the checks again" do
    @health_machine.mode = 0o755

    report, event = acting_as(:owner) { Health::Report.run.fix("instance") }

    assert_equal "ok", report[:instance].level
    assert_equal "health_instance_repaired", event.action
  end

  test "refuses to fix a check that is in order or has no fix" do
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Health::Report.run.fix("instance") } }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Health::Report.run.fix("nada") } }
    assert_equal "nada: não há o que consertar agora.", error.message
  end

  # What he reads in ⌘K sends him here, and the last run may be from before (issue #112).
  test "runs again once a search is in doubt, and not for one that is not" do
    Search.repair
    Health::Report.run
    assert_nil Search::Query.new("xyzzy").doubt
    assert Rails.cache.exist?(Health::Report::CACHE_KEY)

    Search.index.remove(tasks(:forno))
    assert Search::Query.new("xyzzy").doubt
    assert_not Rails.cache.exist?(Health::Report::CACHE_KEY)
  end

  # spec/08 §6: "Corrigir tudo o que é seguro" applies the fixes that carry no risk, and only those.
  test "fixes everything safe that asks for a fix, and never a fix that is not safe" do
    @health_machine.mode = 0o755
    @health_machine.service = :disabled
    @health_machine.free_bytes = 300.megabytes
    @health_machine.data_dir.join("storage").mkpath
    @health_machine.data_dir.join("production.sqlite3").write("antigo")
    @health_machine.data_dir.join("storage/production.sqlite3").write("novo")
    @health_machine.quick_checks["queue"] = "Page 7: btreeInitPage() returns error code 11"

    report, fixed = acting_as(:owner) { Health::Report.run.fix_safe }

    assert_equal %w[ instance service ], fixed.sort
    assert_equal "erro", report[:database].level
    assert_empty [ @health_machine.reindexed, @health_machine.copies ].flatten, "the bulk fix ran the database fix"
    assert_empty Event.where(action: "health_database_repaired")
    assert_equal [ 0o700, 1 ], [ @health_machine.mode, @health_machine.enabled ]
    assert_equal "erro", report[:disk].level
    assert_equal "aviso", report[:storage].level
    assert_equal "antigo", @health_machine.data_dir.join("production.sqlite3").read
    assert_empty Event.where(action: "health_storage_repaired")
  end

  test "fixes nothing when nothing safe asks for a fix" do
    _report, fixed = acting_as(:owner) { Health::Report.run.fix_safe }

    assert_empty fixed
    assert_empty Event.where("action LIKE 'health_%'")
  end

  test "refuses the safe fixes to an agent alone and to an unattended run, fixing none" do
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      @health_machine.mode = 0o755
      @health_machine.service = :disabled

      assert_raises(refusal) { acting_as(who) { Health::Report.run.fix_safe } }
      assert_equal [ 0o755, 0 ], [ @health_machine.mode, @health_machine.enabled ], who
    end
  end

  test "lets an agent relaying the owner run the safe fixes" do
    @health_machine.mode = 0o755

    _report, fixed = acting_as(:relay) { Health::Report.run.fix_safe }

    assert_equal %w[ instance ], fixed
    assert_equal "pode registrar", Event.find_by!(action: "health_instance_repaired").quote
  end

  # Every presence reads the checks: they change nothing.
  test "lets every presence read the checks" do
    Current::PRESENCES.each { |presence| assert_equal Health::Checks.all.size, Current.set(presence:) { Health::Report.current.findings.size } }
  end
end
