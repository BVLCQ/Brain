require "test_helper"

# What is open after a switch (P6-05c, rule B, ADR-0025 item 25), by one table and one rule: off today stays off; on today and in the
# copy stays on with today's settings; on today and off in the copy stays off, and he is told; and the way back is exact. The Brain
# of this process is the one that comes; the one that leaves is in a file.
class Backup::Restore::ClosingTest < ActiveSupport::TestCase
  include QuietWatchMachine
  include Restoring

  HOSTED = { mode: "full", providers: { "llm" => "openai" }, mental_models: true }.freeze

  # Each opened in the Brain both come from, how he closes it, and how he only changes it.
  OPENINGS = {
    "door:docs" => [ -> { door("docs").turn_on }, -> { door("docs").turn_off } ],
    "door:backup" => [ -> { door("backup").turn_on }, -> { door("backup").turn_off } ],
    "auto_sync" => [ -> { Preference.current.change_auto_sync(enabled: true); Preference.current.add_auto_sync_time("06:00") },
      -> { Preference.current.change_auto_sync(enabled: false) }, -> { Preference.current.add_auto_sync_time("07:00"); Preference.current.remove_auto_sync_time("06:00") } ],
    "developer_mode" => [ -> { Preference.current.turn_on_developer_mode(typed: "ok") }, -> { Preference.current.turn_off_developer_mode } ],
    "extension:processes" => [ -> { Extension.turn_on("processes") }, -> { Extension.find_by!(name: "processes").turn_off } ],
    "extension:hindsight" => [ -> { Extension.turn_on("hindsight") }, -> { Extension.find_by!(name: "hindsight").turn_off } ],
    "extension:slack" => [ -> { Extension.turn_on("slack") }, -> { Extension.find_by!(name: "slack").turn_off } ],
    "source:slack/padaria" => [ -> { Source.add(kind: "slack", key: "padaria") }, -> { Source.find_by!(key: "padaria").remove }, -> { Source.find_by!(key: "padaria").revise(target: "o canal dos sócios", window: "2d") } ],
    "repository" => [ -> { Repository.create!(path: "/srv/receitas-demo") }, -> { Repository.find_by!(path: "/srv/receitas-demo").remove } ],
    "rule" => [ -> { denial.respond(answer: "liberar sempre") }, -> { denial.retract_answer(reason: "não precisa mais") } ],
    "agent" => [ -> { AccessToken.issue(name: "agente-demo", scopes: %w[ read write ]) }, -> { AccessToken.find_by!(name: "agente-demo").revoke } ],
    "device" => [ -> { phone("Celular da bancada") }, -> { Device.sole.update!(status: "retirado", taken_away_at: Time.current) } ]
  }.freeze

  def self.door(name) = DoorSetting.of([ name ]).first
  def self.phone(name, ends: 30.days.from_now, **) = Device.create!(status: "autorizado", name:, kind: "iphone", session_digest: Digest::SHA256.hexdigest(name), session_ends_at: ends, **)
  def self.claude = Harness.find_by!(slug: "claude-code")
  def self.denial = Question.where(kind: "permissao").order(:id).last

  setup do
    AccessToken.where(harness: self.class.claude).delete_all
    run = Run.create!(kind: "question_resume", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "harness" => self.class.claude.id, "question" => "ASK-1" })
    Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Read", detail: nil) ], run:)
    @all_off = another_brain
    in_person { OPENINGS.each_value { |open, _| self.class.class_exec(&open) } }
    MemorySetup.create!(**HOSTED)
    Credential.create!(key: "memory.llm", value: "chave-a")
    @all_on = another_brain
    @on = open_now
  end

  test "keeps off what is off today, each by itself, and says which; the rest comes as it is" do
    OPENINGS.each do |name, (_, close)|
      going_live(changed(&close)) do |told|
        assert_equal [ name ], told["stays_off"].keys.map { plain(it) }, name
        assert_empty told["goes_off"], name
        assert_equal @on.reject { plain(it) == name }, open_now, name
      end
    end
  end

  test "turns off an extension whose package is not loaded, so it does not come back on with the package" do
    package = extensions(:recall_lite).tap { it.update_columns(enabled: true) }
    copy = another_brain
    going_live(changed { Extension.find_by!(name: "recall_lite").turn_off }, arriving: copy) do |told|
      assert_not package.reload.enabled
      assert_equal [ "extension:recall_lite" ], told["stays_off"].keys
      assert_equal "extension_disabled", package.events.order(:id).last.action
    end
  end

  # A copy made before Slack's extension existed (P4-13c) has the source and no row for the extension.
  test "brings back a source of a kind from before its extension as it was, stopped, and turns no extension on for it" do
    slack = Source.find_by!(key: "padaria")
    Extension.find_by!(name: "slack").delete
    today, before = @all_on, slack.reload.attributes
    going_live(today) do |told|
      assert_equal [ before, true, false ], [ slack.reload.attributes, slack.valid?, slack.extension_on? ]
      assert_not Extension.exists?(name: "slack")
      assert_equal [ "extension:slack" ], told["goes_off"].keys.map { plain(it) }
    end
  end

  test "keeps on what is on in both, as he has it today" do
    OPENINGS.each do |name, (_, _, change)|
      next unless change

      today = changed(&change)
      going_live(today) do |told|
        assert_equal @on, open_now, name
        assert_equal rows(today), rows, name
        assert_equal [ [ name ], [ false, {}, {} ] ], [ told["kept"], told.values_at("any", "stays_off", "goes_off") ]
      end
    end
  end

  test "leaves off what the copy has off, and tells him it was on" do
    today = @all_on
    with_the_files_as_they_are { in_person { OPENINGS.each_value { |_, close| self.class.class_exec(&close) } } }
    going_live(today) do |told|
      assert_empty open_now
      assert_equal OPENINGS.keys.sort, told.values_at("goes_off", "reconnect").flat_map(&:keys).map { plain(it) }.sort
      assert_empty told["stays_off"]
    end
  end

  test "gives today's Brain back row for row, whatever the copy had, when nothing changed in between" do
    in_person { OPENINGS.each_value { |_, close, change| self.class.class_exec(&change) if change } }
    MemorySetup.current.update!(mode: "embed", providers: {}, mental_models: false)
    today = another_brain
    [ @all_off, @all_on, another_brain { in_person { OPENINGS.each_value { |_, close| self.class.class_exec(&close) } } } ].each do |copy|
      restored = after(copy, leaving: today)
      going_live(restored, arriving: today, back: true) do |told|
        assert_equal rows(today), rows
        assert_equal [ {}, false ], told.values_at("stays_off", "any")
      end
    end
  end

  test "takes along on the way back what he changed since the restore, and only that, through a second restore too" do
    restored = after(@all_on, leaving: @all_on) { in_person { self.class.door("docs").turn_off; Preference.current.add_auto_sync_time("09:00") } }
    again = after(@all_off, leaving: restored)
    [ restored, again ].each do |leaving|
      going_live(leaving, arriving: @all_on, back: true) do |told|
        assert_equal [ "door:docs" ], told["stays_off"].keys
        assert_equal @on - [ "door:docs" ], open_now
        assert_equal %w[ 06:00 09:00 ], AutoSync::Settings.current.times
      end
    end
  end

  test "an agent is on while one of its tokens works: scopes changed since, connected again, and truly revoked" do
    in_person { AccessToken.issue(scopes: %w[ read write ], harness: self.class.claude) }
    copy = another_brain
    again = -> { AccessToken.issue(scopes: %w[ read ], harness: claude); claude.access_tokens.active.order(:id).first.revoke }
    today = changed(&again)
    going_live(today, arriving: copy) do |told|
      assert_equal [ {}, { "agent:claude-code" => claude_name } ], told.values_at("stays_off", "reconnect")
      assert_empty told["goes_off"]
      assert_not_includes open_now, "agent:claude-code"
      assert_equal [ "reconnect" ], Backup::Restore::Closing.standing.keys

      restored = another_brain
      going_live(restored, arriving: today, back: true) { assert_equal rows(today), rows }
      # Connected again on the restored Brain, its file has that token: today's own does not work any more, and he is told.
      in_person { AccessToken.issue(scopes: %w[ read ], harness: self.class.claude) }
      assert_empty Backup::Restore::Closing.standing
      going_live(another_brain, arriving: today, back: true) { |back| assert_equal [ [ "agent:claude-code" ], {} ], [ back["reconnect"].keys, back["stays_off"] ] }
    end

    going_live(changed { claude.access_tokens.active.each(&:revoke) }, arriving: copy) do |told|
      assert_equal [ { "agent:claude-code" => claude_name }, {} ], told.values_at("stays_off", "reconnect")
    end
  end

  test "of two terminals of one name, keeps the one both know, and the gate says that one of them has to come back" do
    copy = another_brain
    today = changed { AccessToken.issue(name: "agente-demo", scopes: %w[ read ]) }
    going_live(today, arriving: copy) do |told|
      assert_equal [ {}, {} ], told.values_at("stays_off", "reconnect"), "the name still works"
      assert_equal 1, AccessToken.active.where(name: "agente-demo").count
    end
    openings = Backup::Restore::Side.at(copy) { |other| Backup::Restore::Side.at(today) { |live| Backup::Restore::Openings.new(other.remember, live.remember, back: false).tap(&:rows) } }
    assert_equal [ [], [ "agente-demo" ] ], [ openings.reconnect.values, openings.reconnect_some.values ]
  end

  test "keeps today's folder and hours for the copies, and the weekly copy on in it, a synced one he said yes to included" do
    [ "nova", "Library/CloudStorage/GoogleDrive-demo" ].each do |name|
      nova = @workspace.join(name).tap(&:mkpath)
      today = another_brain do
        in_person { Preference.current.arrange_backup({ "folder" => nova.to_s, "weekday" => 3, "time" => "05:00", "keep" => 12 }); self.class.door("backup").turn_on }
      end
      going_live(today) do |told|
        assert_equal [ nova.to_s, 3, "05:00", 12 ], Backup::Settings.current.then { [ it.folder, it.weekday, it.time, it.keep ] }
        assert Backup.weekly?, name
        assert_includes told["kept"], "backup_settings"
      end
    end

    # In the copy he had left that folder, and his yes was still to it; since then he went back and said yes again.
    drive, other = %w[ GoogleDrive-demo OneDrive-demo ].map { @workspace.join("Library/CloudStorage", it).tap(&:mkpath) }
    copy = another_brain { in_person { choose drive; self.class.door("backup").turn_on; choose other } }
    today = another_brain { in_person { choose drive; self.class.door("backup").turn_on } }
    going_live(today, arriving: copy) { assert Backup.weekly? }

    moved = another_brain { in_person { choose @workspace.join("Library/CloudStorage/OneDrive-demo").tap(&:mkpath) } }
    going_live(moved) { assert_not Backup.weekly?, "one he did not say yes to still asks" }
  end

  test "keeps today's limits of what an agent may bring, and with none to read only what the copy had off" do
    copy = another_brain { in_person { Preference.current.change_agent_limits({ "plan_add" => true, "task_close" => false }, name: "x") } }
    today = changed { Preference.current.change_agent_limits({ "task_drop" => false }, name: "x") }
    going_live(today, arriving: copy) do |told|
      assert_equal({ "task_drop" => false }, Preference.current.agent_limits)
      assert_includes told["kept"], "agent_limits"
    end
    alone = Backup::Restore::Side.at(copy) { |side| Backup::Restore::Openings.new(side.remember, nil, back: false).rows }
    assert_equal({ "task_close" => false }, alone.dig("agent_limits", "choices"))
  end

  test "lets an agent bring nothing when his limits cannot be written, and keeps them when the copies' settings cannot" do
    Backup::Restore::Closing.send(:shut, "agent_limits")
    assert Autonomy::Limits::SWITCHES.none?(&:on?)
    Backup::Restore::Closing.send(:shut, "backup_settings")
    assert Autonomy::Limits::SWITCHES.none?(&:on?)
  end

  # What the copy brought cannot be kept with today's settings of the copies: they go, and what he chose about his keys does not.
  test "keeps the keys of one letter off when the copies' settings cannot be written" do
    nova = @workspace.join("nova").tap(&:mkpath).to_s
    copy = another_brain { Preference.update_all(export_defaults: { Preference::LETTER_KEYS => false, Export::Defaults::KEY => { "folder" => 7 } }) }
    today = changed { Preference.current.arrange_backup({ "folder" => nova, "weekday" => 3, "time" => "05:00", "keep" => 12 }) }
    going_live(today, arriving: copy) do
      assert_equal({ Preference::LETTER_KEYS => false }, Preference.current.export_defaults)
      assert_not Preference.current.letter_keys?
    end
  end

  test "keeps memory's own settings of today, mental models and keys with them, so no key meets another provider" do
    today = changed { MemorySetup.current.update!(providers: { "llm" => "anthropic" }, mental_models: false); Credential.find_by!(key: "memory.llm").update!(value: "chave-b") }
    going_live(today) do |told|
      assert_equal [ "anthropic", false, "chave-b" ], [ MemorySetup.current.provider_of("llm"), MemorySetup.current.mental_models, Credential.find_by!(key: "memory.llm").value ]
      assert Memory.provider
      assert_equal [ "memory_setup" ], told["kept"]
      assert_no_match(/chave-|#{Regexp.escape(Credential.find_by!(key: "memory.llm").ciphertext_for(:value))}/, Event.order(:id).last(3).map { it.particulars.to_json }.join)
    end
  end

  # P5-14, P-25: his yes to a server that is not Brain's is of the Brain he gave it in.
  test "starts sending to no other memory server from a copy, on a computer with no Brain, and keeps the one of today" do
    there = { "server" => { "at" => "2026-12-14T10:00:00-03:00", "url" => "https://memoria.forno-demo.example", "bank" => "brain-0123456789ab", "here" => { "mode" => "full", "mental_models" => true } } }
    elsewhere = lambda do
      MemorySetup.current.update!(mode: "embed", mental_models: false, consents: MemorySetup.current.consents.merge(there))
      Credential.create!(key: "memory.server", value: "chave-de-la-demo") # secret-scan: allow
    end
    fresh = another_brain { [ DoorSetting, Extension, Source, Repository, AccessToken, Device, MemorySetup, Credential ].each(&:delete_all); Preference.delete_all }
    away = changed(&elsewhere)

    going_live(fresh, arriving: away) do
      setup = MemorySetup.current
      assert_equal [ false, "full", true, nil ], [ setup.elsewhere?, setup.mode, setup.mental_models, MemorySetup.server_key ]
      assert_equal "chave-a", Credential.find_by!(key: "memory.llm").value, "his own providers come as they were"
    end
    going_live(away) do
      assert_equal [ "https://memoria.forno-demo.example", "chave-de-la-demo" ], [ MemorySetup.current.server_url, MemorySetup.server_key ]
    end
    going_live(@all_on, arriving: away) do
      assert_equal [ false, nil ], [ MemorySetup.current.elsewhere?, MemorySetup.server_key ], "today's Brain is on this computer, so it stays"
    end
  end

  test "opens nothing on a computer that never had it, and keeps the copy's own settings for when he does" do
    self.class.denial.update!(answer: nil)
    fresh = another_brain { [ DoorSetting, Extension, Source, Repository, AccessToken, Device, MemorySetup, Credential ].each(&:delete_all); Preference.delete_all }
    going_live(fresh) do
      assert_empty open_now
      assert_equal [ %w[ 06:00 ], "openai" ], [ AutoSync::Settings.current.times, MemorySetup.current.provider_of("llm") ]
    end
    going_live(@all_on, arriving: fresh) do
      assert_empty open_now, "nor does the other way round, and what he set today is there"
      assert_equal [ %w[ 06:00 ], "openai", "chave-a" ], [ AutoSync::Settings.current.times, MemorySetup.current.provider_of("llm"), Credential.sole.value ]
    end
  end

  # The copy is opened on a computer that has none of his phones, or here, after he took one away or authorised another (P8-13).
  test "lets in only the phones that both Brains let in, keeps the row and the name of the others, and says which" do
    in_person { self.class.phone("Android do forno") }
    copy = another_brain
    waiting = -> { Device.create!(code_digest: "b" * 64, code_ends_at: 2.minutes.from_now) }
    elsewhere = changed { Device.delete_all; instance_exec(&waiting) }
    said = Event.create!(action: "task_closed", device: Device.find_by!(name: "Android do forno"), presence: "owner", actor_kind: "owner", occurred_on: Current.today)
    going_live(elsewhere, arriving: copy) do |told|
      assert_equal [ [ "Android do forno", "retirado" ], [ "Celular da bancada", "retirado" ] ], Device.order(:name).pluck(:name, :status)
      assert Device.all.all? { it.taken_away_at && it.valid? }
      assert_equal "Android do forno", said.reload.device.name
      assert_equal [ "Android do forno", "Celular da bancada" ], told["stays_off"].select { |key,| key.start_with?("device:") }.values.sort
      assert_no_match(/#{Device.pluck(:session_digest).join("|")}/, Backup::Restore::Closing.last.particulars.to_json)
    end

    today = changed { Device.find_by!(name: "Android do forno").update!(status: "retirado", taken_away_at: Time.current); phone("Celular novo") }
    going_live(today, arriving: copy) do |told|
      assert_equal [ [ "Android do forno", "retirado" ], [ "Celular da bancada", "autorizado" ] ], Device.order(:name).pluck(:name, :status)
      assert_equal [ [ "Android do forno" ], [ "Celular novo" ] ], told.values_at("stays_off", "goes_off").map { |names| names.select { |key,| key.start_with?("device:") }.values }
    end
  end

  # He lost the phone after a restore had shut it: Tirar o acesso is still there to press, and his word goes along to the Brain that
  # was kept, where the phone still got in (ADR-0035 item 11).
  test "a phone that a restore shut can still be taken away, and then it does not come back with the kept Brain" do
    kept = another_brain
    copy = changed { Device.delete_all }
    older = changed { Device.sole.update!(status: "retirado", taken_away_at: Time.current) }
    { "untouched" => [ -> { }, true ], "taken away" => [ -> { in_person { Device.sole.take_away } }, false ] }.each do |what, (then_he, back_in)|
      restored = after(older, leaving: kept) { assert Device.sole.session_digest, "still there to press"; then_he.call }
      going_live(restored, arriving: kept, back: true) { assert_equal back_in, Device.sole.let_in?, what }
    end
    shut = after(kept, leaving: copy) { assert_equal [ "retirado", true ], Device.sole.then { [ it.status, it.session_digest.present? ] }; in_person { Device.sole.take_away } }
    going_live(shut, arriving: kept, back: true) { assert_equal [ "retirado" ], Device.pluck(:status) }
  end

  test "a phone that ended unused is off, to the second" do
    freeze_time
    [ [ 1.second.from_now, true ], [ Time.current, false ], [ 1.second.ago, false ] ].each do |ends, on|
      Device.sole.update!(session_ends_at: ends)
      assert_equal on, open_now.any? { it.start_with?("device:") }, ends.to_s
    end
  end

  test "starts nothing for a memory that is off: the watch over the services finds it off" do
    memory_on = -> { Services::Watch.new(Memory::Runtime.new).send(:memory_on?) }
    assert memory_on.call
    going_live(changed(&OPENINGS["extension:hindsight"][1])) do
      assert_not memory_on.call
      assert_no_difference(-> { Run.count }) { Services::WatchJob.perform_now }
      assert_no_enqueued_jobs(only: Memory::SyncJob) { Memory::Sync.request_later }
    end
  end

  test "keeps a withdrawn yes to a door withdrawn, and never writes a token's digest or a repository's folder" do
    Approval.create!(approvable: DoorSetting.find_by!(door: "docs"), presence: "owner", via: "ui", payload_digest: "a")
    going_live(another_brain { in_person { Approval.active.where(approvable_type: "DoorSetting").sole.withdraw } }) do |told|
      assert_empty told.values_at("stays_off", "goes_off", "reconnect").flat_map(&:keys).grep(/approval/)
      assert_empty Approval.active.where(approvable_type: "DoorSetting")
      assert_no_match(%r{/srv/receitas-demo|#{AccessToken.find_by!(name: "agente-demo").token_digest}}, Backup::Restore::Closing.last.particulars.to_json)
    end
  end

  # `exports` (P6-08c), and `calendar` and `drive` (P6-10), which have a consent of their own too: a copy, and today's Brain, may have them on from before.
  test "takes a door that is no more for no opening, in the copy and today, and turns none on or off for it" do
    gone = { "exports" => nil, "calendar" => "c" * 64, "drive" => "d" * 64 }
    old = another_brain { gone.each { |door, consent| DoorSetting.new(door:, enabled: true, declaration_fingerprint: consent).save!(validate: false) } }
    going_live(@all_on, arriving: old) do |told|
      assert_empty told.values_at("stays_off", "goes_off").flat_map(&:keys)
      assert_equal gone, DoorSetting.where(door: gone.keys, enabled: true).pluck(:door, :declaration_fingerprint).to_h, "the rows stay as they were"
      assert_empty open_now & gone.keys.map { "door:#{it}" }
    end
    going_live(old) { |told| assert_empty told.values_at("stays_off", "goes_off").flat_map(&:keys) }

    going_live(@all_on) do
      last = Backup::Restore::Closing.last
      Event.create!(last.attributes.except("id", "particulars").merge("particulars" => last.particulars.merge("stays_off" => { "door:exports" => "a", "door:calendar" => "c", "door:drive" => "d", "door:docs" => "b" })))
      in_person { self.class.door("docs").turn_off }
      assert_equal [ "door:docs" ], Backup::Restore::Closing.standing["stays_off"].keys, "one a restore of before named is offered no more"
      assert_equal [ "a porta Exportações para o Drive", "a porta Agenda", "a porta Drive" ], Backup::Restore::Openings.lines(gone.transform_keys { "door:#{it}" }).map(&:to_s), "and still read in words"
    end
  end

  # His yes was spent by a send after the copy was made (#374): the Brain that comes back never sends under it again.
  test "withdraws a yes to a door that the Brain that left had already spent" do
    door = DoorSetting.find_by!(door: "docs")
    yes = Approval.create!(approvable: door, presence: "owner", via: "ui", payload_digest: "a")
    sent = lambda do
      Doors::Attempt.create!(door: door.door, kind: "drive_doc", payload_digest: "a", presence: "owner", status: "ok", harness: harnesses(:claude_code),
        approval: yes, tools: [], report: {}, denials: [], read_back: {})
    end

    assert Approval.active.exists?(yes.id)
    going_live(another_brain(&sent)) { assert_not Approval.active.exists?(yes.id) }
  end

  test "turns all of it off when the Brain that left cannot be read, and says why; and when it cannot, nothing is half done" do
    going_live(nil) do |told|
      assert_empty open_now
      assert_equal @on, told["unread"].keys
    end

    before = open_now
    # What it says of itself is written last.
    ApplicationRecord.connection.execute("CREATE TEMP TRIGGER refuses BEFORE INSERT ON main.events WHEN NEW.action = 'restore_kept_closed' BEGIN SELECT RAISE(ABORT, 'no room'); END")
    Backup::Restore.job.start({})
    Backup::Restore.job.update { it.merge!("journal" => "current_swapped") }
    waiting = Run.create!(kind: "backup", status: "na-fila", presence: "owner", actor_kind: "owner")
    assert_raises(ActiveRecord::StatementInvalid) { Backup::Restore.arrive }
    assert_equal "na-fila", waiting.reload.status, "the first start does all of it or none"
    assert_equal before, open_now
  end

  test "runs at the first start, with what closes the runs that waited, and once" do
    Backup::Restore.job.start({})
    switched_from(changed(&OPENINGS["door:docs"][1]), id: Backup::Restore.job.read["id"])
    Backup::Restore.arrive
    assert_includes open_now, "door:docs", "never on today's own, with nothing switched"

    Backup::Restore.job.update { it.merge!("journal" => "current_swapped") }
    2.times { Backup::Restore.arrive }
    assert_equal [ "door:docs" ], Event.where(action: Backup::Restore::Closing::ACTION).sole.particulars["stays_off"].keys
    assert_not_includes open_now, "door:docs"
  end

  test "does it once for each restore that went live, so what he turns on again stays on" do
    state = switched_from(changed(&OPENINGS["door:docs"][1]))
    Backup::Restore::Closing.settle(state)
    in_person { self.class.door("docs").turn_on }
    [ state, state.merge("id" => "outra", "status" => "failed"), state.merge("id" => "outra", "journal" => "storage_swapped"), state.merge("id" => "outra", "settled" => true), nil ].each do |again|
      assert_no_difference(-> { Event.count }) { Backup::Restore::Closing.settle(again) }
    end
    assert_includes open_now, "door:docs"
  end

  test "says the weekly copy is off as he left it, not by another's hand; and only the system writes this way" do
    going_live(changed(&OPENINGS["door:backup"][1])) { assert_not Backup::Standing.new.turned_off_by_another? }
    PRESENCE_CASES.keys.without(:system, :owner, :relay).each do |who|
      acting_as(who) do
        [ -> { Preference.current.keep_auto_sync({}, source: "x") }, -> { Preference.current.keep_backup({}, source: "x") }, -> { Source.find_by!(key: "padaria").keep(enabled: true, source: "x") },
          -> { DoorSetting.find_by!(door: "docs").keep(on: true, consent: "x", source: "x") }, -> { MemorySetup.current.keep({}, keys: {}, source: "x") }, -> { Repository.sole.remove }, -> { self.class.denial.take_rule_back(source: "x") } ].each do |write|
          assert_raises(Brain::Error::GateRequired, Brain::Error::ForbiddenPresence, who.to_s, &write)
        end
      end
    end
  end

  private
    # What he does in the Brain of a file is undone here, and what it did to the agents' files with it.
    def another_brain(...) = with_the_files_as_they_are { super }

    def claude_name = self.class.claude.name
    def plain(key) = key.sub(/\A(agent|device|rule|repository):.*/, "\\1")
    def open_now = Backup::Restore::Side.live.openings.select { |key, row| row["on"] && Backup::Restore::Openings::ALWAYS.exclude?(key) }.keys
    def rows(file = nil) = file ? Backup::Restore::Side.at(file, &:openings) : Backup::Restore::Side.live.openings
    def changed(&change) = another_brain { in_person { self.class.class_exec(&change) } }

    # What is restored from `copy` over `leaving`, with what he does then, in a file.
    def after(copy, leaving:, &then_he)
      restored = nil
      going_live(leaving, arriving: copy) { restored = another_brain(&then_he) }
      restored
    end

    # The first start on this Brain, or on the one of a file, after one that left; then as it was.
    def going_live(left, arriving: nil, back: false)
      with_the_files_as_they_are do
        ApplicationRecord.transaction(requires_new: true) do
          become arriving if arriving
          Backup::Restore::Closing.settle(switched_from(left, back:))
          yield Backup::Restore::Closing.last.particulars
          raise ActiveRecord::Rollback
        end
      end
    end
end
