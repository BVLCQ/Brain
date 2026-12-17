require "test_helper"

# The activity drawer's words (E-10, #273): every action Brain records has its own line in the locale, so none is worded
# by a guess from how its name ends (`update_started` read "começou a desinstalar" because uninstall_started ends the
# same way), and no line is left for an action nobody records. Only what nobody declared, a Brain 2 event kept as
# history, falls back to a generic verb.
class ActivityLinesTest < ActiveSupport::TestCase
  LOCALE = :"pt-BR"
  # What a line may interpolate besides the event's particulars.
  RECORD = "record"

  test "gives every action Brain records its own line" do
    actions = EventActions.all

    assert_operator actions.size, :>=, 100
    assert_includes actions, "update_started"
    assert_includes actions, "opportunity_promoted"
    assert_empty actions.reject { I18n.exists?("activities.actions.#{it}", LOCALE) }, "an action with no line of its own in activities.actions"
  end

  test "keeps no line for an action nobody records" do
    assert_empty lines.keys.map(&:to_s) - EventActions.all, "a line in activities.actions for no action"
  end

  test "knows each event a Saúde fix records" do
    written = Rails.root.join("app/models/health/fix.rb").read.scan(/"(health_\w+)"/).flatten

    assert_not_empty written
    assert_empty written - EventActions.health
  end

  test "words every value a line asks for, when an older event lacks it" do
    asked = asked_by.values.flatten.uniq - [ RECORD ]
    missing = I18n.t("activities.missing", locale: LOCALE).keys.map(&:to_s)

    assert_empty asked - missing, "a particular a line asks for with no word in activities.missing"
    assert_empty missing - asked, "a word in activities.missing no line asks for"
  end

  test "words a particular by what it means in an action only where that action asks for it" do
    missing_in = I18n.t("activities.missing_in", locale: LOCALE)

    assert_not_empty missing_in
    missing_in.each do |action, words|
      assert lines.key?(action), "activities.missing_in.#{action} is for no action with a line"
      assert_empty words.keys.map(&:to_s) - asked_by.fetch(action.to_s), "activities.missing_in.#{action} words a particular its line never asks for"
    end
  end

  test "keeps each variant of a line for an action Brain records, by a particular it can carry" do
    variants = I18n.t("activities.variants", locale: LOCALE)

    assert_not_empty variants
    variants.each do |action, by|
      assert lines.key?(action), "activities.variants.#{action} is for no action with a line"
      by.each do |particular, values|
        assert_kind_of Hash, values, "activities.variants.#{action}.#{particular} words each value of the particular"
        values.each_value { assert_kind_of String, it }
      end
    end
  end

  test "words a failed update by how far it got back, and claims nothing without it" do
    helper = Object.new.extend(ActivitiesHelper)
    def helper.t(...) = I18n.t(...)
    line = ->(particulars) { helper.activity_what(Event.new(action: "update_failed", eventable_type: "Update::Apply", particulars: { to: "3.0.4", **particulars })) }

    assert_equal "não conseguiu atualizar o Brain para a 3.0.4; nada mudou", line.(rollback: "none")
    assert_match "nem voltar sozinho", line.(rollback: "incomplete")
    assert_equal "não conseguiu atualizar o Brain para a 3.0.4", line.({})
    assert_equal "não conseguiu atualizar o Brain para a 3.0.4", line.(rollback: { "nested" => "x" })
  end

  test "falls back by the last word only for an action nobody declared" do
    helper = Object.new.extend(ActivitiesHelper)
    def helper.t(...) = I18n.t(...)
    line = ->(action) { helper.activity_what(Event.new(action:, eventable_type: "Task", code: "TASK-0901", particulars: {})) }

    assert_equal "começou a atualizar o Brain para a versão nova", line.("update_started")
    assert_equal "fechou TASK-0901", line.("v2_action_closed")
    assert_equal "mudou TASK-0901", line.("v2_action_started")
    assert_equal "mudou TASK-0901", line.("something_unheard_of")
  end

  private
    def lines
      I18n.t("activities.actions", locale: LOCALE)
    end

    # The values each action's lines ask for, its variants' included.
    def asked_by
      variants = I18n.t("activities.variants", locale: LOCALE)

      lines.to_h do |action, line|
        templates = [ line, *variants.fetch(action, {}).values.flat_map(&:values) ]
        [ action.to_s, templates.flat_map { it.scan(/%\{(\w+)\}/).flatten }.uniq ]
      end
    end
end
