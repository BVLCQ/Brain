require "test_helper"

# Letting a Brain a restore kept go (P6-05d, ADR-0025 item 29): what proves the folder, the states its name says, and what is told.
class Backup::Restore::LettingGoTest < ActiveSupport::TestCase
  include Restoring, DiskFixtures, KeptBrain

  LettingGo = Backup::Restore::LettingGo

  test "takes the chosen one away, whole, and nothing else, and says for good what he did" do
    chosen, other = keep_a_brain, keep_a_brain
    outside = @workspace.join("fora").tap(&:mkpath)
    outside.join("meu.txt").write("meu")
    chosen.join("files/elo").make_symlink(outside)
    rest = everything(data, except: chosen)
    let_go chosen
    assert_equal [ "released-#{id_of(chosen)}" ], names.grep(/releas/), "his answer waits for no erasing"
    perform_enqueued_jobs

    assert_equal rest, everything(data)
    assert_equal "meu", outside.join("meu.txt").read, "a link goes, and never what it points at"
    assert_equal [ other.basename.to_s ], Backup::Restore.kept.map(&:name)
    event = Event.where(action: LettingGo::ACTION).sole
    assert_equal [ "owner", chosen.basename.to_s, at(MOMENT) ], [ event.presence, *event.particulars.values_at("kept", "at") ]
    assert_equal 5, event.particulars["files"], "the link counted"
    assert_equal :irreversible, event.undo_state
    assert_nil Health::Checks.kept
    assert_raises(Brain::Error::Validation) { let_go chosen }
    assert_equal 1, Event.where(action: LettingGo::ACTION).count
  end

  # Each makes of a kept folder something Brain cannot be sure of.
  NOT_ONE = {
    "its name in another case" => [ ->(kept) { kept.basename.to_s.upcase }, nil ],
    "a way out" => [ ->(_) { "../storage" }, nil ],
    "a name the engine never gives" => [ ->(kept) { File.rename(kept, kept.dirname.join("kept-ab12")); "kept-ab12" }, :kept_not_brains ],
    "no name" => [ ->(_) { nil }, nil ],
    "a link to one" => [ ->(kept) { away(kept).then { |real| kept.make_symlink(real) } }, nil ],
    "its databases elsewhere, by a link" => [ ->(kept) { away(kept.join("storage")).then { |real| kept.join("storage").make_symlink(real) } }, nil ],
    "its files elsewhere, by a link" => [ ->(kept) { away(kept.join("files")).then { |real| kept.join("files").make_symlink(real) } }, nil ],
    "no files folder" => [ ->(kept) { away(kept.join("files")) }, nil ],
    "a database that is a link" => [ ->(kept) { away(kept.join("storage", primary)).then { |real| kept.join("storage", primary).make_symlink(real) } }, :kept_not_brains ],
    "no note, and a database that is not Brain's" => [ ->(kept) { note(kept).delete; kept.join("storage", primary).binwrite("x" * 9000) }, :kept_not_brains ],
    "no note, and somebody else's database" => [ ->(kept) { note(kept).delete; kept.join("storage", primary).tap(&:delete).then { |file| SQLite3::Database.new(file.to_s) { it.execute("CREATE TABLE x (y)") } } }, :kept_not_brains ],
    "the folder that is in use" => [ ->(kept) { files.rename(@workspace.join("de lado")); files.make_symlink(kept.join("files")) }, :kept_in_use ],
    "a restore that could not be undone" => [ ->(_) { restores.join("refused-0123456789ab").write("") }, :kept_looked_at ]
  }.freeze

  test "takes nothing it cannot prove to be a kept Brain, whole, and not the one that runs" do
    NOT_ONE.each do |what, (change, reason)|
      kept = keep_a_brain
      name = instance_exec(kept, &change)
      name = kept.basename.to_s unless what.match?(/name|way out/)
      before = everything(data)
      refusal = assert_raises(Backup::Restore::Refused, Brain::Error::Validation, what) { let_go(name) }
      reason ? assert_equal(reason, refusal.reason, what) : assert_equal(I18n.t("restores.refusals.kept_gone"), refusal.message, what)
      assert_equal before, everything(data), what
    ensure
      files.delete && @workspace.join("de lado").rename(files) if files.symlink?
      FileUtils.rm_rf(restores.children)
    end
    assert_empty Event.where(action: LettingGo::ACTION)
  end

  test "takes nothing with another disk mounted inside it" do
    kept = keep_a_brain
    proof = LettingGo::Proof.new(kept)
    proof.define_singleton_method(:entries) { super().map { |entry| entry.first == "/files/2026" ? [ *entry[..-2], entry.last + 1 ] : entry } }
    assert LettingGo::Proof.new(kept).judge
    assert_equal :kept_in_use, assert_raises(Backup::Restore::Refused) { proof.judge }.reason
  end

  test "takes one whose note is gone, by its database, and says it has no date" do
    kept = keep_a_brain
    note(kept).delete
    let_go kept
    perform_enqueued_jobs
    assert_empty names.grep(/kept|releas/)
    assert_equal I18n.t("restores.undated"), Event.where(action: LettingGo::ACTION).sole.particulars["at"]
  end

  test "looks without changing what it judges, and says it did not read all, with a log of SQLite's beside the database" do
    kept = keep_a_brain
    [ -> { }, -> { note(kept).delete } ].each.with_index do |change, round|
      change.call
      leave_a_log(kept) { it.execute("INSERT INTO areas (name, slug, created_at, updated_at) VALUES (?, ?, '2026-12-01', '2026-12-01')", [ "Só no registro #{round}", "registro-#{round}" ]) }
      assert_operator kept.join("storage").children.find { it.to_s.end_with?("-wal") }.size, :>, 0
      before, seal = everything(kept), seal_of(kept)
      plan = plan_of(kept)
      plan.to_h
      assert_includes plan.warning.to_s, I18n.t("restores.gate.let_go_partly")
      assert_not_includes plan.lines.join, I18n.t("restores.gate.let_go_same")
      assert_equal [ before, seal ], [ everything(kept), seal_of(kept) ]
    end
  end

  test "reads a database as it lies wherever it is, whatever the name of its folder" do
    odd = @workspace.join("Pão & cia 100% #1?", "a+b").tap(&:mkpath).join(primary)
    write_brain odd
    assert_operator Backup::Source.open(odd, as_it_lies: true) { it.get_first_value("SELECT COUNT(*) FROM events") }, :>, 0
    assert_equal [ odd ], odd.dirname.children
    assert_raises(SQLite3::Exception) { Backup::Source.open(odd, as_it_lies: true) { it.execute("DELETE FROM events") } }
  end

  test "takes nothing when the folder changed after he read what goes, or as it left its name" do
    kept = keep_a_brain
    CHANGES.each do |what, change|
      plan = plan_of(kept)
      plan.to_h
      instance_exec(kept, &change)
      after = everything(restores)
      assert_equal :kept_changed, assert_raises(Backup::Restore::Refused, what) { let_go(plan) }.reason, what
      assert_equal after, everything(restores), what
    end
    before = everything(restores)
    just_before(File, :rename) { raise Errno::EACCES }
    assert_equal :kept_stays, assert_raises(Backup::Restore::Refused) { let_go(kept) }.reason
    assert_equal before, everything(restores)
    assert_empty Event.where(action: LettingGo::ACTION)
    assert_no_enqueued_jobs only: Backup::SettleRestoreJob
  end

  test "goes back to its name, whole, when the act is undone before it counts, or was cut with no event" do
    kept = keep_a_brain
    told kept
    before = everything(restores)
    ApplicationRecord.transaction(requires_new: true) do
      let_go kept
      assert_match(/\Areleasing-#{id_of(kept)}-\h{12}\z/, names.grep(/releas|kept/).sole)
      raise ActiveRecord::Rollback
    end
    assert_equal before, everything(restores), "whatever an earlier act said"

    cut = keep_a_brain
    before = everything(restores)
    cut.rename(aside_of(cut))
    first_start
    assert_equal before, everything(restores)
    assert_equal 1, Event.where(action: LettingGo::ACTION).count
  end

  test "goes on when it was cut with its event there, and never before that event is on the disk" do
    kept = keep_a_brain
    told kept
    kept.rename(aside = aside_of(kept))
    whole = everything(aside)
    with_durable(DurableSpy.new) do |disk|
      disk.before_commit = -> { raise Original::Shelf::Disk::Busy }
      first_start
      assert_equal whole, everything(aside)
      assert_equal "erasing", Health::Checks.kept.reason
      disk.before_commit = nil
      first_start
    end
    assert_empty names.grep(/releas|kept/)
  end

  test "goes back when an act was cut before its event, though an earlier act of the same folder has one" do
    kept = keep_a_brain
    told kept
    before = everything(restores)
    kept.rename(aside_of(kept, "ffffffffffff"))
    first_start
    assert_equal before, everything(restores)
  end

  test "says nothing is left of a folder that goes while it is looked at" do
    kept = keep_a_brain
    kept.rename(released = restores.join("released-#{id_of(kept)}"))
    assert_equal "erasing", Health::Checks.kept.reason
    just_before(Find, :find) { FileUtils.rm_rf(released) }
    assert_nil Health::Checks.kept
  end

  test "vouches for the copy made before the switch only while its list says it is whole and every file of the list is there" do
    restore other_copy
    first_start
    kept = Backup::Restore.kept.sole.folder
    copy = plan_of(kept).safety
    assert_equal Backup::BEFORE_RESTORE, copy.why
    assert_includes plan_of(kept).lines.join("\n"), "O conteúdo deles não foi conferido agora"
    assert_nil plan_of(kept).warning

    [ Backup::Copy::DATABASE, copy.manifest["entries"].map { it["path"] }.find { it.start_with?(Backup::Copy::FILES) } ].each do |file|
      copy.path.join(file).rename(away = @workspace.join("tirado"))
      plan = plan_of(kept)
      assert_nil plan.safety, file
      assert_equal I18n.t("restores.gate.let_go_no_copy"), plan.warning.to_s, file
      assert_not_includes plan.lines.join, copy.name, file
      away.rename(copy.path.join(file))
    end
    assert plan_of(kept).safety
  end

  test "goes on erasing what was half erased, whichever database runs by then" do
    kept = keep_a_brain
    kept.rename(restores.join("released-#{id_of(kept)}"))
    restores.join("released-#{id_of(kept)}/storage", primary).delete
    Backup::TickJob.perform_now
    assert_empty names.grep(/releas|kept/)
  end

  test "says how much a disk that refuses has left, tries again, and holds up no backup, restore, way back or start" do
    copy = other_copy
    restore(copy)
    first_start
    refusing do
      let_go Backup::Restore.kept.sole.folder
      perform_enqueued_jobs
      assert_equal %w[ aviso erasing ], Health::Checks.all.find { it.check.to_s == "kept" }.then { [ it.level, it.reason ] }
      assert_match(/ainda tem \d+ arquivos no disco/, Health::Checks.kept.cause)
      assert_equal %w[ ok done_alone ], health

      Backup::Restore.arrive
      in_person { assert Backup.start(why: Backup::ASKED, folder: Backup::Folder.current, prov: "declarado") }
      Run.where(kind: "backup").update_all(status: "concluido")
      assert_equal "succeeded", restore(copy)["status"]
      first_start
      assert_equal "succeeded", go_back["status"]
      first_start
      assert_equal "erasing", Health::Checks.kept.reason
    end
    Backup::TickJob.perform_now
    assert_nil Health::Checks.kept
    assert_equal 1, Backup::Restore.kept.size
  end

  test "says one that could not go back is whole and out of its place, until it is back" do
    kept = keep_a_brain
    kept.rename(aside_of(kept))
    just_before(File, :rename) { raise Errno::EACCES }
    LettingGo.settle
    Run::Lock.hold_kind(Backup::KIND) { assert_nil Health::Checks.kept, "an act may be half way: nobody knows it is stranded" }
    assert_equal %w[ aviso stranded ], Health::Checks.kept.then { [ it.level, it.reason ] }
    first_start
    assert_nil Health::Checks.kept
    assert_predicate kept, :directory?
  end

  test "waits for a restore to be told, and for a backup, and is only where a restore can be" do
    kept = keep_a_brain
    Backup::Restore.availability = -> { false }
    assert_equal I18n.t("restores.refusals.unavailable"), assert_raises(Brain::Error::Validation) { let_go(kept) }.message
    Backup::Restore.availability = -> { true }
    Backup::Restore.job.start({})
    assert_equal I18n.t("restores.refusals.letting_go_restoring"), assert_raises(Brain::Error::Validation) { let_go(kept) }.message
    Backup::Restore.job.finish(:failed, reason: :disk)
    run = Run.create!(kind: "backup", status: "na-fila", presence: "owner", actor_kind: "owner")
    assert_equal I18n.t("restores.refusals.letting_go_copying"), assert_raises(Brain::Error::Validation) { let_go(kept) }.message
    run.update_columns(status: "cancelado")
    Run::Lock.hold(run) { assert_equal I18n.t("restores.refusals.letting_go_copying"), assert_raises(Brain::Error::Validation) { let_go(kept) }.message }
    let_go kept
    assert_not_predicate kept, :exist?
  end

  test "is his in person alone, once" do
    plan = plan_of(keep_a_brain)
    before = everything(restores)
    { { presence: "agent" } => Brain::Error::GateRequired, { presence: "agent", quote: "ok", relaying: true } => Brain::Error::GateRequired,
      { presence: "unattended" } => Brain::Error::ForbiddenPresence, { presence: "system" } => Brain::Error::ForbiddenPresence }.each do |who, refusal|
      Current.set(**who.slice(:presence, :quote), via: "mcp") { assert_raises(refusal, who.inspect) { plan.start(by: Backup::InPerson.now) } }
    end
    [ nil, true, "owner" ].each { |by| assert_raises(ArgumentError) { plan.start(by:) } }
    in_person do
      spent = Backup::InPerson.now.tap(&:spend)
      assert_raises(Brain::Error::GateRequired) { plan.start(by: spent) }
    end
    assert_equal before, everything(restores)
  end

  private
    CHANGES = {
      "a file more" => ->(kept) { kept.join("files/nova.md").write("nova") },
      "a file written again" => ->(kept) { kept.join("files/ata.md").then { |file| file.write("ATA"); File.utime(Time.now, Time.now + 5, file) } },
      "a file gone" => ->(kept) { kept.join("files/nova.md").delete },
      "another folder of the same name" => ->(kept) { FileUtils.cp_r(kept, @workspace.join("igual"), preserve: true); FileUtils.rm_rf(kept); FileUtils.mv(@workspace.join("igual"), kept) }
    }.freeze

    def let_go(what)
      plan = what.is_a?(LettingGo::Plan) ? what : plan_of(what)
      in_person { plan.start(by: Backup::InPerson.now) }
    end

    ACT = "0a1b2c3d4e5f"
    def aside_of(kept, act = ACT) = restores.join("releasing-#{id_of(kept)}-#{act}")

    def told(kept)
      Event.create!(action: LettingGo::ACTION, eventable_type: "Backup::Restore", particulars: { kept: kept.basename.to_s, act: ACT }, prov: "declarado", source: "painel", occurred_on: Date.current, presence: "owner", actor_kind: "owner")
    end

    def names = restores.children(false).map(&:to_s)
    def away(path) = @workspace.join(SecureRandom.hex(4)).tap { path.rename(it) }
    def seal_of(kept) = LettingGo::Proof.new(kept).seal

    # A disk that takes no deletion of a kept Brain's files, while the block runs.
    def refusing
      disk = Backup::Eraser::Disk.singleton_class
      disk.alias_method :unlink_of_old, :unlink
      disk.define_method(:unlink) { |path| path.include?("/released-") ? raise(Errno::EPERM) : File.unlink(path) }
      yield
    ensure
      disk.alias_method :unlink, :unlink_of_old
      disk.remove_method :unlink_of_old
    end

    def health = Health::Checks.restore.then { [ it.level, it.reason ] }
end
