require "test_helper"
require "support/calls_as_agent"
require "support/package_fixtures"

# The switches of the extensions as commands (P3-16b), by the voices an agent may call with. An agent gets what the owner's page
# does, and never what its dialog is there to show him; a native's code runs by his own press alone.
class ExtensionSwitchCommandsTest < ActionDispatch::IntegrationTest
  include PackageFixtures, NativeFixtures, TestExtension, CallsAsAgent, ActiveJob::TestHelper

  setup do
    Extension.find_or_create_by!(name: "processes") { it.version = "1.0.0" }.update_columns(enabled: false)
  end

  teardown { %i[ @required @loaded @stray ].each { Brain::NativeExtensions.instance_variable_set(it, []) } }

  test "turns an extension on for any present voice, as the page does, and off for every voice" do
    { agent: 200, relay: 200, unattended: 403 }.each do |voice, status|
      call voice, settings_extension_activation_path("processes"), **SOURCED
      assert_equal status, response.status, "#{voice}: #{response.body}"
      assert_equal status == 200, on?("processes"), voice

      Extension.find_by!(name: "processes").update_columns(enabled: true)
      call voice, settings_extension_deactivation_path("processes"), **SOURCED
      assert_response :success, voice
      assert_equal [ [ "processes" ], false ], [ response.parsed_body.dig("data", "turned_off"), on?("processes") ]
    end

    assert_equal %w[ extension_disabled extension_enabled ], Event.where(eventable_type: "Extension").distinct.pluck(:action).sort
  end

  test "asks an agent where its switch comes from, and takes no answer of the dialog's from it" do
    call :agent, settings_extension_activation_path("processes")
    assert_response :unprocessable_entity

    call :relay, settings_extension_activation_path("processes"), consent: [ "exports" ], **SOURCED
    assert_equal [ "usage", "consent" ], response.parsed_body["error"].values_at("code", "field")
    assert_not on?("processes")
  end

  test "leaves a door never consented to closed, whatever the relay sends under gate, and says which" do
    turn_off_test_extension
    call :relay, settings_extension_activation_path("batches"), gate: { consent: [ "batch_board" ] }, **SOURCED

    assert_response :success
    assert on?("batches")
    assert_not DoorSetting.of([ "batch_board" ]).sole.open?
    assert_match "Quadro de fornadas fica fechada até o dono consentir", response.parsed_body["summary"]
  end

  test "keeps an agent alone from bringing back a door he consented to, which his words do" do
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }
    acting_as(:unattended) { Extension.find_by!(name: "batches").turn_off(**SOURCED) }

    call :agent, settings_extension_activation_path("batches"), **SOURCED
    assert_equal "gate_required", response.parsed_body.dig("error", "code")
    assert_match "Quadro de fornadas", response.parsed_body.dig("error", "message")
    call :agent, event_undo_path(Event.where(action: "extension_disabled").last), **SOURCED
    assert_equal "gate_required", response.parsed_body.dig("error", "code"), "nor by the undo of who turned it off"
    assert_not on?("batches")

    call :relay, settings_extension_activation_path("batches"), **SOURCED
    assert_response :success
    assert DoorSetting.of([ "batch_board" ]).sole.open?
  end

  test "leaves to his eyes a skill, a host and a reading of what he wrote, his words or not" do
    { { "declarative" => { "skills" => [ "pedidosdemo" ] } } => [ "pedidosdemo", "uma skill que não é do Brain" ],
      { "declarative" => {}, "egress" => [ "pedidos.example" ] } => [ nil, "uma conexão com endereços de fora" ],
      { "declarative" => {}, "reads" => [ "originals" ] } => [ nil, "a leitura de algo que ele escreveu" ] }.each do |manifest, (skill, why)|
      write_package(manifest:, skill:)
      with_packages { %i[ agent relay ].each { refuses_unseen(it, "pedidos_demo", why) } }
      FileUtils.rm_rf(Brain::Extensions::Declarative.root.join("pedidos_demo"))
    end
  end

  test "turns a native off for every voice, and on for nobody but him on his screen" do
    place_native("forno_painel")
    developer_mode_on

    VOICES.each do |voice|
      row = acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
      call voice, settings_extension_deactivation_path("forno_painel"), **SOURCED
      assert_response :unprocessable_entity
      assert row.reload.enabled, "the common switch would leave its code in the boot file"

      call voice, settings_native_extension_path("forno_painel"), method: :delete, **SOURCED
      assert_equal [ "forno_painel", false, [] ], [ response.parsed_body.dig("data", "turned_off"), row.reload.enabled, native_state.read["on"] ], voice

      [ [ settings_native_extensions_path, { name: "forno_painel" } ], [ settings_extension_activation_path("forno_painel"), SOURCED ] ].each do |path, params|
        call voice, path, **params
        assert_includes [ 403, 422 ], response.status, "#{voice} #{path}"
      end
      assert_not row.reload.enabled
    end
  end

  test "cuts no job of his to take a native's code out of memory: an agent's restart waits, and his own press does not" do
    place_native("forno_painel")
    developer_mode_on
    run = acting_as(:owner) { AutoSync.start_now }

    Run::Lock.hold(run) do
      runs_in_memory("forno_painel")
      call :agent, settings_native_extension_path("forno_painel"), method: :delete, **SOURCED
      assert_match "quando terminar o que está rodando agora", response.parsed_body["summary"]
      assert_equal 0, @restarts
      assert_enqueued_with job: Extension::NativeUnloadJob, args: [ [ "forno_painel" ] ]

      assert_enqueued_with(job: Extension::NativeUnloadJob) { Extension::NativeUnloadJob.perform_now([ "forno_painel" ]) }
      assert_equal 0, @restarts
    end

    Extension::NativeUnloadJob.perform_now([ "forno_painel" ])
    assert_equal 1, @restarts

    Run::Lock.hold(run) do
      runs_in_memory("forno_painel")
      acting_as(:owner) { Extension::Natives.turn_off("forno_painel") }
      assert_equal 2, @restarts
    end
  end

  test "restarts nothing for a native that he turned on again, or whose code already left" do
    runs_in_memory("forno_painel")
    native_state.update { it["on"] = [ "forno_painel" ] }
    Extension::NativeUnloadJob.perform_now([ "forno_painel" ])
    native_state.update { it["on"] = [] }
    Brain::NativeExtensions.instance_variable_set(:@required, [])
    Extension::NativeUnloadJob.perform_now([ "forno_painel" ])

    assert_equal 0, @restarts
  end

  test "offers no Desfazer on a native that went off, which comes back by its own switch" do
    place_native("forno_painel")
    developer_mode_on
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    sign_in_as_owner

    delete settings_native_extension_path("forno_painel")
    assert_nil flash[:undo]
    error = assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Event.where(action: "extension_disabled").last.undo } }
    assert_match "liga só pela tela Modo desenvolvedor", error.message
  end

  private
    def on?(name) = Extension.find_by(name:)&.enabled? || false

    def refuses_unseen(voice, name, why)
      call voice, settings_extension_activation_path(name), **SOURCED
      assert_equal "forbidden_presence", response.parsed_body.dig("error", "code"), "#{voice} #{why}: #{response.body}"
      assert_match why, response.parsed_body.dig("error", "message")
      assert_not on?(name)
    end

    # As after a start that loaded its code.
    def runs_in_memory(name)
      Extension.find_or_create_by!(name:) { it.kind, it.version = Extension::Native::KIND, "1.0.0" }.update_columns(enabled: true)
      native_state.update { it["on"] = [ name ] }
      Brain::NativeExtensions.instance_variable_set(:@required, [ name ])
    end
end
