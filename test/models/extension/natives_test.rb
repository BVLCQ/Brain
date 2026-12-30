require "test_helper"
require "support/package_fixtures"

# Native local extensions as the owner and the updater move them (N-06, spec/11 §8): turned on only after a check, by
# the owner in person or the system, the row first and the boot file after, then Brain starts again to load
# it; off for anyone present, the boot file first and the row after; all off with developer mode; after a start the rows follow what loaded; across an update,
# saved, pre-checked, left out of the Core's start, and turned back on one by one. The checker stands in for the
# throwaway process (test/lib/brain/native_extensions/check_test.rb runs the real one on the same fixtures).
class Extension::NativesTest < ActiveSupport::TestCase
  include NativeFixtures, PackageFixtures

  setup do
    %w[ forno_painel forno_quebrado forno_migra ].each { place_native(it) }
    developer_mode_on
  end

  teardown { %i[ @required @loaded @stray ].each { Brain::NativeExtensions.instance_variable_set(it, []) } }

  test "turns one on after its check: its row and event, then the boot file, then a restart to load it" do
    row = acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }

    assert_equal [ "native_local", true, nil ], [ row.kind, row.enabled, row.last_error ]
    assert_equal ">=3.0 <4", row.saved_state["api"]
    assert_equal [ [ "enable", "forno_painel", Rails.root.to_s ] ], @checks
    assert_equal({ "extension" => "forno_painel" }, Event.where(action: "extension_enabled").last.particulars)
    assert_equal [ "forno_painel" ], native_state.read["on"]
    assert_equal 1, @restarts
  end

  test "lists as off one whose name a package took, and still turns it off with developer mode and after a start" do
    write_package
    row = Extension.create!(name: "pedidos_demo", kind: "native_local", version: "1.0.0", enabled: true)

    with_packages do
      assert_equal false, Extension::Natives.list.find { it.name == "pedidos_demo" }.on
      Extension::Natives.sync_now
      assert_equal [ false, I18n.t("native_extensions.reasons.not_loaded") ], [ row.reload.enabled, row.last_error ]

      row.update_columns(enabled: true)
      acting_as(:owner) { Extension::Natives.turn_off_all }
      assert_not row.reload.enabled
    end
  end

  test "keeps one that fails its check off, says why, and asks for no restart" do
    fail_check("forno_migra", "migration_failed", "RuntimeError: a estufa esquentou demais")

    error = assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Extension::Natives.turn_on("forno_migra") } }

    assert_match "Uma migração dela falhou e foi desfeita. Erro: RuntimeError: a estufa esquentou demais", error.message
    row = Extension.find_by!(name: "forno_migra")
    assert_not row.enabled
    assert_match "a estufa esquentou demais", row.last_error
    assert_empty native_state.read["on"]
    assert_equal 0, @restarts
  end

  test "is the owner's to turn on, in person, never an agent's, with his words or without, or an unattended run's" do
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Extension::Natives.turn_on("forno_painel") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Extension::Natives.turn_on("forno_painel") } }
    assert_match "nem repetindo as palavras dele", assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:relay) { Extension::Natives.turn_on("forno_painel") } }.message
    assert_empty @checks
    assert acting_as(:system) { Extension::Natives.turn_on("forno_painel") }.enabled, "after an update"
  end

  test "refuses without developer mode, a refused folder before any check, a name an official holds, and the generic switch" do
    acting_as(:owner) { Preference.current.turn_off_developer_mode }
    assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Extension::Natives.turn_on("forno_painel") } }

    developer_mode_on
    native_root.join("forno_painel/lib/forno_painel/extra.rb").write("require 'bundler/inline'")
    error = assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Extension::Natives.turn_on("forno_painel") } }
    assert_match "gems novas", error.message
    assert_empty @checks

    native_root.join("processes/lib/processes").mkpath
    native_root.join("processes/extension.yml").write({ "name" => "processes", "version" => "9.0.0", "requires_brain" => ">=3.0 <4" }.to_yaml)
    native_root.join("processes/lib/processes/engine.rb").write("")
    assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Extension::Natives.turn_on("processes") } }
    assert_equal "official", Extension.find_by!(name: "processes").kind

    row = Extension.create!(name: "forno_quebrado", kind: "native_local", version: "1.0.0")
    error = assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { row.turn_on } }
    assert_equal :native_unchecked, error.reason
  end

  test "turns one off for anyone present, the boot file first and the row after; a restart only when its code ran" do
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    restarts = @restarts

    row = acting_as(:unattended) { Extension::Natives.turn_off("forno_painel", prov: "observado", source: "SRC-0001") }

    assert_not row.enabled
    assert_empty native_state.read["on"]
    assert_equal restarts, @restarts, "its code never ran in this process"

    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    Brain::NativeExtensions.required << "forno_painel"
    acting_as(:owner) { Extension::Natives.turn_off("forno_painel") }
    assert_equal restarts + 2, @restarts
  end

  test "undoing the event that turned one on does all that its switch does, once the undo is committed" do
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    Brain::NativeExtensions.required << "forno_painel"
    restarts, asked_inside = @restarts, nil
    event = Extension.find_by!(name: "forno_painel").events.where(action: "extension_enabled").sole

    Event.transaction do
      acting_as(:owner) { event.undo }
      asked_inside = @restarts
    end

    assert_not Extension.find_by!(name: "forno_painel").enabled
    assert_empty native_state.read["on"]
    assert_equal [ restarts, restarts + 1 ], [ asked_inside, @restarts ]
  end

  test "turning developer mode off turns every native extension off, drops a pending restore, and loads nothing next" do
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    native_state.update { it["restore"] = { "id" => "abc", "names" => [ "forno_painel" ] } }

    acting_as(:agent) { Preference.current.turn_off_developer_mode(prov: "observado", source: "SRC-0001") }

    assert_not Extension.find_by!(name: "forno_painel").enabled
    state = native_state.read
    assert_equal [ false, [], nil ], state.values_at("developer_mode", "on", "restore")
  end

  # Kill-point rows: the row and the boot file are written one after the other.
  test "a crash between the row and the boot file leaves a row on whose code never loaded, which the next start turns off" do
    killed = Class.new(Exception) # rubocop:disable Lint/InheritException
    original = Brain::NativeExtensions.method(:state)
    dying = original.call.tap { |state| state.define_singleton_method(:update) { |&| raise killed } }
    Brain::NativeExtensions.define_singleton_method(:state) { dying }

    assert_raises(killed) { acting_as(:owner) { Extension::Natives.turn_on("forno_painel") } }
    assert Extension.find_by!(name: "forno_painel").enabled
    Brain::NativeExtensions.define_singleton_method(:state, original)

    Extension::Natives.sync_now

    row = Extension.find_by!(name: "forno_painel")
    assert_not row.enabled, "never code loaded that the rows say is off, nor a row on whose code did not load"
    assert_match "não carregou", row.last_error
  ensure
    Brain::NativeExtensions.define_singleton_method(:state, original) if original
  end

  # Kill-point rows for the moves that take code out: the boot file first, then the row, so a crash between them leaves a
  # row on whose code will not load (the next start turns it off, saying why), never a file that loads code the rows
  # say is off.
  test "a crash as one is turned off never leaves the boot file loading code its row says is off" do
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }

    dying_at_the_file { assert_raises(Killed) { acting_as(:owner) { Extension::Natives.turn_off("forno_painel") } } }
    assert_loads_only_what_is_on

    dying_at_the_row { assert_raises(Killed) { acting_as(:owner) { Extension::Natives.turn_off("forno_painel") } } }
    assert_loads_only_what_is_on
    assert_empty native_state.read["on"]
    assert Extension.find_by!(name: "forno_painel").enabled, "the row was never reached"

    Extension::Natives.sync_now
    row = Extension.find_by!(name: "forno_painel")
    assert_not row.enabled
    assert_match "não carregou", row.last_error
  end

  test "a crash as developer mode goes off never leaves the boot file loading code the rows say is off" do
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }

    dying_at_the_file { assert_raises(Killed) { acting_as(:owner) { Preference.current.turn_off_developer_mode } } }
    assert_loads_only_what_is_on

    dying_at_the_row { assert_raises(Killed) { acting_as(:owner) { Preference.current.turn_off_developer_mode } } }
    assert_loads_only_what_is_on
    assert_equal [ false, [] ], native_state.read.values_at("developer_mode", "on")

    Extension::Natives.sync_now
    assert_not Extension.find_by!(name: "forno_painel").enabled
    assert_loads_only_what_is_on
  end

  test "after a start the boot file drops a name whose row is off or gone, and Brain starts again when its code ran" do
    acting_as(:owner) { %w[ forno_painel forno_migra ].each { Extension::Natives.turn_on(it) } }
    Extension.find_by!(name: "forno_migra").update_columns(enabled: false)
    native_state.update { it["on"] |= [ "forno_sumido" ] }
    Brain::NativeExtensions.loaded.push("forno_painel", "forno_migra")
    Brain::NativeExtensions.required.push("forno_painel", "forno_migra")
    restarts = @restarts

    Extension::Natives.sync_now

    assert_equal [ "forno_painel" ], native_state.read["on"]
    assert_equal restarts + 1, @restarts, "forno_migra's code ran, and the rows say it is off"
  end

  test "an update empties the boot file's list even when no row is on" do
    native_state.update { it.merge!("on" => [ "forno_painel" ]) }

    Extension::Natives.prepare_update(Update.job, Rails.root)

    assert_empty native_state.read["on"], "a Core-only start never loads a native"
    assert_empty @checks
  end

  test "refuses to turn one on while another move checks it, so its migrations never run twice at once" do
    Brain::NativeExtensions.exclusively("forno_painel") do
      error = assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Extension::Natives.turn_on("forno_painel") } }
      assert_equal :native_busy, error.reason
    end
    assert_empty @checks

    assert acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }.enabled
  end

  test "honours an update's pre-check only for that update, on the version it checked, and checks one per call" do
    acting_as(:owner) { %w[ forno_migra forno_painel ].each { Extension::Natives.turn_on(it) } }
    Update.job.start({ "version" => Update.installed_version, "name" => "x", "from" => "2.9.0" })
    Update.job.update { it["native"] = { "precheck" => { "forno_painel" => { "ok" => false, "reason" => "load_failed", "detail" => "NameError: x" } } } }
    Update.job.finish(:succeeded)
    native_state.update { it.merge!("on" => [], "restore" => { "id" => "outro", "names" => %w[ forno_migra forno_painel ] }) }
    @checks.clear

    assert_equal :more, Extension::Natives.restore_now
    assert_equal [ [ "enable", "forno_migra" ] ], @checks.map { it.first(2) }, "one check per call"
    assert_equal :done, Extension::Natives.restore_now
    assert_equal %w[ forno_migra forno_painel ], native_state.read["on"], "another update's pre-check judges nothing"

    native_state.update { it.merge!("on" => [], "restore" => { "id" => Update.job.read["id"], "names" => %w[ forno_painel ] }) }
    assert_equal :done, Extension::Natives.restore_now
    assert_empty native_state.read["on"]
    assert_match "NameError: x", Extension.find_by!(name: "forno_painel").last_error
  end

  test "after a start the rows follow what loaded, with the reason the start recorded" do
    acting_as(:owner) { %w[ forno_painel forno_quebrado ].each { Extension::Natives.turn_on(it) } }
    native_state.update { it.merge!("on" => [ "forno_painel" ], "failed" => { "forno_quebrado" => { "reason" => "load_failed", "detail" => "ArgumentError: o forno não acende" } }) }
    Brain::NativeExtensions.loaded << "forno_painel"

    Extension::Natives.sync_now

    assert Extension.find_by!(name: "forno_painel").enabled
    broken = Extension.find_by!(name: "forno_quebrado")
    assert_not broken.enabled
    assert_equal "Não carregou. Erro: ArgumentError: o forno não acende", broken.last_error
    assert_equal({ "extension" => "forno_quebrado", "failed" => true }, broken.events.where(action: "extension_disabled").last.particulars)
    assert_equal "system", broken.events.where(action: "extension_disabled").last.presence
    assert_empty native_state.read["failed"]
  ensure
    Brain::NativeExtensions.instance_variable_set(:@loaded, [])
  end

  # What a start of before #375 left, in the boot file and on a row: the text it never looked up, by its key.
  test "says in words what an earlier start wrote as a missing translation, from the boot file and from a row" do
    missing = ->(key) { "Brain::Extensions::Refused: Translation missing: en.#{key} (forno_painel/lib/forno_painel/engine.rb:6)" }
    untold = "Brain::Extensions::Refused: a mensagem não ficou guardada. Ligue a extensão de novo para ver o que houve. (forno_painel/lib/forno_painel/engine.rb:6)"
    broke = "Carregou, mas quebrou uma regra ao se registrar. Erro: "
    { "extensions.refusals.dependency_missing" => untold, "extensions.refusals.gone_since" => untold, "extensions.refusals" => untold,
      "brain.errors.not_found" => "Brain::Extensions::Refused: não consta (forno_painel/lib/forno_painel/engine.rb:6)" }.each do |key, said|
      Extension.native.delete_all
      native_state.update { it["failed"] = { "forno_painel" => { "reason" => "register_failed", "detail" => missing[key] } } }
      assert_equal broke + said, error_listed("forno_painel"), key

      row = Extension.create!(name: "forno_painel", kind: "native_local", version: "1.0.0", enabled: true)
      Extension::Natives.sync_now
      assert_equal [ false, broke + said ], [ row.reload.enabled, row.read_attribute(:last_error) ], key

      row.update_columns(last_error: broke + missing[key])
      assert_equal [ broke + said ] * 2, [ error_listed("forno_painel"), Extension::Natives.failures.sole.last_error ], key
    end
  end

  # A text the extension itself misses, or its own `en.` one in a check: turning it on again would say the same (#375).
  test "keeps an extension's own missing text as it is, from a check, a start and a row" do
    own = ->(locale) { "RuntimeError: Translation missing: #{locale}.forno_painel.sem_lenha" }

    [ [ "smoke_failed", "pt-BR" ], [ "load_failed", "pt-BR" ], [ "smoke_failed", "en" ], [ "load_failed", "en" ] ].each do |reason, locale|
      fail_check("forno_painel", reason, own[locale])
      error = assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Extension::Natives.turn_on("forno_painel") } }

      said = "#{I18n.t(reason, scope: "native_extensions.reasons")} Erro: #{own[locale]}"
      assert_includes error.message, said, [ reason, locale ].inspect
      assert_equal said, Extension.find_by!(name: "forno_painel").last_error, [ reason, locale ].inspect
    end

    Extension.native.delete_all
    native_state.update { it["failed"] = { "forno_painel" => { "reason" => "register_failed", "detail" => own["pt-BR"] } } }
    said = "Carregou, mas quebrou uma regra ao se registrar. Erro: #{own["pt-BR"]}"
    assert_equal said, error_listed("forno_painel")
    Extension.create!(name: "forno_painel", kind: "native_local", version: "1.0.0", enabled: true)
    Extension::Natives.sync_now
    assert_equal said, error_listed("forno_painel")
  end

  test "brings the boot file's developer mode back in line with the owner's, should a crash have come between them" do
    native_state.update { it["developer_mode"] = false }

    Extension::Natives.sync_now

    assert native_state.read["developer_mode"]
  end

  test "lists what the folder holds and what the rows remember, each with its state, problem and error" do
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    Extension.create!(name: "forno_sumido", kind: "native_local", version: "1.0.0", last_error: "Não carregou.")

    list = Extension::Natives.list.index_by(&:name)

    assert_equal %w[ forno_migra forno_painel forno_quebrado forno_sumido ], list.keys
    assert_equal [ "Painel do forno", true, false, nil ], list["forno_painel"].to_h.values_at(:title, :on, :running, :problem)
    assert_equal [ "missing", "Não carregou." ], list["forno_sumido"].to_h.values_at(:problem, :error)
  end

  private
    def error_listed(name) = Extension::Natives.list.find { it.name == name }.error

    Killed = Class.new(Exception) # rubocop:disable Lint/InheritException

    def assert_loads_only_what_is_on
      assert_empty native_state.read["on"] - Extension.native.on.pluck(:name), "the boot file loads code whose row is off"
    end

    # The process dies as it writes the boot file.
    def dying_at_the_file
      original = Brain::NativeExtensions.method(:state)
      dying = original.call.tap { |state| state.define_singleton_method(:update) { |&| raise Killed } }
      Brain::NativeExtensions.define_singleton_method(:state) { dying }
      yield
    ensure
      Brain::NativeExtensions.define_singleton_method(:state, original)
    end

    # The process dies as it writes the row.
    def dying_at_the_row
      Extension.define_method(:turn_off_native) { |**| raise Killed }
      yield
    ensure
      Extension.send(:remove_method, :turn_off_native)
    end

    def turn_on_all = acting_as(:owner) { %w[ forno_painel forno_quebrado forno_migra ].each { Extension::Natives.turn_on(it) } }
end
