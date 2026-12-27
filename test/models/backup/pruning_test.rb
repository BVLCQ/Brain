require "test_helper"

# Which old copies go (Backup::Pruning): a copy goes only when every document in it that Brain should still have is whole in
# Brain today, or in a copy that stays and that was read back just now. Of one that is not whole today, that is said of the
# document as it came in and of the last version any copy has of it.
class Backup::PruningTest < ActiveSupport::TestCase
  include BackupWorkspace

  setup { source }

  # Weeks of a life: documents come, are lost, edited, repaired and deleted by the owner; copies are damaged, emptied and
  # taken away by a cloud; the owner changes his number; another Brain keeps its copies in the same folder. After each prune
  # nothing Brain should have is gone from the last place that had it. More seeds: BRAIN_PRUNING_SEEDS=200.
  test "never deletes the last place of a document Brain should have, and keeps exactly his number when nothing is missing, over generated weeks" do
    spared_some = nothing_missing = edits_at_stake = 0

    ENV.fetch("BRAIN_PRUNING_SEEDS", 6).to_i.times do |seed|
      life = Life.new(self, Random.new(seed))
      14.times do |week|
        life.week
        at = "seed #{seed}, week #{week}: #{life.told}"
        latest = make_copy(at: (300 - week).days.ago)
        before, had = life.places, life.versions
        pruned = shelf.prune(keep: life.keep, latest:, latest_read: true)
        after = life.places

        # The last version of each document not whole today: in the newest copy that has it, and in the newest that reads back.
        life.missing.each_key do |key|
          holders = life.order(before.keys).select { had.dig(it, key) }
          readable = (holders - life.away).first
          assert holders.empty? || life.versions.any? { |_, held| held[key] == had[holders.first][key] }, "the last version of #{key} is gone. #{at}"
          assert readable.nil? || life.versions.except(*life.away).any? { |_, held| held[key] == had[readable][key] }, "the last version of #{key} is only in a copy nobody can read. #{at}"
          edits_at_stake += 1 if readable && had[readable][key] != life.wanted[key] && had[latest.name][key].nil?
        end

        life.wanted.each do |key, bytes|
          places = before.select { |_, held| held.include?(bytes) }.keys
          assert places.empty? || after.any? { |_, held| held.include?(bytes) }, "#{key} is gone. #{at}"
          read = places - life.away
          assert read.empty? || (after.keys - life.away).any? { after[it].include?(bytes) }, "#{key} is only in a copy nobody can read. #{at}"
        end

        numbered = life.order(before.keys).first(life.keep)
        assert_empty numbered - after.keys, "one of the newest left. #{at}"
        assert_empty life.others - folder.path.children(false).map(&:to_s), "another Brain's left. #{at}"
        if life.missing.empty?
          nothing_missing += 1
          assert_empty pruned.spared, at
          assert_equal numbered.sort, (after.keys - (life.harmed - numbered)).sort, at
        end
        spared_some += 1 if pruned.spared.any?
      end
      life.end
    end

    assert_operator spared_some, :>, 0
    assert_operator nothing_missing, :>, 0
    assert_operator edits_at_stake, :>, 0
  end

  test "keeps the older copy when the newer one that also had the document is damaged, emptied or away" do
    { "damaged" => ->(copy) { stored_in(copy, "um").binwrite("X" * 14) }, "emptied" => ->(copy) { FileUtils.rm_rf(copy.path.join("arquivos")) },
      "another file of it damaged" => ->(copy) { copy.path.join("historico.jsonl").write("x") } }.each do |what, harm|
      restart
      add_file "um"
      older, newer = make_copy(at: 9.days.ago), make_copy(at: 8.days.ago)
      harm.call(newer)
      stored_path("um").delete
      latest = nil
      5.times { |day| shelf.prune(keep: 4, latest: latest = make_copy(at: (7 - day).days.ago)) }

      assert_path_exists stored_in(older, "um"), what
      assert_equal [ older.name ], shelf.prune(keep: 4, latest:).spared.select(&:read).map { it.copy.name }, what
    end
  end

  test "keeps what was lost after another was lost for good or edited by hand, and lets it go when it is repaired or he deletes it" do
    add_file "editado"
    stored_path("editado").write("à mão")
    add_file "dois"
    first = 6.times.map { |day| make_copy(at: (20 - day).days.ago).tap { shelf.prune(keep: 4, latest: it) } }.last
    stored_path("dois").delete
    latest = 6.times.map { |day| make_copy(at: (10 - day).days.ago).tap { shelf.prune(keep: 4, latest: it) } }.last

    spared = shelf.prune(keep: 4, latest:).spared.sole
    assert_equal [ first.name, 5 ], [ spared.copy.name, shelf.copies.size ]
    id = writing { it.get_first_value("SELECT id FROM active_storage_blobs WHERE key = 'dois'") }
    assert_equal [ id ], spared.documents

    # Whole in Brain again, though in no copy that stays.
    stored_path("dois").binwrite("conteúdo de dois")
    assert_empty Backup::Pruning.new([ latest, *shelf.own.reject { it.name == latest.name } ], keep: 4, source:).call.second
    [ "outra coisa", "conteúdo de sete" ].each do |edited|
      stored_path("dois").write(edited)
      assert_equal 1, Backup::Pruning.new([ latest, *shelf.own.reject { it.name == latest.name } ], keep: 4, source:).call.second.size, "edited to #{edited}"
    end
    writing { it.execute("DELETE FROM active_storage_blobs WHERE key = 'dois'") }
    assert_equal 1, shelf.prune(keep: 4, latest:).removed
  end

  test "keeps the last version he edited by hand once the document is lost, beside the one that came in, until it is whole again" do
    add_file "um"
    came_in = make_copy(at: 40.days.ago)
    [ "primeira edição", "última edição" ].each_with_index do |text, edit|
      stored_path("um").write(text)
      4.times { |day| shelf.prune(keep: 4, latest: make_copy(at: (30 - 5 * edit - day).days.ago)) }
    end
    stored_path("um").delete
    result = latest = nil
    10.times { |day| result = shelf.prune(keep: 4, latest: latest = make_copy(at: (12 - day).days.ago)) }

    texts = shelf.copies.filter_map { |copy| stored_in(copy, "um").then { it.read if it.file? } }
    assert_equal [ "conteúdo de um", "última edição" ], texts.sort
    id = writing { it.get_first_value("SELECT id FROM active_storage_blobs") }
    assert_equal [ [ [], [ id ] ], [ [ id ], [] ] ], result.spared.map { [ it.documents, it.versions ] }
    assert_equal came_in.name, result.spared.last.copy.name

    # Under another key, it is still the same document.
    writing { it.execute("UPDATE active_storage_blobs SET key = 'outra/um'") }
    assert_equal 2, shelf.prune(keep: 4, latest:).spared.size
    stored_path("outra/um").tap { it.dirname.mkpath }.binwrite("conteúdo de um")
    assert_equal [ 2, [] ], shelf.prune(keep: 4, latest:).then { [ it.removed, it.spared ] }
  end

  test "the newest copy with the last version he edited is no proof of it once damaged: the one before stays" do
    add_file "um"
    make_copy(at: 40.days.ago)
    stored_path("um").write("editado à mão")
    before, newest = make_copy(at: 39.days.ago), make_copy(at: 38.days.ago)
    stored_path("um").delete
    5.times { |day| make_copy(at: (30 - day).days.ago) }
    stored_in(newest, "um").binwrite("X" * stored_in(newest, "um").size)

    result = shelf.prune(keep: 4, latest: make_copy(at: 1.day.ago))
    assert_equal [ [ newest.name, false ], [ before.name, true ] ], result.spared.first(2).map { [ it.copy.name, it.read ] }
    assert_equal "editado à mão", stored_in(before, "um").read
  end

  test "a version still in Brain, or in the copy just made, holds no older one back" do
    add_file "um"
    make_copy(at: 40.days.ago)
    stored_path("um").write("editado")
    latest = 6.times.map { |day| make_copy(at: (30 - day).days.ago) }.last

    assert_equal [ [ [ 1 ], [] ] ], shelf.prune(keep: 1, latest:).spared.map { [ it.documents.map { 1 }, it.versions ] }
    assert_equal 2, shelf.copies.size
  end

  test "keeps the last version of a document that no copy has as it came in" do
    add_file "um"
    stored_path("um").write("editado antes da primeira cópia")
    2.times { |day| make_copy(at: (30 - day).days.ago) }
    stored_path("um").delete
    latest = 4.times.map { |day| make_copy(at: (10 - day).days.ago) }.last

    result = shelf.prune(keep: 4, latest:)
    assert_equal [ 1, [ [ [], 1, true ] ] ], [ result.removed, result.spared.map { [ it.documents, it.versions.size, it.read ] } ]
    assert_equal "editado antes da primeira cópia", stored_in(result.spared.sole.copy, "um").read
  end

  test "a copy whose list goes away between the look and the read does not read back, and is not deleted" do
    add_file "um"
    copies = 6.times.map { |day| make_copy(at: (30 - day).days.ago) }
    stored_path("um").delete
    latest = make_copy(at: 1.day.ago)
    own = shelf.own
    own.each { it.has?({ "checksum" => "x", "byte_size" => 1, "path" => "x", "id" => 1 }) }
    copies.drop(3).each { it.path.join("manifest.json").delete }

    leaving, spared = Backup::Pruning.new([ latest, *own.reject { it.name == latest.name } ], keep: 4, source:).call
    assert_equal [ copies.third.name, true ], spared.map { [ it.copy.name, it.read ] }.last
    assert_equal copies.first(2).map(&:name).reverse, leaving.map(&:name)
    assert_not Backup::Copy.new(copies.last.path).bytes_away?
  end

  # After a restore the ids start again from the copy's, so row 7 there may be another document than row 7 here.
  test "a copy newer than the restored Brain stays, answers for a document by its bytes, and never for its last version by the row" do
    add_file "um"
    make_copy(at: 40.days.ago)
    stored_path("um").write("editado à mão")
    edited = make_copy(at: 39.days.ago)
    other = make_copy(at: 38.days.ago)
    stored_path("um").delete
    latest = 5.times.map { |day| make_copy(at: (30 - day).days.ago) }.last

    judge = ->(held) { Backup::Pruning.new([ latest, *shelf.own.reject { it.name == latest.name } ], keep: 4, source:, held:).call.then { |leaving, spared| [ leaving.map(&:name), spared.map { it.copy.name } ] } }
    leaving, spared = judge.call([])
    assert_includes leaving, edited.name
    assert_includes spared, other.name, "alone, the newer one has the last version"
    leaving, spared = judge.call([ other.name ])
    assert_includes spared, edited.name, "held, it is another history's, so ours stays too"
    assert_not_includes leaving + spared, other.name

    # One among his own number is of the other history all the same.
    add_file "dois"
    beside = make_copy(at: 2.days.ago)
    stored_path("dois").delete
    now = make_copy(at: 1.day.ago)
    assert_empty Backup::Pruning.new([ now, beside ], keep: 1, source:, held: [ beside.name ]).call.flatten
  end

  test "keeps one copy for each document, the newest that has it, and follows a document that changed folder" do
    copies = %w[ a b c ].each_with_index.map do |key, day|
      add_file key
      make_copy(at: (30 - day).days.ago).tap { stored_path(key).delete }
    end
    writing { it.execute("UPDATE active_storage_blobs SET key = 'outra/a' WHERE key = 'a'") }
    latest = 5.times.map { |day| make_copy(at: (10 - day).days.ago) }.last

    result = shelf.prune(keep: 4, latest:)
    assert_equal copies.map(&:name).reverse, result.spared.map { it.copy.name }
    assert_equal [ 1, true ], [ result.removed, result.spared.all?(&:read) ]
  end

  test "lets the older ones go while one of the newest has the document and reads back" do
    add_file "um"
    2.times { |day| make_copy(at: (30 - day).days.ago) }
    newer = make_copy(at: 20.days.ago)
    stored_path("um").delete
    latest = 3.times.map { |day| make_copy(at: (10 - day).days.ago) }.last

    assert_equal [ 2, [] ], shelf.prune(keep: 4, latest:).then { [ it.removed, it.spared ] }
    assert_includes shelf.copies.map(&:name), newer.name
  end

  test "does not count a copy whose files a cloud took away as read, and says so" do
    add_file "um"
    copies = 2.times.map { |day| make_copy(at: (30 - day).days.ago) }
    stored_path("um").delete
    latest = 4.times.map { |day| make_copy(at: (10 - day).days.ago) }.last
    in_a_cloud(copies.last.name) do
      result = shelf.prune(keep: 4, latest:)
      assert_equal [ [ copies.last.name, false ], [ copies.first.name, true ] ], result.spared.map { [ it.copy.name, it.read ] }
    end
    assert_equal [ 1, [ copies.last.name ] ], shelf.prune(keep: 4, latest:).then { [ it.removed, it.spared.map { |one| one.copy.name } ] }
  end

  test "reads no other copy while the one just made has everything, and reads that one itself unless whoever made it did" do
    add_file "um"
    copies = 6.times.map { |day| make_copy(at: (30 - day).days.ago) }
    { true => 0, false => 1 }.each do |latest_read, reads|
      read = []
      copies.each { |copy| copy.define_singleton_method(:verify) { read << name; super() } }
      Backup::Pruning.new(copies.reverse, keep: 4, source:, latest_read:).call
      assert_equal reads, read.size
    end

    # Damaged after it was made, by the time another run takes it up: what it says it has proves nothing.
    stored_in(copies.last, "um").binwrite("X" * 14)
    stored_path("um").delete
    copies.third.path.join("historico.jsonl").write("x")
    [ copies.fourth, copies.fifth ].each { FileUtils.rm_rf(it.path.join("arquivos")) }
    assert_equal [ copies.second.name ], Backup::Pruning.new(shelf.own, keep: 4, source:).call.second.map { it.copy.name }
  end

  test "a document with no checksum is known by its place" do
    add_file "um"
    writing { it.execute("UPDATE active_storage_blobs SET checksum = NULL") }
    first = make_copy(at: 30.days.ago)
    stored_path("um").delete
    latest = 4.times.map { |day| make_copy(at: (10 - day).days.ago) }.last

    assert_equal [ first.name ], shelf.prune(keep: 4, latest:).spared.map { it.copy.name }
  end

  private
    def stored_in(copy, key) = copy.path.join("arquivos", source.relative_path_of("key" => key, "service_name" => "test"))

    def restart
      FileUtils.rm_rf(folder.path.children)
      writing { it.execute("DELETE FROM active_storage_blobs") }
    end

    # macOS leaves the names and sizes of these copies' files and takes the bytes away.
    def in_a_cloud(*names)
      original = Backup::Copy.instance_method(:bytes_away?)
      Backup::Copy.define_method(:bytes_away?) { names.include?(name) || original.bind_call(self) }
      yield
    ensure
      Backup::Copy.define_method(:bytes_away?, original)
    end

    # What happens to a Brain and to its folder of copies, week after week, by chance.
    class Life
      attr_reader :keep, :harmed, :away, :others, :told

      def initialize(test, random)
        @test, @random, @keep, @documents, @harmed, @away, @others, @told, @number = test, random, 4, {}, [], [], [], [], 0
        @original = Backup::Copy.instance_method(:bytes_away?)
        original, away = @original, @away
        Backup::Copy.define_method(:bytes_away?) { away.include?(name) || original.bind_call(self) }
        test.send(:restart)
        2.times { add }
        # In every life he edits one document by hand early on, and loses it some weeks later: where in between is chance.
        @week, @edited, @lost = 0, random.rand(0..2), random.rand(3..6)
      end

      def end = Backup::Copy.define_method(:bytes_away?, @original)

      def week
        write("doc-1", "à mão, de propósito") && @told << :edit_one if @week == @edited && @documents.key?("doc-1")
        FileUtils.rm_f(@test.stored_path("doc-1")) && @told << :lose_one if @week == @lost
        @week += 1
        @random.rand(0..2).times { %i[ add add lose lose edit edit edit_and_lose repair repair_all delete damage empty evict number another ].sample(random: @random).then { @told << it; send(it) } }
      end

      # What Brain should have, by key; and what of it is not whole in Brain now.
      def wanted = @documents
      def missing = @documents.reject { |key, bytes| @test.stored_path(key).then { it.file? && it.binread == bytes.b } }

      # What each copy of this Brain's really holds, read with no help from the code under test: none of a harmed one, which
      # is no copy to go back to.
      def places
        names.to_h do |name|
          files = @test.folder.path.join(name, "arquivos")
          [ name, @harmed.include?(name) || !files.exist? ? [] : files.find.select(&:file?).map { it.binread.force_encoding("UTF-8") } ]
        end
      end

      # The version of each document each copy has, by the document's place; none in a harmed copy, as in `places`.
      def versions
        names.to_h do |name|
          files = @documents.keys.to_h { [ it, @test.folder.path.join(name, "arquivos", @test.source.relative_path_of("key" => it, "service_name" => "test")) ] }
          [ name, @harmed.include?(name) ? {} : files.select { |_, file| file.file? }.transform_values { it.binread.force_encoding("UTF-8") } ]
        end
      end

      def order(names) = names.sort.reverse

      private
        def names = @test.folder.path.children(false).map(&:to_s).grep(/\Abrain-backup-/).sort - @others
        def any(from) = from.to_a.sample(random: @random)

        def add
          @number += 1
          @test.add_file("doc-#{@number}")
          @documents["doc-#{@number}"] = "conteúdo de doc-#{@number}"
        end

        def lose = any(@documents.keys)&.then { FileUtils.rm_f(@test.stored_path(it)) }
        def edit = any(@documents.keys)&.then { |key| write(key, "à mão #{@random.rand(100)}") }
        # By hand, seen by some copies and then lost.
        def edit_and_lose = @documents.keys.select { |key| missing.key?(key) && @test.stored_path(key).file? }.then { any(it) }&.then { FileUtils.rm_f(@test.stored_path(it)) }
        def repair = any(missing.keys)&.then { write(it, @documents[it]) }
        def repair_all = missing.each { |key, bytes| write(key, bytes) }
        def write(key, bytes) = @test.stored_path(key).tap { it.dirname.mkpath }.binwrite(bytes)

        def delete
          any(@documents.keys)&.then do |key|
            @test.writing { it.execute("DELETE FROM active_storage_blobs WHERE key = ?", [ key ]) }
            FileUtils.rm_f(@test.stored_path(key))
            @documents.delete(key)
          end
        end

        def damage
          any(names - @harmed - @away)&.then do |name|
            any(@test.folder.path.join(name).find.select { it.file? && it.size.positive? && it.basename.to_s != "manifest.json" }.sort)&.then { it.binwrite("X" * it.size) }
            @harmed << name
          end
        end

        def empty
          any(names - @harmed - @away)&.then do |name|
            files = @test.folder.path.join(name, "arquivos")
            @harmed << name if files.exist? && files.find.any?(&:file?)
            FileUtils.rm_rf(files)
          end
        end

        def evict = any(names - @harmed - @away)&.then { @away << it }
        def number = @keep = any([ 4, 8, 12, 1, 2 ])

        def another
          any(names - @harmed - @away)&.then do |name|
            copy = @test.folder.path.join("brain-backup-2030-01-01-0000#{format("%02d", @others.size)}")
            FileUtils.cp_r(@test.folder.path.join(name), copy)
            list = JSON.parse(copy.join("manifest.json").read)
            copy.join("manifest.json").write(JSON.generate(list.merge("mark" => "f" * 32)))
            @others << copy.basename.to_s
          end
        end
    end
end
