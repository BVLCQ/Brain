require "test_helper"

# The doors that are no more (DoorSetting::RETIRED): the Core's `exports`, which gated nothing (P6-08c, spec/06 §4), and `calendar` and `drive`, of
# the google extension, which no send went by (P6-10, spec/06 §2). What was saved of one opens nothing, is offered nowhere and is still read in
# words. What a restore does of it is ClosingTest's and RestorePagesTest's.
class RetiredDoorTest < ActionDispatch::IntegrationTest
  include McpCalls, DiskFixtures, ExportFixtures

  setup :let_agents_bring_all

  SOURCED = { prov: "observado", source: "SRC-0901" }.freeze
  # Each with its name, what is said of it, and the consent an installed Brain has of it: the digest of the declaration it was given to.
  GONE = {
    "exports" => [ "Exportações para o Drive", /não precisa de chave nem de aprovação/, nil ],
    "calendar" => [ "Agenda", /nada saía por ela\. .*extensão Foco/, "11aafa49beea64c91a6bba28f2cb3ffa4df373e6bad155abf7b6cbb246748dd7" ], # secret-scan: allow
    "drive" => [ "Drive", /nada saía por ela\. .*porta Docs/, "395dbc024fca398bf97c420078ec10acca8e25c1df20ef337b9a2b6331c21c85" ] # secret-scan: allow
  }.freeze
  # The consents given before P6-10, which still hold: the words of a door are no part of what he said yes to.
  KEPT = { "docs" => "2811dd3dff3d0c1549683275e281af661c29a6f683afc54a9a8d75dcac2d288e", # secret-scan: allow
    "focus" => "04078732e97572b5f5e8794ca256ebc69c6d726f974f58361ae4886ee9680edb" }.freeze # secret-scan: allow

  setup do
    get dev_session_path
    @rows = GONE.to_h { |door, (_, _, consent)| [ door, DoorSetting.new(door:, enabled: true, declaration_fingerprint: consent).tap { it.save!(validate: false) } ] }
  end

  test "names each door that is no more, and none that is declared" do
    assert_equal DoorSetting::RETIRED.sort, GONE.keys.sort
    assert_empty DoorSetting.doors & DoorSetting::RETIRED
    assert_equal %w[ docs ], Brain::Extensions.registry.manifest("google").doors.keys
  end

  test "opens nothing with the rows that were on, and no screen counts, lists or offers them, google on or off" do
    acting_as(:owner) { Extension.turn_on("google") }
    [ true, false ].each do |on|
      acting_as(:owner) { Extension.find_by!(name: "google").turn_off } unless on
      doors = [ "backup", *("docs" if on) ]

      assert_empty @rows.values.select(&:open?)
      assert_equal doors, DoorSetting.listed.map(&:door)
      assert_equal [ 0, doors.size ], Setup::Summary.new(Setup.new).doors
      assert_equal "0 de #{doors.size} ligadas · cada envio passa por você", Configurations::Overview.new.lines.find { it.setting.key == "doors" }.summary

      get settings_doors_path
      assert_equal doors, css_select("li[data-door]").map { it["data-door"] }
      assert_select "[data-doors-past]", 0
      GONE.each_key do |door|
        get settings_doors_path(porta: door)
        assert_select "li[data-door=#{door}], [data-door-detail=#{door}]", count: 0
      end
      assert_select "[data-exports-detail]", 0
      get settings_privacy_path
      assert_select "[data-consent], [data-place^='door.']", { count: 0 }, "neither a way out nor a consent of his, kept or not"
      get settings_extensions_path
      assert_equal %w[ docs ], css_select("article[data-extension=google] [data-extension-door]").map { it["data-extension-door"] }
      get settings_connections_path
      assert_equal doors - %w[ backup ], css_select("[data-connection-doors] li").map { it["data-door"] }
      get "/configuracoes/saude"
      assert_response :success
      assert_no_match(/translation.missing/i, response.body)
    end

    get settings_doors_path(porta: "exports")
    assert_select "[data-exports-detail] h2", text: "Exportações"
    get new_settings_extension_activation_path("google")
    assert_equal %w[ docs ], css_select("input[name*=consent][value]").map { it["value"] }.uniq - [ "" ]
  end

  test "refuses to turn one on or off to everyone, in the same plain words, and leaves the row as it was" do
    GONE.each do |door, (_, words)|
      assert_match words, DoorSetting.retired_words(door)
      assert_no_difference -> { Event.where(eventable_type: "DoorSetting").count } do
        %i[ post delete ].each do |verb|
          public_send(verb, "/configuracoes/portas/#{door}/chave.json", params: {}.to_json, headers: { "Content-Type" => "application/json" })
          assert_equal [ 404, DoorSetting.retired_words(door) ], [ response.status, response.parsed_body.dig("error", "message") ], "#{door} #{verb}"
        end
        { write: SOURCED, relay: { quote: "ok" }, unattended: SOURCED }.each do |kind, extra|
          %w[ door_on door_off ].each do |action|
            next if kind == :unattended && action == "door_on" # Nobody present turns none on, whatever its name.

            body, failed = mcp_call("brain_settings", { action:, params: { door:, **extra } }, token: mcp_token(kind))
            assert failed, "#{door} #{kind} #{action}"
            assert_includes body.to_json, DoorSetting.retired_words(door), "#{door} #{kind} #{action}"
          end
        end
      end
      assert @rows[door].reload.enabled
      assert_raises(Brain::Error::NotFound) { acting_as(:owner) { @rows[door].turn_on } }
    end
  end

  # What a form open since before the update sends.
  test "takes no consent to one with the extension, and turns nothing on" do
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Extension.turn_on("google", consent: %w[ calendar docs ]) } }
    assert_not Brain::Extensions.on?("google")
  end

  test "keeps its history in words, and offers no way back to a turning on or off, which is refused" do
    GONE.each do |door, (name, _)|
      row = @rows[door]
      # Each the last thing that happened to the row, so nothing newer stands in the way of its undo.
      { "enabled" => true, "disabled" => false }.each do |what, enabled|
        row.update_columns(enabled:)
        event = row.events.create!(action: "door_setting_#{what}", presence: "owner", actor_kind: "owner", occurred_on: Current.today, prov: "declarado", particulars: { door: })
        get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
        assert_select "tr##{ActionView::RecordIdentifier.dom_id(event)} [data-activity-what]", text: /igou uma porta/
        assert_select "form[action='#{event_undo_path(event)}']", { count: 0 }, "#{door} #{what}"

        post event_undo_path(event, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }
        assert_includes response.parsed_body.dig("error", "message"), DoorSetting.retired_words(door), what
        assert_equal enabled, row.reload.enabled, what
      end
      assert_equal name, row.title
    end
  end

  # No send went by one, but a register may hold anything: what it holds is read, and not said to be of an extension that is gone.
  test "still reads what its register holds, by its own name" do
    EgressEntry.new(purpose: "door.drive", classification: "remote", allowed: true, bytes_out: 64, payload_class: "owner_text", door: "drive", kind: "drive_file",
      payload_digest: "a" * 64, presence: "owner", harness: harnesses(:claude_code), tools: []).save!(validate: false)
    get settings_doors_path(porta: "drive")
    assert_select "[data-doors-past] a", text: "Drive"
    assert_select "[data-door-detail=drive] [data-door-past]", text: DoorSetting.retired_words("drive")
    assert_select "[data-door-detail=drive] [data-door-run]", text: /Algo que este Brain não conhece mais/
    assert_select "[data-command=door-on]", 0
    get settings_privacy_path
    assert_select "tr[data-egress-door=drive]", text: /porta do Google Drive/
  end

  # The name is free, and the yes given to the old one is of another declaration.
  test "gives its name to an extension that declares it, with no consent carried over" do
    registry = Brain::Extensions.registry
    tools, approval = %w[ mcp__claude_ai_Google_Drive__create_file ].freeze, { "write" => "per_item_exact_payload" }.freeze
    registry.add(Brain::Extensions::Manifest.parse({ "name" => "caderno", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "title" => "Caderno do forno",
      "doors" => { "drive" => { "via" => "agent", "tools" => tools, "approval" => approval } } }))
    registry.register(:door, extension: "caderno", key: "drive", via: "agent", tools:, approval:)
    Extension.create!(name: "caderno", version: "1.0.0", kind: "native_local", enabled: true)

    assert_not DoorSetting.retired?("drive")
    assert_predicate @rows["drive"], :consent_changed?
    assert_not @rows["drive"].open?
    acting_as(:owner) { @rows["drive"].turn_on }
    assert_predicate @rows["drive"], :open?
    assert_equal "caderno", DoorSetting.declared["drive"]
  ensure
    registry.forget("caderno")
  end

  test "asks for no consent again: those to Docs and Foco are to the same declarations as before, whatever their words" do
    assert_equal KEPT, KEPT.keys.to_h { [ it, DoorSetting.new(door: it).fingerprint ] }
    assert_no_match(/lixeira do Drive/, DoorSetting.new(door: "docs").purpose)
    assert_match(/Não apaga documento nenhum/, DoorSetting.new(door: "docs").purpose)
  end

  test "exports as before, with no approval, whatever the row says" do
    [ true, false ].each do |enabled|
      @rows["exports"].update_columns(enabled:)
      assert_no_difference -> { Approval.count } do
        post exports_path, params: { export: { kind: "goal", subject: GOAL } }
        assert_response :redirect
      end
    end
    assert_equal 2, Export.count
    @rows["exports"].destroy
    assert_difference(-> { Export.count }) { export }
  end
end
