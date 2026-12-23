require "test_helper"

# What a save answers has to be true (apps/brain #86): one that fails leaves no original, and the same bytes sent again are
# stored. An original whose file is gone anyway, by hand or from before that held, gets its file back from the same bytes.
class Original::RestorableTest < ActiveSupport::TestCase
  include DiskFixtures

  TEXT = "# Ata da reforma da padaria"

  # Each step a full disk can refuse, on both ways in, for whoever may save.
  {
    capture: ->(who) { Original.capture(io: StringIO.new(TEXT), filename: "ata.md", **who) },
    snapshot: ->(who) { Original.snapshot(key: "slack-obra", content: TEXT, **who) }
  }.each do |way, save|
    { "bytes" => [ IO, :copy_stream ], "place" => [ File, :rename ] }.each do |step, (object, method)|
      %i[ owner agent unattended ].each do |who|
        test "a #{way} by #{who} whose #{step} the disk refuses leaves nothing, and the same bytes again are stored" do
          just_before(object, method) { |*| raise Errno::ENOSPC }
          files = stored_files

          assert_no_difference [ -> { Original.count }, -> { Event.count }, -> { ActiveStorage::Blob.count } ] do
            error = assert_raises(Brain::Error::Validation) { acting_as(who) { save.call(provenance_of(who)) } }
            assert_match "o disco recusou a gravação e nada foi guardado", error.message
          end
          assert_equal files, stored_files

          original = acting_as(who) { save.call(provenance_of(who)) }

          assert original.previously_new_record?
          assert_equal TEXT, original.reload.file.download.chomp
          assert_equal [ true, "text/markdown" ], [ original.file_whole?, original.file.content_type ]
        end
      end
    end
  end

  test "flushes the bytes and their folders before the row commits, and leaves no file when it is rolled back" do
    files = stored_files
    spy = DurableSpy.new

    with_durable(spy) do
      ApplicationRecord.transaction do
        original = capture(TEXT)
        assert_equal [ :file, *[ :dir ] * 4 ], spy.log.map(&:first), "the file, then its folder, its month's, its year's and the root"
        assert_equal stored(original).dirname.to_s, spy.log.second.last
        raise ActiveRecord::Rollback
      end
    end

    assert_equal [ files, 0 ], [ stored_files, Original.where(sha256: Digest::SHA256.hexdigest(TEXT)).count ]
  end

  # A pull that says the same as the key's last one is silence, and silence says Brain has it.
  %i[ agent unattended ].each do |who|
    test "a snapshot by #{who} stores the file again when the key's last pull lost it" do
      original = snapshot("a massa cresceu", as: who)

      [ ->(file) { file.delete }, ->(file) { file.write("a mas") } ].each do |lose|
        lose.call(stored(original))

        assert_no_difference -> { Original.count } do
          assert_equal original, snapshot("a massa cresceu", as: who)
        end
        assert_equal "a massa cresceu\n", stored(original).read
      end
    end
  end

  test "a snapshot that says the same under another header is saved as a pull of its own when the last one lost its file" do
    lost = snapshot("_pull: 08:00\na massa cresceu")
    stored(lost).delete

    saved = snapshot("_pull: 09:00\na massa cresceu")

    assert_not_equal lost, saved
    assert_equal "_pull: 09:00\na massa cresceu\n", stored(saved).read
    assert_equal saved, snapshot("_pull: 10:00\na massa cresceu"), "and the next one is silence again"
  end

  test "stores the file again when the same bytes come for an original whose file is gone" do
    original = original_without_file

    again = capture(TEXT)

    assert_equal original, again
    assert again.file_whole?
    assert_equal TEXT, again.file.download
    assert_equal 1, original.events.count, "the same original, and nothing new to record"
  end

  test "flushes the file it stored again, and the folders that name it" do
    original = original_without_file
    spy = DurableSpy.new

    with_durable(spy) { capture(TEXT) }

    assert_equal [ :file, *[ :dir ] * 4 ], spy.log.map(&:first)
    assert_equal stored(original).dirname.to_s, spy.log.second.last
  end

  test "stores it again over the start of a file that a full disk cut" do
    original = original_without_file
    stored(original).write(TEXT.first(9))

    assert_equal TEXT, capture(TEXT).file.download
    assert_empty Original::Shelf.workroom.glob("*").select(&:file?), "and leaves no draft"
  end

  test "never writes over a file that was changed by hand, and never says it is stored" do
    original = capture(TEXT)
    stored(original).write("# Ata mudada à mão")

    error = assert_raises(Brain::Error::Validation) { capture(TEXT) }

    assert_match "o arquivo dele na pasta do Brain foi mudado à mão", error.message
    assert_equal "# Ata mudada à mão", stored(original).read
  end

  # Two captures of the same bytes at once: the second one's row is refused by the index, and the first one's file is gone.
  test "answers the loser of a race with an original whose file is read, and stored again when it is missing" do
    winner = nil
    just_before(Original, :on_disk) do |*|
      winner = capture(TEXT)
      stored(winner).delete
    end

    loser = capture(TEXT)

    assert_equal winner, loser
    assert_equal TEXT, stored(loser).read
    assert_equal 1, Original.where(sha256: loser.sha256).count
    assert_empty Original::Shelf.workroom.glob("*").select(&:file?)
  end

  test "leaves a whole file as it is" do
    original = capture(TEXT)
    before = stored(original).stat.ino

    assert_equal original, capture(TEXT)
    assert_equal before, stored(original).stat.ino
  end

  private
    def capture(text)
      acting_as(:owner) { Original.capture(io: StringIO.new(text), filename: "ata.md") }
    end

    def snapshot(content, as: :agent)
      acting_as(as) { Original.snapshot(key: "slack-obra", content:, **provenance_of(as)) }
    end

    # What a save left before a capture stored its bytes first, or a file deleted by hand.
    def original_without_file
      capture(TEXT).tap { stored(it).delete }
    end
end
