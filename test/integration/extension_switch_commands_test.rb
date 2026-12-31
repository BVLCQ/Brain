require "test_helper"
require "support/calls_as_agent"
require "support/package_fixtures"

# The switches of the extensions as commands (P3-16b), by the voices an agent may call with. An agent gets what the owner's page
# does, and never what its dialog is there to show him; a native's code runs by his own press alone.
class ExtensionSwitchCommandsTest < ActionDispatch::IntegrationTest
  include PackageFixtures, NativeFixtures, TestExtension, CallsAsAgent, ActiveJob::TestHelper

  setup :let_agents_bring_all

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
      { "declarative" => {}, "reads" => [ "originals" ] } => [ nil, "a leitura de algo que ele escreveu" ],
      { "declarative" => {} } => [ nil, "um pacote fora do catálogo" ] }.each do |manifest, (skill, why)|
      write_package(manifest:, skill:)
      with_packages { %i[ agent relay ].each { refuses_unseen(it, "pedidos_demo", why) } }
      FileUtils.rm_rf(Brain::Extensions::Declarative.root.join("pedidos_demo"))
    end
  end

  test "leaves a chain of packages nobody checked to him, and turns on again the one he turned on" do
    write_package("massas_demo", skill: nil, manifest: { "declarative" => {} })
    write_package("pedidos_demo", skill: nil, manifest: { "declarative" => {}, "requires" => { "massas_demo" => ">=1.0" } })
    with_packages do
      %i[ agent relay ].each { refuses_unseen(it, "pedidos_demo", "um pacote fora do catálogo") }

      acting_as(:agent) { Extension.turn_on("pedidos_demo", **SOURCED) }
      acting_as(:unattended) { Extension.find_by!(name: "massas_demo").turn_off(**SOURCED) }
      refuses_unseen(:agent, "pedidos_demo", "um pacote fora do catálogo") # what an agent turned on before is no press of his

      turn_on_package
      acting_as(:unattended) { Extension.find_by!(name: "massas_demo").turn_off(**SOURCED) }
      call :agent, settings_extension_activation_path("pedidos_demo"), **SOURCED
      assert_equal %w[ massas_demo pedidos_demo ], response.parsed_body.dig("data", "turned_on"), response.body
    end
  end

  test "turns on for an agent a package of the catalog, which vouches for it" do
    write_package(skill: nil, manifest: { "declarative" => {} })
    with_packages do
      Extension.create!(name: "pedidos_demo", kind: "declarative", version: "1.0.0", source: Extension::Installable::CATALOG["from"])
      call :agent, settings_extension_activation_path("pedidos_demo"), **SOURCED
      assert_response :success, response.body
    end
  end

  test "leaves to him a package that runs by itself in Auto-sync, one of the catalog and one he turned on before included" do
    write_records(routines: { "conferir" => "list" })
    with_packages do
      turn_on_package
      Extension.find_by!(name: "pedidos_demo").tap { it.update_columns(enabled: false, source: Extension::Installable::CATALOG["from"]) }
      %i[ agent relay ].each { refuses_unseen(it, "pedidos_demo", "uma rotina") }
    end
  end

  test "brings back by an undo nothing the switch refuses, whoever turned it off, and his own undo does" do
    write_connected("pedidos_demo", reads: [ "originals" ])
    with_packages do
      acting_as(:owner) { Extension.turn_on("pedidos_demo", reads: Extension::Reads.tokens("pedidos_demo")) }
      row = Extension.find_by!(name: "pedidos_demo")

      %i[ agent relay unattended system ].each do |who|
        acting_as(who) { row.reload.turn_off(**(who == :system ? {} : SOURCED)) }
        off = Event.where(action: "extension_disabled").last
        VOICES.each { undoes_nothing(it, off) }

        acting_as(:owner) { off.undo }
        assert row.reload.enabled, "his undo of what #{who} turned off"
      end
    end
  end

  test "refuses the undo of an undo what the switch refuses" do
    write_connected
    with_packages do
      acting_as(:owner) { Extension.turn_on("pedidos_demo") }
      on = Event.where(action: "extension_enabled").last
      call :agent, event_undo_path(on), **SOURCED
      assert_response :success, response.body
      assert_not on?("pedidos_demo")

      undone = Event.where(undoes_event: on).last
      VOICES.each { undoes_nothing(it, undone) }
      acting_as(:owner) { undone.undo }
      assert on?("pedidos_demo")
    end
  end

  test "judges by the undo the package as it is now, changed while it was off" do
    write_package(skill: nil, manifest: { "declarative" => {} })
    with_packages do
      turn_on_package
      acting_as(:agent) { Extension.find_by!(name: "pedidos_demo").turn_off(**SOURCED) }
    end
    write_connected
    with_packages { %i[ agent relay ].each { undoes_nothing(it, Event.where(action: "extension_disabled").last, why: "uma conexão") } }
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
      assert_enqueued_with job: Extension::NativeUnloadJob

      assert_enqueued_with(job: Extension::NativeUnloadJob) { Extension::NativeUnloadJob.perform_now }
      assert_equal 0, @restarts
    end

    Extension::NativeUnloadJob.perform_now
    assert_equal 1, @restarts

    Run::Lock.hold(run) do
      runs_in_memory("forno_painel")
      acting_as(:owner) { Extension::Natives.turn_off("forno_painel") }
      assert_equal 2, @restarts
    end
  end

  test "waits for an update and for a restore under way, and for the runs of a copy and of an import" do
    place_native("forno_painel")
    developer_mode_on
    copy, import = [ Backup::KIND, Brain2::Import::KIND ].map { |kind| Run.create!(kind:, status: Run::STATUSES[:running], arguments: {}, presence: "owner", actor_kind: "owner") }

    { update: -> { Update.job.start({ "version" => "3.9.1" }) }, restore: -> { Backup::Restore.job.start({ "at" => "hoje" }) } }.each do |what, start|
      start.call
      waits_for(what)
      { update: Update.job, restore: Backup::Restore.job }.fetch(what).finish(:failed, reason: :disk)
    end
    { copy:, import: }.each { |what, run| Run::Lock.hold(run) { waits_for(what) } }

    Extension::NativeUnloadJob.perform_now
    assert_equal 1, @restarts
  end

  test "waits for a job of his in an unattended run and in a relay too" do
    place_native("forno_painel")
    developer_mode_on
    Run::Lock.hold(acting_as(:owner) { AutoSync.start_now }) { %i[ relay unattended ].each { waits_for("a round", voice: it) } }
  end

  test "waits once for two natives that went off, and starts again once" do
    place_native("forno_painel")
    place_native("forno_migra")
    developer_mode_on
    run = acting_as(:owner) { AutoSync.start_now }

    Run::Lock.hold(run) do
      runs_in_memory("forno_painel", "forno_migra")
      assert_enqueued_jobs(1, only: Extension::NativeUnloadJob) do
        %w[ forno_painel forno_migra ].each { |name| call :agent, settings_native_extension_path(name), method: :delete, **SOURCED }
        call :agent, settings_developer_mode_path, method: :delete, **SOURCED
      end
    end
    perform_enqueued_jobs(only: Extension::NativeUnloadJob)
    assert_equal 1, @restarts
  end

  test "says the guarantees are back only when no native's code is left in memory" do
    place_native("forno_painel")
    developer_mode_on
    run = acting_as(:owner) { AutoSync.start_now }

    Run::Lock.hold(run) do
      runs_in_memory("forno_painel")
      call :agent, settings_developer_mode_path, method: :delete, **SOURCED
      assert_match "as garantias só voltam quando terminar o que está rodando agora", response.parsed_body["summary"]

      Brain::NativeExtensions.instance_variable_set(:@required, [])
      developer_mode_on
      call :agent, settings_developer_mode_path, method: :delete, **SOURCED
      assert_match "As garantias voltaram", response.parsed_body["summary"], "none was running"
    end
  end

  test "says a native's code waits only when it is in memory, and that one it does not have was not turned off" do
    Extension.create!(name: "forno_painel", kind: Extension::Native::KIND, version: "1.0.0", enabled: true)
    Run::Lock.hold(acting_as(:owner) { AutoSync.start_now }) do
      call :agent, settings_native_extension_path("forno_painel"), method: :delete, **SOURCED
      assert_no_match "O código sai da memória", response.parsed_body["summary"]
    end

    call :agent, settings_native_extension_path("nao_existe"), method: :delete, **SOURCED
    assert_match "Nada foi desligado", response.parsed_body.dig("error", "message")
  end

  test "says which package reads nothing until he accepts, when an agent turned it on" do
    write_package(skill: nil, manifest: { "declarative" => {}, "reads" => [ "tasks" ] })
    with_packages do
      Extension.create!(name: "pedidos_demo", kind: "declarative", version: "1.0.0", source: Extension::Installable::CATALOG["from"])
      call :agent, settings_extension_activation_path("pedidos_demo"), **SOURCED
      assert_match "não lê nada do Brain até o dono ver o que ela pede", response.parsed_body["summary"]
    end
  end

  test "shows the dialog again, with why, for a page of before this version" do
    sign_in_as_owner
    [ [ settings_extension_activation_path("processes"), { reads: [ "" ], consent: [ "exports" ] } ],
      [ settings_extension_activation_path("processes", return_to: settings_path), {} ] ].each do |path, params|
      post path, params: params
      assert_redirected_to %r{#{Regexp.escape(new_settings_extension_activation_path("processes"))}}
      assert_match "Nada foi ligado", flash[:alert]
      assert_not on?("processes")
    end
  end

  test "restarts nothing for a native that he turned on again, or whose code already left" do
    runs_in_memory("forno_painel")
    native_state.update { it["on"] = [ "forno_painel" ] }
    Extension::NativeUnloadJob.perform_now
    native_state.update { it["on"] = [] }
    Brain::NativeExtensions.instance_variable_set(:@required, [])
    Extension::NativeUnloadJob.perform_now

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

    def undoes_nothing(voice, event, why: nil)
      call voice, event_undo_path(event), **SOURCED
      # What he turned off, or a relay for him, an agent alone is refused before that, for being his (D-11).
      code = event.by_owner? && voice == :agent ? "gate_required" : "forbidden_presence"
      assert_equal code, response.parsed_body.dig("error", "code"), "#{voice}: #{response.body}"
      assert_match why, response.parsed_body.dig("error", "message") if why
      assert_not event.eventable.reload.enabled, voice
    end

    # As after a start that loaded their code.
    def runs_in_memory(*names)
      names.each { |name| Extension.find_or_create_by!(name:) { it.kind, it.version = Extension::Native::KIND, "1.0.0" }.update_columns(enabled: true) }
      native_state.update { it["on"] = names }
      Brain::NativeExtensions.instance_variable_set(:@required, names)
    end

    # Its restart, and the look that comes for it later, while `what` is at work.
    def waits_for(what, voice: :agent)
      runs_in_memory("forno_painel")
      call voice, settings_native_extension_path("forno_painel"), method: :delete, **SOURCED
      assert_response :success, response.body
      assert_enqueued_with(job: Extension::NativeUnloadJob) { Extension::NativeUnloadJob.perform_now }
      assert_equal 0, @restarts, "#{voice}: #{what}"
    end
end
