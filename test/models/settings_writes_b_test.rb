require "test_helper"

# Configurações writes, part B (P3-13): Rotina's shifts (B-14), Fontes' sources (G-03), Repositórios (G-04) and the
# theme, each a domain method with its event and its undo, the owner's in person or relayed (spec/07 §7: an unattended
# run never changes what is read).
class SettingsWritesModelsTest < ActiveSupport::TestCase
  # -- Rotina ---------------------------------------------------------------------------------------------------------

  # The fixtures' baker works Monday at dawn and at night; these tests start from an empty week.
  setup { Shift.delete_all if name.include?("shift") || name.include?("routine") }

  test "adds a shift on each day of a run at once, and records each" do
    shifts = acting_as(:owner) { Shift.add(days: "seg-sex", start_time: "05:00", end_time: "13:00") }

    assert_equal (1..5).to_a, shifts.map(&:weekday)
    assert_equal 5, Event.where(action: "shift_added").count
    assert_equal({ "weekday" => 1, "start_time" => "05:00", "end_time" => "13:00" }, Event.where(action: "shift_added").first.particulars["shift"])
  end

  test "refuses a shift that overlaps another, a night shift's hours after midnight and Sunday into Monday included" do
    acting_as(:owner) { Shift.add(days: "1", start_time: "08:00", end_time: "12:00") }
    acting_as(:owner) { Shift.add(days: "7", start_time: "22:00", end_time: "02:00") }

    [ [ "1", "11:00", "14:00" ], [ "1", "07:00", "08:30" ], [ "1", "01:00", "03:00" ], [ "seg-sex", "09:00", "10:00" ] ].each do |days, from, to|
      error = assert_raises(Brain::Error::Validation, [ days, from, to ].inspect) { acting_as(:owner) { Shift.add(days:, start_time: from, end_time: to) } }
      assert_match "se sobrepõe", error.message
    end
    assert_equal 2, Shift.count, "a run of days is all or none"

    acting_as(:owner) { Shift.add(days: "1", start_time: "12:00", end_time: "14:00") }
    acting_as(:owner) { Shift.add(days: "1", start_time: "02:00", end_time: "06:00") }
    assert_equal 4, Shift.count
  end

  test "refuses a time that is not one, a shift that ends when it starts, and a day that is not one" do
    [ [ "25:00", "26:00" ], [ "8:00", "12:00" ], [ "08:00 h", "12:00" ], [ "", "12:00" ], [ "08\u202800", "12:00" ] ].each do |from, to|
      assert_raises(Brain::Error::Validation, from.inspect) { acting_as(:owner) { Shift.add(days: "1", start_time: from, end_time: to) } }
    end
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Shift.add(days: "1", start_time: "08:00", end_time: "08:00") } }
    assert_equal "end_time", error.details[:field]
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Shift.add(days: "8", start_time: "08:00", end_time: "12:00") } }
    assert_equal 0, Shift.count

    acting_as(:owner) { Shift.add(days: "1", start_time: "\u0085 08:00\u2028", end_time: "12:00\u2029") }
    assert_equal [ "08:00", "12:00" ], Shift.sole.then { [ it.start_time, it.end_time ] }, "every kind of space around a time is trimmed"
  end

  test "keeps the routine the owner's, relayed too, and refuses an agent alone and an unattended run" do
    acting_as(:relay) { Shift.add(days: "1", start_time: "08:00", end_time: "12:00") }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Shift.add(days: "2", start_time: "08:00", end_time: "12:00") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Shift.add(days: "2", start_time: "08:00", end_time: "12:00") } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Shift.sole.remove } }
    assert_equal 1, Shift.count
  end

  test "removes a shift and its undo adds it back; an added shift's undo removes it" do
    shift = acting_as(:owner) { Shift.add(days: "3", start_time: "18:00", end_time: "02:00").sole }
    acting_as(:owner) { shift.remove }
    assert_equal 0, Shift.count

    acting_as(:owner) { Event.where(action: "shift_removed").sole.undo }
    assert_equal [ 3, "18:00", "02:00" ], Shift.sole.then { [ it.weekday, it.start_time, it.end_time ] }

    acting_as(:owner) { Event.where(action: "shift_added").last.undo }
    assert_equal 0, Shift.count
  end

  # #349: the undo puts the shift back on its own row, so the event that first added it still takes it away.
  test "puts a removed shift back on its row, and lets the event that added it take it away again" do
    shift = acting_as(:owner) { Shift.add(days: "3", start_time: "18:00", end_time: "02:00").sole }
    added = shift.events.sole
    acting_as(:owner) { shift.remove }

    acting_as(:owner) { Event.where(action: "shift_removed").sole.undo }
    assert_equal shift.id, Shift.sole.id
    assert added.reload.undoable?

    acting_as(:owner) { added.undo }
    assert_not Shift.exists?(shift.id)
  end

  test "says which half hours a shift covers, a night shift's split across midnight" do
    night = Shift.new(weekday: 1, start_time: "22:00", end_time: "01:30")

    assert_equal (44..47).to_a, night.half_hours
    assert_equal (0..2).to_a, night.half_hours(after_midnight: true)
    assert_equal [ 16, 17 ], Shift.new(weekday: 1, start_time: "08:15", end_time: "09:00").half_hours
  end

  # -- Fontes ---------------------------------------------------------------------------------------------------------

  test "adds a source with a week's window by default, none for one read on change, and records it" do
    turn_on "google", "slack"
    slack = acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria", read_tools: [ " mcp__conector__ler_canal ", "", "mcp__conector__ler_canal" ]) }
    doc = acting_as(:owner) { Source.add(kind: "drive-doc", key: "receita-do-pao", window: "2d") }

    assert_equal [ "7d", [ "mcp__conector__ler_canal" ] ], [ slack.window, slack.read_tools ]
    assert_nil doc.window
    assert_equal "slack-padaria", Event.where(action: "source_added").first.particulars.dig("source", "key")
  end

  test "refuses a kind no extension reads, a key Brain 2 would refuse, a key taken, and a window out of reach" do
    turn_on "google", "slack"
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.add(kind: "telegram", key: "x") } }
    assert_match "tipo de fonte 'telegram' não existe", error.message
    [ "Slack", "-slack", "slack time", "s" * 65, " " ].each do |key|
      assert_raises(Brain::Error::Validation, key.inspect) { acting_as(:owner) { Source.add(kind: "slack", key:) } }
    end
    acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria") }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria") } }
    assert_match "já existe uma fonte", error.message
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.add(kind: "gmail", key: "caixa", window: "3w") } }
    assert_match "no máximo 14 dias", error.message
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.add(kind: "gmail", key: "caixa", window: "auto") } }
    assert_match "janela inválida", error.message
  end

  test "edits a source's window, tools and switch, records only what changed, and undoes back" do
    turn_on "slack"
    source = acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria", window: "2d") }
    acting_as(:owner) { source.revise(window: "3d", enabled: false) }

    assert_equal [ "3d", false ], [ source.reload.window, source.enabled ]
    event = Event.where(action: "source_revised").sole
    assert_equal [ { "window" => "2d", "enabled" => true }, { "window" => "3d", "enabled" => false } ], event.particulars.values_at("before", "after")

    assert_no_difference(-> { Event.count }) { acting_as(:owner) { source.revise(window: "3d") } }
    acting_as(:owner) { event.undo }
    assert_equal [ "2d", true ], [ source.reload.window, source.enabled ]
  end

  test "takes a read tool by its whole name alone, and leaves the names a source already has" do
    turn_on "slack"
    whole = "mcp__conector__apagar_canal"
    [ "não sei", "ler_canal", "mcp__conector", "mcp__conector__", "mcp__conector__ler canal", "Bash" ].each do |name|
      error = assert_raises(Brain::Error::Validation, name) { acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria", read_tools: [ whole, name ]) } }
      assert_equal [ "read_tools", true ], [ error.details[:field], error.message.include?("'#{name}' não é o nome inteiro de uma ferramenta") ]
    end
    assert_equal [ whole ], acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria", read_tools: [ whole ]) }.read_tools, "what it does is not judged here"

    old = Source.create!(kind: "slack", key: "slack-antigo", window: "2d", read_tools: [ "ler_canal" ])
    acting_as(:owner) { old.revise(window: "3d", read_tools: [ "ler_canal", whole ]) }
    assert_equal [ "ler_canal", whole ], old.reload.read_tools
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.find(old.id).revise(read_tools: [ "ler_canal", "buscar" ]) } }
    acting_as(:owner) { old.revise(read_tools: [ whole ]) }
    acting_as(:owner) { Event.where(action: "source_revised").last.undo }
    assert_equal [ "ler_canal", whole ], old.reload.read_tools, "an undo brings back what it had"
    acting_as(:owner) { old.remove }
    acting_as(:owner) { Event.where(action: "source_removed").last.undo }
    assert_equal [ "ler_canal", whole ], Source.find(old.id).read_tools
  end

  test "removes a source, and its undo lists it again" do
    turn_on "jira"
    source = acting_as(:owner) { Source.add(kind: "jira", key: "jira-reforma", window: "1w", read_tools: [ "mcp__conector__buscar" ]) }
    acting_as(:owner) { source.remove }
    assert_not Source.exists?(key: "jira-reforma")

    acting_as(:owner) { Event.where(action: "source_removed").sole.undo }
    assert_equal [ "1w", [ "mcp__conector__buscar" ] ], Source.find_by!(key: "jira-reforma").then { [ it.window, it.read_tools ] }
  end

  # #349: the undo puts the source back on its own row, as it was (off stays off), so the event that first listed it
  # still takes it off.
  test "puts a removed source back on its row, and lets the event that listed it take it off again" do
    turn_on "jira", "slack"
    source = acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria", window: "2d") }
    added = source.events.sole
    acting_as(:owner) { source.remove }

    acting_as(:owner) { Event.where(action: "source_removed").sole.undo }
    assert_equal [ source.id, "2d", true ], Source.sole.then { [ it.id, it.window, it.enabled ] }
    assert added.reload.undoable?

    acting_as(:owner) { added.undo }
    assert_not Source.exists?(source.id)

    quiet = acting_as(:owner) { Source.add(kind: "jira", key: "jira-reforma").tap { it.revise(enabled: false) } }
    acting_as(:owner) { quiet.remove }
    acting_as(:owner) { Event.where(action: "source_removed").last.undo }
    assert_equal [ quiet.id, false ], Source.sole.then { [ it.id, it.enabled ] }
  end

  test "keeps the sources the present owner's: relayed yes, an agent alone sent to him, an unattended run refused" do
    turn_on "slack"
    acting_as(:relay) { Source.add(kind: "slack", key: "slack-padaria") }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Source.add(kind: "slack", key: "slack-outra") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Source.add(kind: "slack", key: "slack-outra") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Source.sole.revise(window: "1d") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Source.sole.remove } }
    assert_equal [ "slack-padaria", "7d" ], Source.sole.then { [ it.key, it.window ] }
  end

  # -- Repositórios ---------------------------------------------------------------------------------------------------

  test "follows a clone by its folder, and its undo stops following it" do
    folder = clone_folder("forno-e-farinha")
    repository = acting_as(:owner) { Repository.add(path: " #{folder} ") }

    assert_equal [ "forno-e-farinha", Pathname(folder).realpath.to_s ], [ repository.name, repository.path ]
    acting_as(:owner) { Event.where(action: "repository_added").sole.undo }
    assert_equal 0, Repository.count
  end

  test "keeps the folder's path out of the drawer's details, though a removal keeps it for its undo" do
    repository = acting_as(:owner) { Repository.add(path: clone_folder("receitas")) }
    acting_as(:owner) { repository.remove }
    added, removed = Event.where(action: %w[ repository_added repository_removed ]).order(:id).to_a

    assert_equal({ "name" => "receitas" }, added.particulars)
    assert_equal repository.path, removed.particulars["path"]
    helper = Object.new.extend(ActivitiesHelper)
    def helper.t(...) = I18n.t(...)
    [ added, removed ].each { |event| assert_not_includes helper.activity_fields(event).values.join(" "), repository.path, event.action }

    acting_as(:owner) { removed.undo }
    assert_equal repository.path, Repository.sole.path
  end

  # #349's pattern: the undo follows the folder again on its own row, so the event that first added it still stops it.
  test "follows a removed repository again on its row, and lets the event that added it stop following it" do
    repository = acting_as(:owner) { Repository.add(path: clone_folder("receitas")) }
    added = repository.events.sole
    acting_as(:owner) { repository.remove }

    acting_as(:owner) { Event.where(action: "repository_removed").sole.undo }
    assert_equal repository.id, Repository.sole.id
    assert added.reload.undoable?

    acting_as(:owner) { added.undo }
    assert_not Repository.exists?(repository.id)
  end

  test "refuses a folder that is no clone, the home folder, the disk's root, Brain's own folder and one that holds it, never repeating the path" do
    plain = Dir.mktmpdir("pasta-comum")
    [ plain, "#{plain}/nada", "/", Dir.home, "~", Rails.root.to_s, Rails.root.parent.to_s, Rails.root.join("app").to_s, "", " " ].each do |path|
      error = assert_raises(Brain::Error::Validation, path) { acting_as(:owner) { Repository.add(path:) } }
      assert_not_includes error.message, path, "a refusal never shows the path (L-07)" if path.length > 2
    end
    assert_equal 0, Repository.count
  end

  test "refuses Brain's data folder when its name reaches it through a link" do
    data = clone_folder("dados")
    link = File.join(Dir.mktmpdir("atalho"), "brain")
    File.symlink(data, link)
    before, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], link

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Repository.add(path: data) } }
    assert_equal 0, Repository.count
  ensure
    ENV["BRAIN_DATA_DIR"] = before
  end

  test "refuses the home folder when the home's name reaches it through a link" do
    home = clone_folder("casa")
    link = File.join(Dir.mktmpdir("atalho"), "casa")
    File.symlink(home, link)
    before, ENV["HOME"] = ENV["HOME"], link

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Repository.add(path: "~") } }
    assert_includes error.message, I18n.t("repositories.refusals.why.home")
    assert_equal 0, Repository.count
  ensure
    ENV["HOME"] = before
  end

  test "keeps the repositories the present owner's" do
    folder = clone_folder("loja")
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Repository.add(path: folder) } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Repository.add(path: folder) } }
    acting_as(:relay) { Repository.add(path: folder) }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Repository.add(path: folder) } }
    assert_match "loja já é acompanhado", error.message
  end

  # -- Portas ---------------------------------------------------------------------------------------------------------

  test "records a door's switch only when it moves" do
    door = DoorSetting.new(door: "backup")
    assert_no_difference(-> { Event.count }) { acting_as(:owner) { door.turn_off } }
    assert_not door.persisted?

    acting_as(:owner) { door.turn_on }
    assert_no_difference(-> { Event.count }) { acting_as(:owner) { door.turn_on } }
    acting_as(:owner) { door.turn_off }
    assert_no_difference(-> { Event.count }) { acting_as(:owner) { door.turn_off } }

    assert_equal %w[ door_setting_enabled door_setting_disabled ], door.events.order(:id).pluck(:action)
  end

  # -- Aparência ------------------------------------------------------------------------------------------------------

  test "sets the theme, records only a change, undoes it back, and refuses a theme that is not one" do
    preference = Preference.current
    acting_as(:owner) { preference.set_theme("brain-dark") }
    assert_equal "brain-dark", Preference.current.theme
    assert_no_difference(-> { Event.count }) { acting_as(:owner) { Preference.current.set_theme("brain-dark") } }

    acting_as(:owner) { Event.where(action: "preference_theme_changed").sole.undo }
    assert_equal "auto", Preference.current.theme

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Preference.current.set_theme("brain-escuro") } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Preference.current.set_theme("brain") } }
  end
end
