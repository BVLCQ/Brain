require "test_helper"

# The Core's `exports`, which gated nothing and is a door no more (P6-08c, spec/06 §4): what was saved of it opens nothing, is offered nowhere and
# is still read in words, and the exports themselves go on as they did. What a restore does of it is ClosingTest's and RestorePagesTest's.
class RetiredDoorTest < ActionDispatch::IntegrationTest
  include McpCalls, DiskFixtures, ExportFixtures

  SWITCH = "/configuracoes/portas/exports/chave.json"
  SOURCED = { prov: "observado", source: "SRC-0901" }.freeze

  setup do
    get dev_session_path
    @row = DoorSetting.new(door: "exports", enabled: true).tap { it.save!(validate: false) }
  end

  test "opens nothing with the row that was on, and no screen counts or offers it" do
    assert_not @row.open?
    assert_not_includes DoorSetting.listed.map(&:door), "exports"
    assert_equal [ 0, 1 ], Setup::Summary.new(Setup.new).doors
    assert_equal "0 de 1 ligadas · cada envio passa por você", Configurations::Overview.new.lines.find { it.setting.key == "doors" }.summary

    get settings_doors_path(porta: "exports")
    assert_select "li[data-door=exports], [data-door-detail=exports], [data-command=door-on], [data-command=door-off]", count: 0
    assert_select "[data-exports-detail] h2", text: "Exportações"
    get settings_doors_path
    assert_equal %w[ backup ], css_select("li[data-door]").map { it["data-door"] }
    get settings_privacy_path
    assert_no_match "Exportações para o Drive", response.body
  end

  test "refuses to turn it on or off to everyone, in the same plain words, and leaves the row as it was" do
    words = DoorSetting.retired_words
    assert_no_difference -> { Event.where(eventable_type: "DoorSetting").count } do
      %i[ post delete ].each do |verb|
        public_send(verb, SWITCH, params: {}.to_json, headers: { "Content-Type" => "application/json" })
        assert_equal [ 404, words ], [ response.status, response.parsed_body.dig("error", "message") ], verb.to_s
      end
      { write: SOURCED, relay: { quote: "ok" }, unattended: SOURCED }.each do |kind, extra|
        %w[ door_on door_off ].each do |action|
          next if kind == :unattended && action == "door_on" # Nobody present turns none on, whatever its name.

          body, failed = mcp_call("brain_settings", { action:, params: { door: "exports", **extra } }, token: mcp_token(kind))
          assert failed, "#{kind} #{action}"
          assert_includes body.to_json, words, "#{kind} #{action}"
        end
      end
    end
    assert @row.reload.enabled
    assert_raises(Brain::Error::NotFound) { acting_as(:owner) { @row.turn_on } }
  end

  test "keeps its history in words, and offers no way back to a turning on or off, which is refused" do
    # Each the last thing that happened to the row, so nothing newer stands in the way of its undo.
    { "enabled" => true, "disabled" => false }.each do |what, enabled|
      @row.update_columns(enabled:)
      event = @row.events.create!(action: "door_setting_#{what}", presence: "owner", actor_kind: "owner", occurred_on: Current.today, prov: "declarado", particulars: { door: "exports" })
      get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
      assert_select "tr##{ActionView::RecordIdentifier.dom_id(event)} [data-activity-what]", text: /igou/
      assert_select "form[action='#{event_undo_path(event)}']", { count: 0 }, what

      post event_undo_path(event, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }
      assert_includes response.parsed_body.dig("error", "message"), DoorSetting.retired_words, what
      assert_equal enabled, @row.reload.enabled, what
    end
    assert_equal "Exportações para o Drive", @row.title
  end

  test "exports as before, with no approval, whatever the row says" do
    [ true, false ].each do |enabled|
      @row.update_columns(enabled:)
      assert_no_difference -> { Approval.count } do
        post exports_path, params: { export: { kind: "goal", subject: GOAL } }
        assert_response :redirect
      end
    end
    assert_equal 2, Export.count
    @row.destroy
    assert_difference(-> { Export.count }) { export }
  end
end
