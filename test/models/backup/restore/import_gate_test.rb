require "test_helper"
require "support/importing"

# What the gate of an import says that stays, comes and goes (P9-01c, Backup::Restore::ImportPlan), beside what the import then does: of a
# Brain nobody ever configured, of one configured in part and of one configured whole. Each sentence is there when it is true and only then.
class Backup::Restore::ImportGateTest < ActiveSupport::TestCase
  include Importing

  WATCH = { "slack-socios" => "#socios-demo", "slack-compras" => "#compras-demo", "slack-avisos" => "#avisos-demo", "slack-novo" => "#novo-demo", "slack-parado" => "#parado-demo" }.freeze
  # The sentences of the gate that this holds to the result, by the part of each that says what.
  SAID = %i[ stays copies_as_there copies_day_there copies_number_there packages sources_on sources_off sources_apart reads goes_off reconnect not_carried ].freeze
  APART = /, | e (?=[ao]s? )/

  setup do
    [ Preference, Source, DoorSetting, AccessToken, Credential, MemorySetup, Repository ].each(&:delete_all)
    Extension.where.not(name: "brain2_import").update_all(enabled: false)
    @brain2.join("config/watch.toml").write(WATCH.map { |key, channel| "[[source]]\nkey = \"#{key}\"\nkind = \"slack\"\nwindow = \"2d\"\nchannel = \"#{channel}\"\n#{"enabled = false\n" if key == "slack-parado"}" }.join("\n"))
    @brain2.join("config/brain.toml").open("a") { it.write("[backup]\nweekday = 3\nkeep = 12\n[runner]\nschedule = \"06:30\"\n") }
  end

  test "of a Brain nobody ever configured" do
    said = holds_true

    assert_equal "a sua entrada neste computador e a pasta e a hora das cópias", said[:stays]
    assert_equal [ "quarta", "12" ], said[:copies_as_there]
    assert_equal WATCH.keys.first(4).sort, said[:sources_on]
    assert_equal [ "Slack" ], said[:reads]
    assert_empty said.keys & %i[ packages sources_off sources_apart goes_off reconnect not_carried ]
    assert_not said[:memory]
  end

  test "of a Brain nobody ever configured, when Brain 2 says nothing of its copies" do
    @brain2.join("config/brain.toml").write(Brain2Folder::BRAIN_TOML)

    said = holds_true
    assert_equal "a sua entrada neste computador e a pasta, o dia, a hora e o número das cópias", said[:stays]
    assert_not said.key?(:copies_as_there)
  end

  test "of a Brain configured in part: memory with no key, one source off and one that reads another thing" do
    in_person do
      Preference.current.change_auto_sync(enabled: true)
      Preference.current.set_theme("brain-dark")
      MemorySetup.current.update!(mode: "embed")
      slack "slack-avisos", enabled: false
      slack "slack-compras", target: "o canal de outra coisa"
    end

    said = holds_true
    assert_equal "a sua entrada neste computador, os ajustes da memória e a pasta e a hora das cópias", said[:stays]
    assert_equal [ %w[ slack-avisos ], %w[ slack-compras ], %w[ slack-novo slack-socios ] ], said.values_at(:sources_off, :sources_apart, :sources_on)
    assert_equal "o Auto-sync", said[:goes_off]
    assert_equal "o tema", said[:not_carried]
    assert said[:memory]
  end

  test "of a Brain configured whole" do
    Brain::Extensions::Declarative.root = data.join("extensions").tap { it.join("forno_demo").mkpath }
    make_copy(at: 40.days.ago)
    in_person do
      choose folder
      %w[ focus slack ].each { Extension.turn_on(it) }
      WATCH.each_key { slack it }
      slack "slack-so-daqui", target: "#daqui"
      Repository.create!(path: "/srv/receitas-demo")
      DoorSetting.create!(door: "docs", enabled: true, destinations: [ "pasta-demo" ])
      DoorSetting.create!(door: "backup", enabled: true)
      Preference.current.change_auto_sync(enabled: true)
      Preference.current.add_auto_sync_time("05:45")
      Preference.current.set_theme("brain")
      Preference.current.set_number_key(Nav.entries.last.key, "9")
      Preference.current.set_letter_keys(false)
      Preference.current.arrange_export_folder(@workspace.join("exportacoes").to_s)
      Preference.current.update!(developer_mode: true)
      AccessToken.issue(name: "agente-demo", scopes: %w[ read ])
      MemorySetup.current.update!(mode: "embed", providers: { "embeddings" => "openai" })
      { "memory.embeddings" => "segredo-demo", "forgejo.token" => "outro-segredo-demo" }.each { |key, value| Credential.create!(key:, value:) }
    end
    turn_memory_on

    said = holds_true
    assert_equal "a sua entrada neste computador, os ajustes da memória, com as chaves dos provedores e a pasta, o dia, a hora e o número das cópias", said[:stays]
    assert_equal %w[ slack-avisos slack-compras slack-novo slack-socios ], said[:sources_on]
    [ "a extensão “Foco”", "a extensão “Hindsight”", "a porta “Docs”", "o Auto-sync", "o modo desenvolvedor", "a fonte “slack-parado”" ].each { assert_includes said[:goes_off], it }
    assert_equal "as outras chaves coladas aqui, o tema, as teclas das telas, as teclas de uma letra desligadas, a pasta das exportações, os horários do Auto-sync, os destinos escolhidos em Portas, a fonte “slack-so-daqui” e o repositório “receitas-demo”", said[:not_carried]
    assert_equal [ true, true ], said.values_at(:packages, :memory)
    assert_equal "“agente-demo”", said[:reconnect]
    assert_empty said.keys & %i[ copies_as_there sources_off sources_apart reads ]
  ensure
    Brain::Extensions::Declarative.root = nil
  end

  test "of Auto-sync only turned on, with a time in Brain 2" do
    in_person { Preference.current.change_auto_sync(enabled: true) }
    assert_equal [ "o Auto-sync", nil ], holds_true.values_at(:goes_off, :not_carried)
  end

  test "of Auto-sync turned on and off again, with nothing of it in Brain 2" do
    @brain2.join("config/brain.toml").write(Brain2Folder::BRAIN_TOML)
    in_person { [ true, false ].each { |on| Preference.current.change_auto_sync(enabled: on) } }
    assert_empty holds_true.keys & %i[ goes_off not_carried ]
  end

  test "of what this Brain and Brain 2 both have the same: Auto-sync's time and the opportunities' folder" do
    @brain2.join("config/brain.toml").open("a") { it.write("[oppdrive]\nroot = \"pasta-demo\"\n") }
    in_person do
      Preference.current.add_auto_sync_time("06:30")
      DoorSetting.create!(door: "opportunity_drive", destinations: [ "pasta-demo" ])
    end
    assert_not holds_true.key?(:not_carried)
  end

  test "of what this Brain has otherwise than Brain 2: another time beside, another folder, and Auto-sync's other settings" do
    @brain2.join("config/brain.toml").open("a") { it.write("[oppdrive]\nroot = \"pasta-demo\"\n") }
    in_person do
      %w[ 05:45 06:30 ].each { Preference.current.add_auto_sync_time(it) }
      Preference.current.change_auto_sync(catch_up: false)
      DoorSetting.create!(door: "opportunity_drive", destinations: [ "outra-pasta-demo" ])
    end
    assert_equal "os horários do Auto-sync, os outros ajustes do Auto-sync e os destinos escolhidos em Portas", holds_true[:not_carried]
  end

  test "of a number of copies that Brain does not keep" do
    @brain2.join("config/brain.toml").write("#{Brain2Folder::BRAIN_TOML}[backup]\nweekday = 3\nkeep = 9\n")
    assert_equal [ "quarta", "4, 8", "12", "8" ], holds_true[:copies_day_there]
  end

  test "of a day of the copies that is none" do
    @brain2.join("config/brain.toml").write("#{Brain2Folder::BRAIN_TOML}[backup]\nweekday = 9\nkeep = 12\n")
    assert_equal [ "12", "domingo" ], holds_true[:copies_number_there]
  end

  test "nothing reads by itself when nobody can tell what was open here" do
    arriving = Data.define(:openings, :names, :last_closing).new(openings: { "source:slack/a" => { "on" => true, "target" => "a" }, "extension:slack" => { "on" => true } }, names: {}, last_closing: nil)
    rows = Backup::Restore::Openings.new(arriving, nil, back: false, imported: true).rows

    assert_equal [ false, true ], rows.values_at("source:slack/a", "extension:slack").pluck("on")
  end

  test "says which of his documents are nowhere else, and whose permissions nobody can read" do
    assert_not plan.lines.any? { it.to_s.include?("você moveu para o Brain") }
    Original.where(id: Original.first).update_all(origin: "movido")
    assert_equal I18n.t("restores.gate.moved.one"), plan.lines.map(&:to_s).find { it.include?("você moveu para o Brain") }

    closed = plan.tap { |it| it.instance_variable_get(:@openings).define_singleton_method(:unread_rules) { [ "Claude Code" ] } }
    assert_includes closed.lines.map(&:to_s), I18n.t("restores.gate.unread_rules", agents: "“Claude Code”")
  end

  private
    def target_in_brain2(key) = Brain2::SourceWords.new("channel" => WATCH[key]).line
    def slack(key, target: target_in_brain2(key), enabled: true) = Source.create!(kind: "slack", key:, target:, window: "9d", read_tools: [ "mcp__slack__read" ], enabled:)

    # Reads the gate, imports, and holds each sentence to what then is; answers what each said.
    def holds_true
      lines, was, shelf_before = plan.lines.map(&:to_s), standing, shelf.copies.map(&:name)
      state = import_over
      assert_equal "succeeded", state["status"], state.inspect
      assert_empty shelf_before - Backup::Restore.held_copies, "the copies there were, all of them"
      become data.join("storage", primary)
      Backup::Restore::Closing.settle
      came = AutoSync::Settings.current.times == [ "06:30" ]
      assert_equal came, lines.include?(I18n.t("imports.found.set_aside.auto_sync_off"))
      assert_equal came, @brain2.join("config/brain.toml").read.include?("06:30")
      told = Backup::Restore::Closing.standing
      { "stays_off" => :sources_off, "apart" => :sources_apart }.each { |why, key| assert_equal told.fetch(why, {}).keys.map { it.split("/").last }.sort, said_in(lines).fetch(key, "").scan(/“(.+?)”/).flatten.sort, "told afterwards as before" }
      assert_equal said_in(lines).fetch(:goes_off, "").split(APART).sort, Backup::Restore::Openings.lines(told.fetch("goes_off", {})).map(&:to_s).sort, "and what went off, which he can turn on again"
      hold said_in(lines), was, standing
    end

    # What there is of each thing the gate speaks of, in this process's Brain.
    def standing
      preference = Preference.current
      { copies: Backup::Settings.current.state, key: data.join("master.key").read, memory: [ MemorySetup.order(:id).pick(:mode, :providers), Credential.where("key LIKE 'memory.%'").pluck(:key, :value) ],
        packages: Backup::Restore::Packages.here, extensions: Extension.on.pluck(:name).sort, sources: Source.order(:key).to_h { [ it.key, it.attributes.values_at("enabled", "target", "window", "read_tools") ] },
        on: { "o Auto-sync" => AutoSync::Settings.current.enabled, "o modo desenvolvedor" => preference.developer_mode, **%w[ docs backup ].to_h { [ "a porta #{it == "docs" ? "“Docs”" : I18n.t("configurations.doors.show.names.#{it}")}", DoorSetting.exists?(door: it, enabled: true) ] } },
        agents: AccessToken.active.pluck(:name), left: { "as outras chaves coladas aqui" => Credential.where.not("key LIKE 'memory.%'").exists?, "o tema" => preference.theme != "auto", "as teclas das telas" => preference.number_keys.any?,
          "as teclas de uma letra desligadas" => !preference.letter_keys?,
          "a pasta das exportações" => Export::Defaults.current.folder.present?, "os horários do Auto-sync" => AutoSync::Settings.current.times.presence, "os outros ajustes do Auto-sync" => AutoSync::Settings.current.then { it unless it.catch_up && it.remove_closed }&.state&.slice("catch_up", "remove_closed"),
          "os destinos escolhidos em Portas" => DoorSetting.pluck(:destinations).compact_blank.presence, "o repositório “receitas-demo”" => Repository.exists? } }
    end

    # What each sentence says, by its key: its own part, several parts, or true for one that has none.
    def said_in(lines)
      said = SAID.filter_map do |key|
        form = /\A#{Regexp.escape(I18n.t("imports.replace.#{key}")).gsub(/%\\\{\w+\\\}/, "(.*)")}\z/m
        line = lines.grep(form).first or next
        what = line.match(form).captures
        [ key, what.many? ? what : what.first || true ]
      end
      said.to_h.merge(memory: lines.include?(I18n.t("imports.replace.memory")))
    end

    def hold(said, was, now)
      %i[ sources_on sources_off sources_apart reads ].each { |key| said[key] = said[key].scan(/“(.+?)”/).flatten.sort if said.key?(key) }
      copies = { copies_as_there: %w[ weekday keep ], copies_day_there: %w[ weekday keeps most keep ], copies_number_there: %w[ keep weekday ] }.filter_map { |key, names| names.zip(said[key]).to_h if said.key?(key) }
      same = %w[ weekday keep ].to_h { [ it, was[:copies][it] == now[:copies][it] ] }.values.all?

      assert_equal was[:copies].slice("folder", "time"), now[:copies].slice("folder", "time")
      assert_equal same, said[:stays].include?("o dia, a hora e o número")
      assert_equal (same ? [] : [ { "weekday" => I18n.t("configurations.backup.show.weekdays")[now[:copies]["weekday"] - 1], "keep" => now[:copies]["keep"].to_s } ]), copies.map { it.except("keeps", "most") }
      assert_equal was[:key], now[:key]
      assert_equal [ was[:memory].first.present?, was[:memory].last.any? ], [ said[:stays].include?("os ajustes da memória"), said[:stays].include?("com as chaves") ]
      assert_equal was[:memory], now[:memory] if was[:memory].first
      assert_equal was[:packages], now[:packages]
      assert_equal was[:packages].any?, said.key?(:packages)
      assert_empty now[:packages] & now[:extensions]

      on = ->(sources) { sources.select { |_, (enabled)| enabled }.keys }
      assert_equal on.(now[:sources]), said.fetch(:sources_on, [])
      assert_equal WATCH.to_h { |key, _| [ key, [ target_in_brain2(key), "2d", [] ] ] }, now[:sources].transform_values { it.drop(1) }, "each reads what Brain 2 read, and no more"
      both_off = ->(key) { was[:sources].key?(key) && !now[:sources][key].first && key != "slack-parado" }
      assert_equal now[:sources].keys.select { both_off.(it) && !was[:sources][it].first }, said.fetch(:sources_off, [])
      assert_equal now[:sources].keys.select { both_off.(it) && was[:sources][it].first }, said.fetch(:sources_apart, [])

      title = ->(name) { Extension::Natives.title_of(name) }
      assert_equal (now[:extensions] - was[:extensions] - %w[ processes ]).map(&title), said.fetch(:reads, [])
      off = (was[:extensions] - now[:extensions]).map { "a extensão “#{title.(it)}”" } + was[:on].select { |name, is| is && !now[:on][name] }.keys
      off << "a fonte “slack-parado”" if was[:sources].dig("slack-parado", 0)
      assert_equal off.sort, said.fetch(:goes_off, "").split(APART).sort
      assert_equal (was[:agents] - now[:agents]), said.fetch(:reconnect, "").scan(/“(.+?)”/).flatten

      left = was[:left].select { |name, is| is && is != now[:left][name] }.keys + (was[:sources].keys - now[:sources].keys).map { "a fonte “#{it}”" }
      assert_equal left.sort, said.fetch(:not_carried, "").split(APART).sort
      assert_equal was[:memory].flatten.compact.any? || was[:extensions].include?("hindsight"), said[:memory]
      said
    end
end
