require "test_helper"

# Visão geral of Configurações (spec/04 §4, the owner's pick C of `cfg-visao`): one line per section with its level, and
# what asks for attention apart from what is in order.
class Configurations::OverviewTest < ActiveSupport::TestCase
  include ConnectedAgent

  test "has one line per section after Visão geral, in the menu's order" do
    overview = Configurations::Overview.new

    assert_equal Nav::SETTINGS.drop(1).map(&:key), overview.lines.map { it.setting.key }
    assert overview.lines.all? { it.level.in?(Configurations::Overview::LEVELS) && it.summary.present? }
  end

  test "asks for the profile while it is empty, and names the owner once it is set" do
    assert_equal [ "falta", "vazio: o agente usa o perfil para entender você" ], level_and_summary("profile")

    Profile.create!(name: "Você (demo)", role: "sócio-padeiro")

    assert_equal [ "ok", "Você (demo) · sócio-padeiro · #{Area.count} áreas" ], level_and_summary("profile")
  end

  test "asks for attention when a check is not in order, with the worst level" do
    connect_agent
    assert_equal "ok", line("health").level

    File.delete(ActiveStorage::Blob.service.path_for(originals(:manual_forno).file.key))

    assert_equal [ "erro", "1 checagem pede atenção · #{Health::Checks.all.size} ao todo" ], level_and_summary("health")
    assert_includes Configurations::Overview.new.attention.map { it.setting.key }, "health"
  end

  test "warns about sources that keep failing, and asks for one while there is none" do
    assert_equal "falta", line("sources").level

    Extension.create!(name: "slack", version: "1.0.0", enabled: true)
    Source.create!(kind: "slack", key: "#forno-demo", window: "7d", consecutive_failures: Configurations::Overview::FAILING_READS)
    Source.create!(kind: "gmail", key: "label:forno-demo", window: "1d")

    assert_equal [ "aviso", "2 fontes · 1 com falhas seguidas" ], level_and_summary("sources")
    Source.update_all(consecutive_failures: 0)
    assert_equal [ "aviso", "2 fontes · 1 sem ferramentas de leitura" ], level_and_summary("sources")
    turn_off "slack"
    assert_equal [ "desligado", "2 fontes · 2 sem extensão ligada para ler" ], level_and_summary("sources")
    turn_on "google"
    assert_equal [ "ok", "2 fontes · 1 sem extensão ligada para ler" ], level_and_summary("sources")
    Source.find_by!(kind: "slack").update!(enabled: false)
    assert_equal [ "ok", "2 fontes · só o que está lá é lido" ], level_and_summary("sources"), "one he switched off himself is not stopped"
  end

  test "says memory is off when the owner turned it off" do
    MemorySetup.create!(mode: "none")

    assert_equal "desligado", line("memory").level
    assert_not_includes Configurations::Overview.new.attention.map { it.setting.key }, "memory"
  end

  test "says of the memory what Saúde says on the same page: how the watch saw its server last" do
    extensions(:hindsight).update!(enabled: true)
    state = Memory::Runtime.new.state
    mode = I18n.t(Memory.mode, scope: "settings.memory.modes")

    { { "problem" => "server_stopped" } => [ "aviso", "não responde", "aviso" ], { "problem" => "server_missing" } => [ "aviso", "não instalada", "aviso" ],
      { "problem" => "lm_studio_stopped" } => [ "aviso", "pede atenção", "aviso" ], {} => [ "info", "não conferida", "ok" ] }.each do |watch, (level, words, health)|
      state.update(watch:)
      assert_equal [ level, "memória #{mode} · #{words}" ], level_and_summary("memory")
      assert_equal health, Health::Checks.memory.level
    end

    state.update(watch: { "checked_at" => Time.current.iso8601 })
    assert_equal [ "ok", "memória #{mode}" ], level_and_summary("memory")
  end

  test "counts the doors that are on, and no row of a door that is gone" do
    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }
    DoorSetting.new(door: "feedback", enabled: true).save!(validate: false)

    assert_equal [ "ok", "1 de 1 ligada · o backup roda sozinho" ], level_and_summary("doors")
    assert_equal [ "falta", "nenhum backup ainda" ], level_and_summary("backup")
  end

  test "counts the door of an extension that is on, as Portas lists it" do
    acting_as(:owner) { Extension.turn_on("focus", consent: %w[ focus ]) }

    assert_equal [ "ok", "1 de 2 ligada · cada envio passa por você" ], level_and_summary("doors")
  end

  test "files what is in order by its group, and lists the extensions that are off" do
    overview = Configurations::Overview.new

    assert overview.in_order.values.flatten.none?(&:attention?)
    assert_equal overview.lines.size, overview.attention.size + overview.in_order.values.sum(&:size)
    assert_equal Extension.off.count, overview.extensions_off.size
    assert_includes overview.extensions_off, "Hindsight"
  end

  private
    def line(key)
      Configurations::Overview.new.lines.find { it.setting.key == key }
    end

    def level_and_summary(key)
      line(key).then { [ it.level, it.summary ] }
    end
end
