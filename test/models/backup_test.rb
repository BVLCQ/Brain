require "test_helper"

# A copy as a live job (Backup): who may ask for one, one at a time, what each step says, and what never leaves in one.
class BackupTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, BackupWorkspace

  setup { @machine, Health::Checks.machine = Health::Checks.machine, FakeHealthMachine.new }

  teardown do
    Health::Checks.machine.remove
    Health::Checks.machine = @machine
  end

  test "makes a copy for the owner and for an agent relaying him, and for no other voice" do
    %i[ owner relay ].each do |who|
      run = acting_as(who) { Backup.start_now }
      run.execute_now
      assert_predicate run.reload, :succeeded?, run.steps.map(&:message).inspect
      assert_equal Backup::ASKED, Backup::Shelf.new.newest.why
    end
    assert_equal 2, Backup::Shelf.new.copies.size

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Backup.start_now } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Backup.start_now } }
    assert_equal 2, Run.where(kind: "backup").count
  end

  test "says what each step came to, in plain words" do
    run = acting_as(:owner) { Backup.start_now }
    run.execute_now
    said = run.reload.steps.to_h { [ it.key, it.message ] }

    assert_equal %w[ database files events settings manifest check shelve ], said.keys
    assert_match(/registro/, said["events"])
    assert_equal "A cópia abriu, e cada arquivo bateu com a lista.", said["check"]
    assert_match(/\ACópia guardada: /, said["shelve"])
    assert_no_match %r{/|sqlite|Errno}i, said.values.compact.join(" ")
  end

  test "leaves nothing behind when he cancels while a step works" do
    run = acting_as(:owner) { Backup.start_now }
    steps = Backup::Steps.new(run)
    going = steps.send(:work)
    going.define_singleton_method(:through) { |stage| super(stage).tap { Run.find(run.id).then { |it| Current.set(presence: "owner", via: "ui") { it.cancel } } if stage == :files } }
    run.definition[:database].work.call(run)
    steps.files

    assert_predicate run.reload, :canceled?
    assert_empty Backup::Folder.current.path.children
  end

  test "names the first documents the copy went without, lost or changed by hand, and only to him" do
    log = StringIO.new
    previous, Rails.logger = Rails.logger, ActiveSupport::Logger.new(log)
    own, new_source = source, Backup::Source.method(:new)
    Backup::Source.define_singleton_method(:new) { |**| own }
    %w[ a.md b.md c.md d.md inteiro.md ].each { add_file it }
    %w[ a.md b.md ].each { stored_path(it).delete }
    said = -> { acting_as(:owner) { Backup.start_now }.tap(&:execute_now).reload.steps.find { it.key == "files" }.message }
    assert_equal "A cópia ficou sem 2 originais, ou com versões alteradas deles, porque era assim que eles estavam na pasta do Brain: “a.md” e “b.md”.", said.call
    %w[ c.md d.md ].each { stored_path(it).write("à mão") }
    assert_equal "A cópia ficou sem 4 originais, ou com versões alteradas deles, porque era assim que eles estavam na pasta do Brain: “a.md”, “b.md”, “c.md” e mais 1.", said.call
    %w[ a b c ].each { |name| writing { it.execute("DELETE FROM active_storage_blobs WHERE key = ?", [ "#{name}.md" ]) } }
    assert_equal "A cópia ficou sem o original de “d.md”, ou com uma versão alterada dele, porque era assim que ele estava na pasta do Brain.", said.call
    assert_no_match(/\b[abcd]\.md/, log.string)
  ensure
    Rails.logger = previous
    Backup::Source.define_singleton_method(:new, new_source) if new_source
  end

  test "logs what went wrong by its kind, never with a document's name" do
    log = StringIO.new
    previous, Rails.logger = Rails.logger, ActiveSupport::Logger.new(log)
    steps = Backup::Steps.new(acting_as(:owner) { Backup.start_now })
    steps.define_singleton_method(:through) { |_| raise Errno::ENOENT, "/casa/contrato secreto.md" }
    assert_raises(Run::Failure) { steps.database }

    assert_match "Errno::ENOENT", log.string
    assert_no_match(/secreto/, log.string)
  ensure
    Rails.logger = previous
  end

  test "makes one at a time, and not from a folder that takes none" do
    acting_as(:owner) { Backup.start_now }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Backup.start_now } }
    assert_equal I18n.t("backups.refusals.running"), error.message

    acting_as(:owner) { Backup.active_run.cancel }
    acting_as(:owner) { Preference.current.arrange_backup({ "folder" => folder.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }
    folder.path.rmdir
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Backup.start_now } }
    assert_equal I18n.t("backups.refusals.folder_missing"), error.message
    assert_nil Backup.active_run
  end

  test "stops in his words when the disk goes in the middle, and a retry makes the copy" do
    acting_as(:owner) { Preference.current.arrange_backup({ "folder" => folder.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }
    run = acting_as(:owner) { Backup.start_now }
    gone = @workspace.join("desligado")
    folder.path.rename(gone)
    run.execute_now

    assert_predicate run.reload, :failed?
    assert_equal I18n.t("backups.refusals.folder_missing"), run.steps.first.message
    assert_equal run, Backup::Standing.new.failed_run

    gone.rename(folder.path)
    acting_as(:owner) { run.retry }
    run.execute_now
    assert_predicate run.reload, :succeeded?
    assert_nil Backup::Standing.new.failed_run
    assert_equal 1, shelf.copies.size
  end

  test "words what the system refused, and never shows its message" do
    { Errno::ENOSPC => :disk_full, SQLite3::FullException => :disk_full, Errno::EACCES => :folder_read_only, Errno::EROFS => :folder_read_only,
      SQLite3::CorruptException => :database_damaged, SQLite3::BusyException => :database_busy, Errno::EIO => :disk_failed, Errno::ENOENT => :disk_failed }.each do |fault, reason|
      run = acting_as(:owner) { Backup.start_now }
      steps = Backup::Steps.new(run)
      steps.define_singleton_method(:through) { |_| raise fault, "/casa/segredo" }

      error = assert_raises(Run::Failure, fault) { steps.database }
      assert_equal I18n.t("backups.refusals.#{reason}"), error.message, fault
      acting_as(:owner) { run.cancel }
    end
  end

  test "stops when the owner chose another folder meanwhile, and leaves nothing in the old one" do
    choose = ->(path) { acting_as(:owner) { Preference.current.arrange_backup({ "folder" => path.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) } }
    choose.(folder)
    run = acting_as(:owner) { Backup.start_now }
    Backup::Steps.new(run).database
    assert_equal 1, folder.path.children.size
    choose.(@workspace.join("outra").tap(&:mkpath))

    error = assert_raises(Run::Failure) { Backup::Steps.new(run).files }
    assert_equal I18n.t("backups.refusals.folder_changed"), error.message
    assert_empty folder.path.children
  end

  test "keeps as many copies as the owner set, and says how many went" do
    acting_as(:owner) { Preference.current.arrange_backup({ "folder" => nil, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }
    runs = 5.times.map { |n| travel_to(Time.utc(2026, 12, 1 + n, 12)) { acting_as(:owner) { Backup.start_now }.tap(&:execute_now) } }

    assert_equal 4, Backup::Shelf.new.copies.size, runs.map { it.reload.steps.map(&:message) }.inspect
    assert_match "1 cópia antiga saiu.", runs.last.reload.steps.last.message
  end

  test "tells the page which old copies stay and for what, and reads the new one again when the run was taken up after it was made" do
    # The app's own source is a connection of its own, which a test's open transaction hides its rows from.
    own, new_source = source, Backup::Source.method(:new)
    Backup::Source.define_singleton_method(:new) { |**| own }
    add_file "sumiu.md"
    lost = ActiveStorage::Blob.create_before_direct_upload!(filename: "sumiu.md", byte_size: 1, checksum: "x")
    lost.update_columns(id: writing { it.get_first_value("SELECT id FROM active_storage_blobs") })
    acting_as(:owner) { Preference.current.arrange_backup({ "folder" => folder.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }
    copy = ->(at) { Backup::Work.new(folder:, token: SecureRandom.hex(8), why: Backup::ASKED, clock: -> { at }).shelve }
    first = copy.call(30.days.ago)
    stored_path("sumiu.md").delete
    4.times { |day| copy.call((10 - day).days.ago) }

    run = acting_as(:owner) { Backup.start_now }
    run.execute_now
    assert_equal({ first.name => { "documents" => [ ActiveStorage::Blob.find_by!(filename: "sumiu.md").id ], "versions" => [], "packages" => [], "last_call" => [], "read" => true } }, run.reload.arguments["spared"])
    assert_equal [ [ 1, [ "sumiu.md" ] ], [ 0, [] ], true ], Backup::Standing.new.spared.fetch(first.name).then { [ it.documents.deconstruct, it.versions.deconstruct, it.read ] }
    assert_match "Uma cópia antiga ficou além do número, por um documento que não estava inteiro no Brain.", run.steps.find { it.key == "shelve" }.message

    reads = []
    original = Backup::Copy.instance_method(:verify)
    Backup::Copy.define_method(:verify) { reads << File.basename(path); original.bind_call(self) }
    again = Backup::Steps.new(run)
    again.shelve
    assert_includes reads, Backup::Shelf.new.copies.find { it.token == run.arguments["token"] }.name, "taken up"
    fresh = acting_as(:owner) { Backup.start_now }
    reads.clear
    fresh.execute_now
    assert_equal 1, reads.count("copia"), "read as it was made"
    assert_not_includes reads, Backup::Shelf.new.copies.find { it.token == fresh.arguments["token"] }.name
  ensure
    Backup::Copy.define_method(:verify, original) if original
    Backup::Source.define_singleton_method(:new, new_source) if new_source
  end

  test "a taken up run finds its copy made and makes no second one" do
    run = acting_as(:owner) { Backup.start_now }
    steps = Backup::Steps.new(run)
    2.times { Backup::Steps.new(run).shelve }

    assert_equal 1, Backup::Shelf.new.copies.size
    assert_nothing_raised { %i[ database settings manifest check ].each { steps.public_send(it) } }
    assert_equal 1, Backup::Shelf.new.copies.size
  end

  # ADR-0004: what a copy, its list, the history as text and the log may never hold.
  test "carries no master key, no pasted key in the clear, and no token" do
    source
    plain = "sk-#{"valor-colado-" * 3}#{SecureRandom.hex(8)}"
    beside = { "master.key" => SecureRandom.hex(16), ".env" => "CHAVE=#{SecureRandom.hex(12)}", "tokens/claude.txt" => SecureRandom.hex(20) }
    beside.each { |name, text| live_path.dirname.join(name).tap { it.dirname.mkpath }.write(text) }
    locked = acting_as(:owner) { Credential.create!(key: "openrouter", value: plain) }.then { Credential.connection.select_value("SELECT value FROM credentials WHERE id = #{it.id}") }
    now = Time.current.utc.strftime("%Y-%m-%d %H:%M:%S")
    writing { |live| live.execute("INSERT INTO credentials (key, value, created_at, updated_at) VALUES ('openrouter', ?, ?, ?)", [ locked, now, now ]) }
    log = StringIO.new
    previous, Rails.logger = Rails.logger, ActiveSupport::Logger.new(log)

    copy = make_copy

    never = [ plain, *beside.values, Rails.application.secret_key_base ].map(&:b)
    copy.path.find.select(&:file?).each do |file|
      never.each { |text| assert_not file.binread.include?(text), "#{file.basename} holds a secret" }
    end
    never.each { |text| assert_not log.string.b.include?(text) }
    assert_equal [ "openrouter" ], JSON.parse(copy.path.join("configuracao.json").read)["credentials"]
    assert_equal locked, Backup::Source.open(copy.path.join("brain.sqlite3")) { it.get_first_value("SELECT value FROM credentials WHERE key = 'openrouter'") }
    assert_not_includes copy.path.join("manifest.json").read, folder.to_s, "the list says no place on this computer"
  ensure
    Rails.logger = previous
  end

  test "carries the owner's setup as text he can read" do
    source
    writing { |live| live.execute("UPDATE preferences SET theme = 'brain-dark'") if live.get_first_value("SELECT COUNT(*) FROM preferences").positive? }
    setup = JSON.parse(make_copy.path.join("configuracao.json").read)

    assert_equal (Backup::Export::SETTINGS + %w[ credentials ]).sort, setup.keys.sort
    assert_equal Shift.count, setup["shifts"].size
    assert_equal Area.pluck(:slug).sort, setup["areas"].map { it["slug"] }.sort
  end
end
