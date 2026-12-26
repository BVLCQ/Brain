require "test_helper"

# What the agent step read (P4-11b; spec/07 §5, Brain 2 2.66.2): the pulls of the run itself, judged against the
# sources it had to read — those on, of an extension on, kinds not out of the count — with the same key under two
# kinds counting once, a failed read never counting as a pull, and last round's pulls never covering this one.
class AutoSync::ReadingTest < ActiveSupport::TestCase
  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    Extension.create!(name: "slack", version: "1.0.0", enabled: true)
    @slack = acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria", window: "2d", read_tools: [ "mcp__conector__ler_canal" ]) }
  end

  test "counts the pulls the run itself recorded, complete when every key pulled" do
    run = started_round
    acting_as(:agent) { @slack.report(outcome: "novidades", prov: "observado") }

    reading = AutoSync::Reading.of(run)
    assert reading.anything?
    assert reading.complete?
    assert_equal [ "slack-padaria" ], reading.pulled
    assert_empty reading.missed
  end

  test "misses the enabled source nothing pulled, naming each key once whatever the kinds behind it" do
    extensions(:google).update!(enabled: true)
    acting_as(:owner) { Source.add(kind: "gmail", key: "slack-padaria") }
    run = started_round
    acting_as(:agent) { @slack.report(outcome: "novidades", prov: "observado") }

    reading = AutoSync::Reading.of(run)
    assert_not reading.complete?, "the gmail source of the same key never pulled, and the key is named once"
    assert_equal [ "slack-padaria" ], reading.pulled
    assert_equal [ "slack-padaria" ], reading.missed
  end

  test "misses the key when none of its sources pulled, listing it once" do
    extensions(:google).update!(enabled: true)
    acting_as(:owner) { Source.add(kind: "gmail", key: "slack-padaria") }
    reading = AutoSync::Reading.of(started_round)

    assert_equal [ "slack-padaria" ], reading.missed, "one key listed under two kinds is one source to the owner"
    assert_empty reading.pulled
  end

  test "never counts a failed read as a pull" do
    run = started_round
    acting_as(:agent) { @slack.report(outcome: "falhou", error: "a conexão recusou", prov: "observado") }

    assert_equal [ "slack-padaria" ], AutoSync::Reading.of(run).missed
  end

  test "leaves out a source nobody named the tools for, and counts it once he does" do
    turn_on "jira"
    jira = acting_as(:owner) { Source.add(kind: "jira", key: "jira-reforma") }
    assert_equal [ "slack-padaria" ], AutoSync::Reading.of(started_round).missed, "running again would not read it"

    acting_as(:owner) { jira.revise(read_tools: [ "mcp__conector__buscar" ]) }
    assert_equal [ "jira-reforma", "slack-padaria" ], AutoSync::Reading.of(Run.last).missed
  end

  test "leaves github, drive-doc, drive and granola out of the count, and says there is nothing to read when only they remain" do
    @slack.update!(enabled: false)
    extensions(:google).update!(enabled: true)
    Extension.create!(name: "git_repos", version: "1.0.0", enabled: true)
    Extension.create!(name: "granola", version: "1.0.0", enabled: true)
    acting_as(:owner) do
      Source.add(kind: "github", key: "bvlcq-brain")
      Source.add(kind: "drive-doc", key: "receita-do-pao")
      Source.add(kind: "drive", key: "fornada")
      Source.add(kind: "granola", key: "notas-da-reuniao")
    end
    run = started_round

    reading = AutoSync::Reading.of(run)
    assert_not reading.anything?, "no pull is expected of the kinds that leave no trace when nothing changed"
    assert_empty reading.missed
    assert_empty reading.pulled
  end

  test "reads only the sources of an extension that is on, and only those that are on" do
    extensions(:google).update!(enabled: true)
    turn_on "jira"
    acting_as(:owner) do
      Source.add(kind: "jira", key: "jira-reforma", read_tools: [ "mcp__conector__buscar" ])
      Source.add(kind: "gcal", key: "calendario", window: "2d")
    end
    @slack.update!(enabled: false)
    turn_off "jira"

    reading = AutoSync::Reading.of(started_round)
    assert_equal [ "calendario" ], reading.missed, "a source that is off and one whose extension is off read nothing"
    assert_equal [ "calendario" ], reading.sources.map(&:key)
  end

  test "counts a windowed kind of google, which says nothing of being quiet, and never one no extension here reads" do
    extensions(:google).update!(enabled: true)
    @slack.update!(enabled: false)
    acting_as(:owner) { %w[ gmail gcal ].each { |kind| Source.add(kind:, key: "#{kind}-da-padaria") } }
    Source.new(kind: "balcao", key: "caderno-da-loja", window: "2d").save!(validate: false)

    assert_equal %w[ gcal-da-padaria gmail-da-padaria ], AutoSync::Reading.of(started_round).missed.sort
  end

  test "judges each run by its own pulls: last round's never cover this one" do
    first = started_round
    acting_as(:agent) { @slack.report(outcome: "novidades", prov: "observado") }
    first.update!(status: Run::STATUSES[:succeeded], finished_at: Time.current)

    assert AutoSync::Reading.of(first).complete?

    travel 1.hour
    assert_equal [ "slack-padaria" ], AutoSync::Reading.of(started_round).missed,
      "the pull happened before this run began: this round read nothing so far"
  end

  private
    # A round of the Auto-sync, begun and left waiting: its created_at is when its pulls start counting.
    def started_round
      acting_as(:owner) { AutoSync.start_now }
    end
end
