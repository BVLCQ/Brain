require "test_helper"

# Profile, Preference, Source, Repository, Harness, DoorSetting and MemorySetup: schema and validations (P1-03).
class SettingsTest < ActiveSupport::TestCase
  test "profile keeps the curated text with a name, role and e-mail" do
    profile = Profile.new(name: "Você (demo)", role: "sócio-padeiro", email: "voce-demo@example.com", about: "Padeiro.\u2028Sócio.")

    assert profile.valid?
    assert_not Profile.new(name: "").valid?
    assert_not Profile.new(name: "Você (demo)", email: "voce").valid?
  end

  test "preference takes one of the themes" do
    assert_equal "auto", Preference.new.theme
    assert_equal({}, Preference.new.export_defaults)

    %w[ auto brain brain-dark ].each { |theme| assert Preference.new(theme:).valid?, theme }
    [ nil, "dark", "BRAIN" ].each { |theme| assert_not Preference.new(theme:).valid?, theme.inspect }
    assert_not Preference.new(export_defaults: [ "md" ]).valid?
  end

  test "source has a kind, a key and a window of at most 14 days" do
    source = Source.new(kind: "slack", key: "#forno-demo", window: "7d")

    assert source.valid?, source.errors.full_messages.to_sentence
    assert source.enabled
    assert_equal 0, source.consecutive_failures
    assert_equal [], source.read_tools

    %w[ 12h 14d 2w ].each { |window| assert Source.new(kind: "slack", key: "#forno-demo", window:).valid?, window }
    [ nil, "", "15d", "3w", "0d", "7", "7 d", "7m" ].each do |window|
      assert_not Source.new(kind: "slack", key: "#forno-demo", window:).valid?, window.inspect
    end
  end

  test "source reads documents and repositories on change, with no window" do
    assert Source.new(kind: "drive-doc", key: "doc-demo").valid?
    assert Source.new(kind: "github", key: "forno-demo/site").valid?
  end

  test "source refuses an unknown kind, a blank key and a repeated one" do
    Source.create!(kind: "gmail", key: "label:forno-demo", window: "1d")

    assert_not Source.new(kind: "fax", key: "x", window: "1d").valid?
    assert_not Source.new(kind: "gmail", key: "", window: "1d").valid?
    assert_not Source.new(kind: "gmail", key: "label:forno-demo", window: "1d").valid?
    assert Source.new(kind: "slack", key: "label:forno-demo", window: "1d").valid?
    assert_not Source.new(kind: "gmail", key: "x", window: "1d", consecutive_failures: -1).valid?
  end

  test "repository has a unique absolute path and the last commit seen" do
    Repository.create!(path: "/srv/forno-demo/site")

    assert Repository.new(path: "/srv/forno-demo/app", last_commit_seen: "a" * 40).valid?
    assert_not Repository.new(path: "/srv/forno-demo/site").valid?
    [ nil, "", "forno-demo/site", "/", Dir.home ].each do |path|
      assert_not Repository.new(path:).valid?, path.inspect
    end
    assert_not Repository.new(path: "/srv/forno-demo/app", last_commit_seen: "HEAD").valid?
  end

  test "harness has a slug, a known agent kind and what it has installed" do
    harness = harnesses(:claude_code)

    assert harness.mcp_registered
    assert_not harness.hook_installed
    assert Harness.new(slug: "hermes", name: "Hermes", agent_kind: "hermes").valid?
    assert_not Harness.new(slug: "claude-code", name: "Outro", agent_kind: "claude-code").valid?
    assert_not Harness.new(slug: "robo", name: "Robô", agent_kind: "robo").valid?
    assert_not Harness.new(slug: "Robô Demo", name: "Robô", agent_kind: "outro").valid?
  end

  test "door setting is off by default and lists its destinations" do
    door = DoorSetting.new(door: "exports")

    assert door.valid?
    assert_not door.enabled
    assert_equal [], door.destinations
    assert_not DoorSetting.new(door: "slack").valid?
    assert_not DoorSetting.new(door: "backup", destinations: "drive").valid?
    assert_not DoorSetting.new(door: "backup", destinations: [ "" ]).valid?

    DoorSetting.create!(door: "backup", destinations: [ "/srv/backups-demo" ])
    assert_not DoorSetting.new(door: "backup").valid?
  end

  test "memory setup has a mode, a provider per slot, a model per operation and the consent" do
    setup = MemorySetup.new

    assert_equal "embed", setup.mode
    assert setup.valid?
    assert MemorySetup.new(mode: "full", providers: { "llm" => "anthropic", "embeddings" => "local" },
      models: { "retain" => "modelo-demo" }, consents: { "llm" => "2026-12-14T10:00:00-03:00" }).valid?

    assert_not MemorySetup.new(mode: "total").valid?
    assert_not MemorySetup.new(providers: { "tts" => "local" }).valid?
    assert_not MemorySetup.new(providers: [ "local" ]).valid?
    assert_not MemorySetup.new(models: { "dream" => "x" }).valid?
    assert_not MemorySetup.new(consents: { "tts" => "ok" }).valid?
    assert_not MemorySetup.new(providers: { "llm" => "lmstudio" }).valid?, "outside the curated list"
    assert_not MemorySetup.new(providers: { "embeddings" => "custom" }).valid?, "a custom provider needs its endpoint and model"
    assert_not MemorySetup.new(base_urls: { "llm" => "https://api.forno-demo.com" }, providers: { "llm" => "anthropic" }).valid?
    assert_not MemorySetup.new(models: { "default" => "modelo\nHINDSIGHT_API_X=1" }).valid?
    assert MemorySetup.new(providers: { "embeddings" => "custom" }, base_urls: { "embeddings" => "https://vetores.forno-demo.com/v1" },
      slot_models: { "embeddings" => "vetor-demo" }).valid?
  end

  # P-07: no screen made such a row, and one made by hand is read in words, closed, in no list.
  test "door setting of the dropped feedback door is closed, unlisted and named in words" do
    assert_not DoorSetting.new(door: "feedback").valid?
    row = DoorSetting.new(door: "feedback", enabled: true).tap { it.save!(validate: false) }

    assert row.reload.valid?, "a saved row stays valid"
    assert_not row.open?
    assert_not_includes DoorSetting.listed.map(&:door), "feedback"
    assert_equal "uma porta que não está mais aqui", row.title
  end

  test "door settings list the doors Portas offers, saved or off by default" do
    DoorSetting.create!(door: "backup", enabled: true, destinations: [ "/srv/backups-demo" ])

    doors = DoorSetting.listed

    assert_equal %w[ exports backup ], doors.map(&:door)
    assert doors.find { it.door == "backup" }.enabled
    assert doors.reject { it.door == "backup" }.none?(&:enabled)
    assert doors.reject { it.door == "backup" }.none?(&:persisted?)
  end

  test "repository is named after its folder" do
    assert_equal "site", Repository.new(path: "/srv/forno-demo/site").name
  end
end
