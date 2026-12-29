require "test_helper"

# A copy being made (Backup::Work, spec/06 §6; issue #89's rule): one moment of the database, exactly the files its rows
# name, read back before it takes its name, and nothing left behind by a cut.
class Backup::WorkTest < ActiveSupport::TestCase
  include BackupWorkspace

  test "makes a whole copy: the database, its files, the history and the setup, each on the list with its size and sha256" do
    source
    add_file("um")
    add_file("dois", "\x00\xFF".b * 700_000)
    writing { |live| 3.times { |n| add_event(live, "copia_#{n}") } }

    copy = make_copy

    assert_match Backup::Copy::NAME, copy.name
    assert_equal [ copy.name ], folder.path.children(false).map(&:to_s)
    list = JSON.parse(copy.path.join("manifest.json").read)
    on_disk = picture(copy.path).except("manifest.json")
    assert_equal on_disk, list["entries"].to_h { [ it["path"], it["sha256"] ] }
    rows = Backup::Source.open(copy.path.join("brain.sqlite3")) { it.execute("SELECT id, key FROM active_storage_blobs").to_h }
    assert_equal rows.transform_values { "arquivos/#{source.relative_path_of("key" => it, "service_name" => "test")}" },
      list["entries"].select { it["path"].start_with?("arquivos/") }.to_h { [ it["id"], it["path"] ] }, "each file with the row it is of"
    assert_equal on_disk.keys.to_h { [ it, copy.path.join(it).size ] }, list["entries"].to_h { [ it["path"], it["size"] ] }
    assert_equal 5, on_disk.size
    assert_equal "\x00\xFF".b * 700_000, copy.path.join("arquivos").find.select(&:file?).map(&:binread).max_by(&:bytesize)
    assert_equal live_count("events"), copy.path.join("historico.jsonl").readlines.size
    assert_equal live_count("events"), list["rows"]["events"]
    assert_equal 0o600, copy.path.join("brain.sqlite3").stat.mode & 0o777
    assert_equal 0o700, copy.path.stat.mode & 0o777
  end

  test "takes one moment of the database while another connection writes" do
    source
    pairs = Queue.new
    stop = false
    writing { |live| live.execute("CREATE TABLE pares (id INTEGER PRIMARY KEY, lado TEXT)") }
    writer = Thread.new do
      Backup::Source.open(live_path, readonly: false) do |live|
        until stop
          live.transaction do
            live.execute("INSERT INTO pares (lado) VALUES ('a')")
            add_event(live)
            live.execute("INSERT INTO pares (lado) VALUES ('b')")
          end
          pairs << 1
        end
      end
    end
    sleep 0.01 until pairs.size > 20

    committed = live_count("events")
    copy = make_copy
    after = live_count("events")
    stop = true
    writer.join

    copied = Backup::Copy.history(copy.path.join("brain.sqlite3"))["count"]
    assert_operator copied, :>=, committed, "what was committed before the copy, still in the -wal, is in it"
    assert_operator copied, :<=, after
    assert_operator after, :>, committed, "the writer went on meanwhile"
    sides = Backup::Source.open(copy.path.join("brain.sqlite3")) { it.execute("SELECT lado, COUNT(*) FROM pares GROUP BY lado").to_h }
    assert_equal sides["a"], sides["b"], "no transaction is cut in half"
  end

  test "leaves out a file added after the moment, with its row" do
    source
    add_file("antes")
    copy = with_step_after("database") { add_file("depois") }

    assert_equal %w[ antes ], names_in(copy)
    assert_equal %w[ antes ], keys_in(copy)
    assert_equal 0, copy.incomplete
  end

  test "takes the database again when a file it names left meanwhile, so no row is without its file" do
    source
    add_file("fica")
    add_file("sai")
    copy = with_step_after("database") do
      writing { it.execute("DELETE FROM active_storage_blobs WHERE key = 'sai'") }
      stored_path("sai").delete
    end

    assert_equal %w[ fica ], names_in(copy)
    assert_equal %w[ fica ], keys_in(copy)
    assert_equal 0, copy.incomplete
  end

  test "takes the moved file from its new place, with the row that names it" do
    source
    add_file("velho", "o mesmo documento")
    copy = with_step_after("database") do
      stored_path("novo").dirname.mkpath
      stored_path("velho").rename(stored_path("novo"))
      writing { it.execute("UPDATE active_storage_blobs SET key = 'novo' WHERE key = 'velho'") }
    end

    assert_equal %w[ novo ], keys_in(copy)
    assert_equal 0, copy.incomplete
  end

  test "names a file already missing, and one changed by hand, and still makes the copy" do
    source
    add_file("inteiro")
    add_file("sumiu", nil)
    add_file("mudado", "outro conteúdo", size: 3)
    copy = make_copy

    list = JSON.parse(copy.path.join("manifest.json").read)
    assert_equal [ %w[ sumiu ], %w[ mudado ] ], list.values_at("missing", "changed")
    assert_equal 2, copy.incomplete
    assert_equal %w[ inteiro mudado ], names_in(copy).sort
  end

  # He may take an old version of a note away by hand: no document of his points at it, and its undo refuses in words (P3-16c).
  test "says nothing of a note's version before that he deleted, and still says a document is missing" do
    source
    [ "antes", "agora", "depois", "perdida" ].each { |key| add_file(key, (key if key.in?(%w[ agora depois ]))) }
    assert_equal 4, source.documents.size
    add_edit("antes", "agora")
    add_edit("depois", "perdida")

    copy = make_copy
    list = JSON.parse(copy.path.join("manifest.json").read)
    assert_equal [ %w[ perdida ], [], %w[ antes ] ], list.values_at("missing", "changed", "let_go")
    assert_equal 1, copy.incomplete
    assert_equal %w[ agora depois ], names_in(copy).sort

    stored_path("depois").write("mudada à mão")
    copy = make_copy(at: 1.minute.from_now)
    assert_equal 1, copy.incomplete, "an old version changed by hand is no document changed"
    assert_equal "mudada à mão", stored_in(copy, "depois").read, "it goes in the copy all the same"
    assert_equal %w[ agora perdida ], source.documents.map { it["key"] }.sort
  end

  # On a disk that ignores case the second folder is the first one, and the disk names it as the first was named.
  test "makes the copy when two folders' names differ only by case, or by how an accent is written" do
    source
    add_file("2026/12/Meetings/ata.md")
    add_file("2026/12/meetings/pauta.md")
    add_file("2026/12/Reuni\u00E3o/um.md")
    add_file("2026/12/Reunia\u0303o/dois.md")

    copy = make_copy

    assert_equal 0, copy.incomplete
    assert_equal %w[ ata.md dois.md pauta.md um.md ], names_in(copy).sort
    assert_predicate copy, :untouched?
  end

  test "never copies what a link in a file's place points at" do
    source
    outside = @workspace.join("fora.txt").tap { it.write("não é do Brain") }
    add_file("vizinho")
    { "elo" => outside, "elo-de-dentro" => stored_path("vizinho") }.each do |key, target|
      add_file(key, nil)
      stored_path(key).dirname.mkpath
      stored_path(key).make_symlink(target)
    end

    copy = make_copy

    assert_equal 2, copy.incomplete
    assert_equal %w[ vizinho ], names_in(copy)
  end

  test "takes the database again at most three times" do
    source
    3.times { add_file("sai-#{it}") }
    snapshots = 0
    base = source
    leaving = Object.new
    leaving.define_singleton_method(:bytes) { base.bytes }
    leaving.define_singleton_method(:path_of) { |_| nil }
    leaving.define_singleton_method(:names?) { |_| false }
    leaving.define_singleton_method(:now) { |_| nil }
    leaving.define_singleton_method(:relative_path_of) { |blob| base.relative_path_of(blob) }
    leaving.define_singleton_method(:snapshot) { |target| base.snapshot(target).tap { snapshots += 1 } }

    copy = Backup::Work.new(folder:, token: "cd" * 8, why: Backup::ASKED, source: leaving).shelve

    assert_equal Backup::Work::SNAPSHOTS, snapshots
    assert_equal 3, copy.incomplete
  end

  # A document that changes folder is moved on the disk and then in its row, again and again while the copy runs.
  test "never leaves out a file Brain still has, however often it moves" do
    source
    add_file("anda", "o documento")
    add_file("fica")
    copy = Backup::Work.new(folder:, token: "cd" * 8, why: Backup::ASKED, source: restless("anda", moves: 9)).shelve

    assert_equal 0, copy.incomplete
    kept = Backup::Source.open(copy.path.join("brain.sqlite3")) { it.execute("SELECT key FROM active_storage_blobs ORDER BY id").flatten }
    assert_equal kept.map { File.basename(it) }.sort, names_in(copy).sort, "under the names its own rows have"
    assert_includes copy.path.join("arquivos").find.select(&:file?).map(&:read), "o documento"
  end

  test "makes no copy rather than one without a file that never stops moving" do
    source
    add_file("anda", "o documento")
    error = assert_raises(Backup::Refused) { Backup::Work.new(folder:, token: "cd" * 8, why: Backup::ASKED, source: restless("anda", moves: 10_000)).shelve }

    assert_equal :files_moving, error.reason
    assert_empty folder.path.children
  end

  test "waits for the bytes of a document added a moment ago" do
    source
    add_file("chegando", nil, created_at: Time.current)
    writing { |live| live.execute("UPDATE active_storage_blobs SET byte_size = 5, checksum = ?", [ Digest::MD5.base64digest("bytes") ]) }
    going = work
    test = self
    waits = []
    # They come at the third wait, one more than any lost file gets.
    Backup::Work.patience = [ 0, 0 ]
    going.define_singleton_method(:sleep) { |seconds| test.stored_path("chegando").tap { it.dirname.mkpath }.binwrite("bytes") if (waits << seconds).size == 3 }

    assert_equal 0, going.shelve.incomplete
  end

  test "waits once for all the files that are not there, however many, and says each one" do
    source
    writing { |live| 40.times { add_file("sumiu-#{it}", nil, database: live) } }
    add_file("fica")
    stored_path("fica").write("mudou")
    going, waits = work, []
    going.define_singleton_method(:sleep) { |seconds| waits << seconds }

    copy = going.shelve
    assert_equal [ 41, 2 ], [ copy.incomplete, waits.size ]
    assert_equal [ 40, %w[ fica ] ], copy.manifest.values_at("missing", "changed").then { |missing, changed| [ missing.size, changed ] }
  end

  test "reads the copy again when another process checked it, and only then" do
    source
    add_file("um")
    checks = 0
    original = Backup::Copy.instance_method(:verify)
    Backup::Copy.define_method(:verify) { checks += 1; original.bind_call(self) }
    work(token: "0e" * 8).shelve
    assert_equal 1, checks, "once, when one process does it all"

    before = work(token: "0f" * 8)
    before.through(:check)
    File.truncate(before.place.join("brain.sqlite3"), 4096)
    Backup::Work.instance_variable_set(:@here, [ Process.pid, "outro" ])
    assert_raises(Backup::Refused) { work(token: "0f" * 8).shelve }
    assert_equal 1, shelf.copies.size
    assert_equal 1, folder.path.children.size
  ensure
    Backup::Copy.define_method(:verify, original)
  end

  test "keeps names with accents and odd spaces readable, and each event on one line" do
    source
    add_file("receita-é-\u{1F35E}")
    writing { |live| add_event(live, "linha\u2028outra\u2029e\u0085fim") }

    copy = make_copy

    assert_equal 0, copy.incomplete
    text = copy.path.join("historico.jsonl").read(encoding: "UTF-8")
    assert_no_match(/[\u0085\u2028\u2029]/, text)
    assert_equal "linha\u2028outra\u2029e\u0085fim", JSON.parse(text.lines.last)["action"]
  end

  # Every point where a kill can land: before a stage's work is recorded, right after, in the middle of a file, and on both
  # sides of the rename that makes the copy.
  KILLS = Backup::Work::STAGES.flat_map { [ "before:#{it}", "after:#{it}" ] } + %w[ middle:file before:rename after:rename ]

  KILLS.each do |point|
    test "a kill at #{point} leaves only whole copies, the older one untouched, and the work can go on" do
      source
      add_file("um")
      add_file("dois")
      older = make_copy(at: 8.days.ago)
      before = picture

      kill_at(point)

      assert_equal before, picture.slice(*before.keys), "the older copy is byte for byte as it was"
      shelf.copies.each(&:verify)
      assert_equal (point == "after:rename" ? 2 : 1), shelf.copies.size

      copy = work(token: "ef" * 8).shelve
      copy.verify
      assert_equal 2, shelf.copies.size
      Backup::Shelf.new(folder).sweep
      assert_equal [ copy.name, older.name ].sort, folder.path.children(false).map(&:to_s).sort
    end
  end

  test "a full disk or a refused write at any stage gives the room back and leaves the older copies" do
    source
    add_file("um")
    make_copy(at: 8.days.ago)
    before = picture

    Backup::Work::STAGES.each do |stage|
      [ Errno::ENOSPC, Errno::EACCES, SQLite3::FullException ].each do |fault|
        broken = work(token: "0a" * 8)
        broken.define_singleton_method(stage) { super() && raise(fault) }

        assert_raises(fault) { broken.shelve }
        assert_equal before, picture, "#{fault} at #{stage}"
        assert_equal 1, folder.path.children.size
      end
    end
  end

  test "throws away a copy whose bytes changed on the disk before it was read back" do
    source
    add_file("um")
    writing { add_event(it) }
    %w[ brain.sqlite3 historico.jsonl configuracao.json arquivos ].each do |name|
      broken = work(token: "0b" * 8)
      broken.through(:manifest)
      file = broken.place.join(name).then { it.directory? ? it.find.find(&:file?) : it }
      flip_a_bit(file)

      assert_raises(Backup::Refused, name) { broken.shelve }
      assert_empty folder.path.children, name
    end
  end

  test "refuses a damaged live database and a disk with no room, before anything takes a name" do
    source
    damaged = source.dup
    damaged.define_singleton_method(:snapshot) { |target| super(target).tap { File.binwrite(target, "\xAA".b * 4096, 4096 * 2) } }
    assert_raises(Backup::Refused, SQLite3::Exception) { Backup::Work.new(folder:, token: "0c" * 8, why: Backup::ASKED, source: damaged).shelve }

    full = Backup::Folder.new(folder.path)
    full.define_singleton_method(:free_bytes) { 10 }
    error = assert_raises(Backup::Refused) { Backup::Work.new(folder: full, token: "0d" * 8, why: Backup::ASKED, source:).shelve }

    assert_equal :no_room, error.reason
    assert_empty folder.path.children
  end

  test "flushes everything to the disk before the list is written, and renames once" do
    source
    order = []
    disk = FaultyDisk.new
    disk.before_tree = ->(path) { order << [ :flush, Pathname(path).join("manifest.json").exist? ] }
    disk.after_rename = ->(_, to) { order << [ :rename, File.basename(to) ] if File.basename(to).start_with?("brain-backup") || File.basename(to) == "manifest.json" }

    copy = work(durable: disk).shelve

    assert_equal [ [ :flush, false ], [ :rename, "manifest.json" ], [ :rename, copy.name ] ], order
  end

  test "gives two copies of the same second names of their own" do
    at = Time.current
    first, second = make_copy(at:), make_copy(at:)

    assert_equal "#{first.name}-2", second.name
    assert_equal 2, shelf.copies.size
  end

  test "takes no name that is not a run's token" do
    [ nil, "", "../fora", "ab", "ab/../cd12" ].each { |token| assert_raises(ArgumentError, token.inspect) { work(token:) } }
  end

  private
    def live_count(table) = Backup::Source.open(live_path) { it.get_first_value("SELECT COUNT(*) FROM #{table}") }

    def flip_a_bit(file)
      bytes = file.binread
      bytes.setbyte(bytes.bytesize / 2, bytes.getbyte(bytes.bytesize / 2).to_i.succ % 256)
      file.binwrite(bytes)
    end

    # A whole copy, with the block run once right after a stage.
    def with_step_after(stage)
      going = work
      going.through(stage)
      yield
      going.shelve
    end

    def stored_in(copy, key) = copy.path.join("arquivos", source.relative_path_of("key" => key, "service_name" => "test"))

    def names_in(copy) = copy.path.join("arquivos").then { it.exist? ? it.find.select(&:file?).map { |file| file.basename.to_s } : [] }

    def keys_in(copy)
      Backup::Source.open(copy.path.join("brain.sqlite3")) { it.execute("SELECT key FROM active_storage_blobs ORDER BY id").flatten }
    end

    # The live store, where a file goes to another folder at each look for it, up to `moves` times.
    def restless(key, moves:)
      test, base, places = self, source, [ key ]
      Backup::Source.new(database: live_path, services: { "test" => store }).tap do |moving|
        moving.define_singleton_method(:path_of) do |blob|
          if places.include?(blob["key"]) && places.size <= moves
            places << "#{key}-#{places.size}"
            test.stored_path(places.last).dirname.mkpath
            test.stored_path(places[-2]).rename(test.stored_path(places.last))
            test.writing { it.execute("UPDATE active_storage_blobs SET key = ? WHERE key = ?", places.last(2).reverse) }
          end
          base.path_of(blob)
        end
      end
    end

    # The same copy made by another process, which is killed with SIGKILL at the point.
    def kill_at(point)
      moment, name = point.split(":")
      pid = fork do
        die = -> { Process.kill(:KILL, Process.pid); sleep }
        disk = FaultyDisk.new
        disk.before_rename = ->(_, to) { die.call if point == "before:rename" && File.basename(to).start_with?("brain-backup") }
        disk.after_rename = ->(_, to) { die.call if point == "after:rename" && File.basename(to).start_with?("brain-backup") }
        going = work(token: "ef" * 8, durable: disk)
        going.define_singleton_method(:record) do |stage, result|
          die.call if moment == "before" && stage == name
          super(stage, result)
          die.call if moment == "after" && stage == name
        end
        going.define_singleton_method(:write_copy) { |from, to| File.write(to, "met"); die.call } if point == "middle:file"
        going.shelve
      ensure
        Process.exit!(9)
      end
      _, status = Process.wait2(pid)
      assert_equal 9, status.termsig, "the process was killed at #{point}, and not at its end"
    end
end
