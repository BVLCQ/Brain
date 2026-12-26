require "test_helper"

# The sources of Slack, Jira and Granola that were on Fontes before their extensions existed (P4-13c): the Core held their
# kinds, nothing read them, and no `extensions` row was ever written for them. The upgrade has no migration, so what is
# asked here is what the new code makes of those rows as they are.
class Source::FromBeforeTest < ActiveSupport::TestCase
  KINDS = { "slack" => "Slack", "jira" => "Jira", "granola" => "Granola" }.freeze

  setup do
    @before = KINDS.keys.to_h do |kind|
      source = Source.new(kind:, key: "#{kind}-da-padaria", window: "2d", read_tools: [ "ler_#{kind}" ], last_pulled_at: 3.days.ago, consecutive_failures: 1, last_error: "timeout")
      source.save!(validate: false)
      [ kind, source.reload.attributes ]
    end
  end

  test "keeps each one as it was, valid and by the same name, stopped until he turns its extension on, and turns nothing on by itself" do
    each_source do |source, kind, title|
      assert source.valid?
      assert_equal [ title, title, false ], [ source.registered_kind.label, source.registered_kind.extension_title, source.extension_on? ]
      assert_equal @before[kind], source.attributes
    end
    assert_empty Extension.where(name: KINDS.keys)
  end

  test "reads each one from where it stopped once its extension is on, whether it is the first time, off or on again" do
    each_source do |source, kind, _|
      [ true, false, true ].each do |on|
        acting_as(:owner) { on ? Extension.turn_on(kind) : Extension.find_by!(name: kind).turn_off }
        assert_equal [ on, on, @before[kind] ], [ source.extension_on?, taken?(source), source.reload.attributes ], "#{kind} #{on}"
      end
      assert_equal [ [ "ler_#{kind}" ], 3.days.ago.to_date ], [ source.tools_for("claude-code"), source.last_pulled_at.to_date ]
    end
  end

  test "takes each one off and brings it back on its own row, with its extension never on, on and off again" do
    each_source do |source, kind, _|
      [ -> { }, -> { Extension.turn_on(kind) }, -> { Extension.find_by!(name: kind).turn_off } ].each do |switch|
        acting_as(:owner) do
          switch.call
          Source.find(source.id).remove
          assert_not Source.exists?(source.id)
          Event.where(action: "source_removed").last.undo
        end
        assert_equal @before[kind].slice("id", "kind", "key", "window", "read_tools", "enabled"),
          Source.find(source.id).attributes.slice("id", "kind", "key", "window", "read_tools", "enabled")
      end
    end
  end

  test "still switches and edits one whose extension is off" do
    each_source do |source, _, _|
      acting_as(:owner) { source.revise(enabled: false, window: "3d") }
      assert_equal [ false, "3d" ], [ source.reload.enabled, source.window ]
    end
  end

  private
    def each_source = KINDS.each { |kind, title| yield Source.find_by!(kind:), kind, title }

    # Whether the agent's report of a read is taken, with nothing kept of it.
    def taken?(source)
      Source.transaction(requires_new: true) do
        acting_as(:agent) { source.report(outcome: "novidades", prov: "observado") }
        raise ActiveRecord::Rollback
      end
      true
    rescue Brain::Error::Validation
      false
    end
end
