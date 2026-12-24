require "test_helper"

# The whole life of one moved file (P3-12c), as a table: every state it can be in, and every act that can meet it there.
# Each way a move could lose a file was one pair of this table that nobody had tried. What each pair must answer is here,
# and after every one of them: the owner's file is whole, in one place he can be told of; what the act said is true; and
# undoing what was done brings the file home, with nothing of Brain's beside it.
#
# Here an act meets a live move or undo from inside it, at the step the state names. The dead ones, cut there, are made as
# the cut leaves them; Original::MoveCrashTest cuts the real ones with a SIGKILL, and runs the live ones in threads.
class Original::MoveStatesTest < ActiveSupport::TestCase
  include DropFixtures

  TEXT = "# Nota"
  DAY = Time.at(1_593_608_400, 123_456_789, :nsec)

  # How each state is come to, with `act` run in it.
  STATES = {
    committed: ->(act) { during_move(->(spy) { spy.before_commit = act }) },
    leaving: ->(act) { during_move(->(_) { just_before(File, :delete) { |*| act.call } }) },
    # The move still has its lock, and its word is gone or not yet written when the undo reads it: the holder let its file
    # go before the lock, or has not said its word. Nobody is undoing, and what is answered may not say so.
    word_gone: ->(act) { during_move(->(_) { word_at_read { |path| File.unlink(path) } && act.call }) },
    word_unsaid: ->(act) { during_move(->(_) { word_at_read { |path| File.write(path, "") } && act.call }) },
    stayed: ->(act) { during_move(->(spy) { spy.before_commit = -> { raise Original::Shelf::Disk::Busy } }) && act.call },
    parked: ->(act) { move && put(aside) && act.call },
    gone: ->(act) { move && act.call },
    coming_back: ->(act) { move && during_undo { just_before(Event, :transaction) { |*| act.call } } },
    # Its file is in place, and the undo has the rows still to write: the reason is the first thing they need.
    back_uncommitted: ->(act) { move && during_undo { just_after(File, :link) { |*| just_before(I18n, :t) { |*| act.call } } } },
    draft_left: ->(act) { move && File.write(draft, TEXT.first(3)) && act.call },
    back_draft_left: ->(act) { move && put(@file) && File.link(@file, draft) && act.call },
    back: ->(act) { move && undo && act.call },
    not_returned: ->(act) { move && @file.write("outra coisa") && undo && @file.delete && act.call },
    # The agent does its work on the original while the file is on its way out.
    processed: ->(act) { during_move(->(_) { just_before(File, :delete) { |*| instance_exec(&ACTS[:process]) } }) && act.call },
    disk_out: ->(act) { move && disk_out { act.call } },
    # The same of a stick whose format takes no file back (exFAT, FAT).
    stick_out: ->(act) { on_a_stick { move } && disk_out { act.call } },
    copy_gone: ->(act) { move && copy_gone { act.call } },
    # The file went back, and the undo's rows found no room.
    halfway: ->(act) { move && halfway && act.call }
  }.freeze

  ACTS = {
    # Desfazer, whoever presses it second.
    undo: ->(*) { answer { undo } },
    # Desfazer on the undo itself: the original waits in the inbox again, and the file stays where the undo left it.
    redo: ->(*) { answer { undo(@original.events.find_by!(action: "original_discarded")) } },
    discard: ->(*) { answer { acting_as(:owner) { Original.find(@original.id).discard(reason: "ruído") } } },
    reclassify: ->(*) { answer { acting_as(:owner) { Original.find(@original.id).reclassify(kind: "meetings") } } },
    process: ->(*) { answer { process } },
    copy: ->(*) { dropped(@file) },
    move: ->(*) { dropped(@file, move: true) },
    move_folder: ->(*) { dropped(@folder, move: true) },
    fix: ->(*) { answer { acting_as(:owner) { Health::Fix[:moves].run(Health::Checks.machine) } } },
    # Saúde calls nothing that is under way a leftover.
    check: ->(*) { Health::Checks.moves.level }
  }.freeze

  # What each act answers in each state. A pair that is not here cannot happen: `redo` needs an undo that ended, and while
  # an undo's transaction is open nobody else writes a row.
  TABLE = {
    undo: { committed: :still_leaving, leaving: :still_leaving, stayed: :done, parked: :done, gone: :done,
      coming_back: :coming_back, back_uncommitted: :coming_back, draft_left: :done, back_draft_left: :done,
      back: :already_undone, not_returned: :already_undone, processed: :processed_since, disk_out: :disk_away,
      copy_gone: :done, stick_out: :stick_away, halfway: :done, word_gone: :still_leaving, word_unsaid: :still_leaving },
    redo: { back: :done, not_returned: :done },
    discard: { committed: :done, leaving: :done, stayed: :done, parked: :done, gone: :done, coming_back: :done,
      draft_left: :done, back_draft_left: :done, back: :refused, not_returned: :refused, processed: :refused,
      disk_out: :done, copy_gone: :done, stick_out: :done, halfway: :done },
    reclassify: { committed: :done, leaving: :done, stayed: :done, parked: :done, gone: :done, coming_back: :done,
      draft_left: :done, back_draft_left: :done, back: :done, not_returned: :done, processed: :done, disk_out: :done,
      copy_gone: :done, stick_out: :done, halfway: :done },
    process: { committed: :done, leaving: :done, stayed: :done, parked: :done, gone: :done, coming_back: :done,
      draft_left: :done, back_draft_left: :done, back: :refused, not_returned: :refused, processed: :refused,
      disk_out: :done, copy_gone: :done, stick_out: :done, halfway: :done },
    copy: { committed: "duplicates", leaving: "missing", stayed: "duplicates", parked: "missing", gone: "missing",
      coming_back: "missing", draft_left: "missing", back_draft_left: "duplicates", back: "discarded",
      not_returned: "missing", processed: "missing", disk_out: "missing", copy_gone: "missing", stick_out: "missing", halfway: "duplicates" },
    move: { committed: "duplicates", leaving: "missing", stayed: "duplicates", parked: "missing", gone: "missing",
      coming_back: "missing", draft_left: "missing", back_draft_left: "duplicates", back: "discarded",
      not_returned: "missing", processed: "missing", disk_out: "missing", copy_gone: "missing", stick_out: "missing", halfway: "duplicates" },
    move_folder: { committed: "duplicates", leaving: "withheld", stayed: "duplicates", parked: "withheld", gone: nil,
      coming_back: "withheld", draft_left: "withheld", back_draft_left: "duplicates withheld", back: "discarded",
      not_returned: nil, processed: nil, disk_out: "missing", copy_gone: nil, stick_out: "missing", halfway: "duplicates" },
    fix: { committed: :nothing, leaving: :nothing, stayed: :nothing, parked: :done, gone: :nothing, coming_back: :nothing,
      draft_left: :done, back_draft_left: :done, back: :nothing, not_returned: :nothing, processed: :nothing,
      disk_out: :nothing, copy_gone: :nothing, stick_out: :nothing, halfway: :nothing },
    check: { committed: "ok", leaving: "ok", stayed: "ok", parked: "aviso", gone: "ok", coming_back: "ok",
      back_uncommitted: "ok", draft_left: "aviso", back_draft_left: "aviso", back: "ok", not_returned: "ok",
      processed: "ok", disk_out: "ok", copy_gone: "ok", stick_out: "ok", halfway: "ok" }
  }.freeze

  setup do
    @folder = drop_folder.join("contratos").tap(&:mkpath)
    @file = drop_file(@folder.join("nota.md"), TEXT, mode: 0o640)
    File.utime(DAY, DAY, @file)
  end

  TABLE.each do |act, states|
    states.each do |state, expected|
      test "#{act} while #{state}: #{expected || "nothing to take"}" do
        said = :never
        instance_exec(-> { said = instance_exec(&ACTS.fetch(act)) }, &STATES.fetch(state))

        said.nil? ? assert_nil(expected) : assert_equal(expected, said)
        assert_empty Seam::HOOKS, "the act met the state"
        assert_whole_somewhere
        assert_true_to_its_word
        assert_comes_home
      end
    end
  end

  # The acts that never read a lock's word cannot meet the two states made of it (nor, like any act but the undo, an
  # undo whose rows are still to be written): they meet the move as in its committed state. Saúde's check meets that one.
  WORDLESS = %i[ discard reclassify process copy move move_folder fix ].freeze

  test "has every act in every state, or a reason it cannot happen" do
    never = { undo: [], redo: STATES.keys - %i[ back not_returned ], check: %i[ word_gone word_unsaid ] }
    WORDLESS.each { |act| never[act] = %i[ word_gone word_unsaid back_uncommitted ] }

    TABLE.each { |act, states| assert_equal STATES.keys.sort, (states.keys + never.fetch(act, [ :back_uncommitted ])).sort, act }
    assert_equal ACTS.keys, TABLE.keys
  end

  private
    def move
      during_move(->(_) { })
    end

    # The move, whose hook is set once its rows are written, so nothing before them trips it.
    def during_move(hook)
      with_durable(DurableSpy.new) do |spy|
        acting_as(:owner) do
          dropping = Original::Drop.new(paths: [ @file.to_s ], move: true).tap(&:stage)
          ApplicationRecord.transaction do
            dropping.record
            @original = dropping.captured.sole.original
            instance_exec(spy, &hook)
          end
          @left_behind = dropping.left_behind
        end
      end
      true
    end

    # The undo the act comes into. The act may be a change it cannot write over, and then it is refused.
    def during_undo
      yield
      undo
    rescue Event::Undoable::Refused => refusal
      @undo_refused = refusal.key
    end

    def undo(event = captured)
      acting_as(:owner) { Event.undo_together([ Event.find(event.id) ]) }
    end

    def captured
      @original.events.find_by!(action: "original_captured")
    end

    def process
      acting_as(:agent) do
        original = Original.find(@original.id)
        original.write_artifact(kind: "documento", title: "Resumo da nota", prov: "observado", source: original.code)
        original.process(prov: "observado", source: original.code)
      end
    end

    # The stick is pulled out while `act` runs: its folders are gone, and the place is on the computer's own disk.
    def disk_out
      stick = @folder.dirname.join("na-gaveta")
      File.rename(@folder, stick)
      with_another_disk_in_the_place { yield }
    ensure
      File.rename(stick, @folder)
    end

    # The lock's file changes between the undo finding the lock taken and reading its word. The hook stays until a read of
    # that one file comes, so the test knows the act met the state, and it touches no other read. It says true whatever
    # Seam answered: on a method hooked before, in the same process, that is nil, and the act must run all the same.
    def word_at_read(&change)
      hook = ->(path, *) {
        if path.to_s.include?(Original::MoveLock::FOLDER) then change.call(path) else Seam.on(File, :read, &hook) end
      }
      Seam.on(File, :read, &hook)
      true
    end

    def halfway
      just_after(File, :link) { |*| just_before(I18n, :t) { |*| raise SQLite3::FullException } }
      assert_raises(Event::Undoable::Halfway) { undo }
    end

    # Brain's own copy goes missing while `act` runs, and is put back where its row says (Saúde's fix for a missing file).
    def copy_gone
      kept = drop_folder.join("copia").tap { FileUtils.cp(stored(@original), it) }
      stored(@original).delete
      yield
    ensure
      FileUtils.cp(kept, stored(@original.reload))
    end

    def answer
      yield ? :done : :nothing
    rescue Event::Undoable::Refused => refusal
      refusal.key
    rescue Brain::Error::Validation
      :refused
    end

    # The lists a drop answered, or what it brought, which here is never anything.
    def dropped(path, move: false)
      result = drop(path, move:)
      assert_empty result.captured
      result.lists.keys.join(" ").presence
    end

    def mark = captured.particulars.dig("moved", "mark")
    def aside = @folder.join("saindo-para-o-brain-#{mark}")
    def draft = @folder.join("voltando-do-brain-#{mark}")

    def put(path)
      drop_file(path, TEXT, mode: 0o640)
      File.utime(DAY, DAY, path)
    end

    def assert_whole_somewhere
      assert Original.find(@original.id).file_whole?, "Brain's copy is whole"
      [ @file, aside ].select(&:exist?).each { assert_equal TEXT, it.read }
    end

    # The last undo that stands, if it says the file went back, is why the file is there; and a move that says the file
    # left, or stayed, is right too.
    def assert_true_to_its_word
      undone = @original.events.where(action: "original_discarded").order(:id).last
      assert @file.exist?, "the undo said the file went back" if undone && undone.particulars["moved_back"]
      assert @file.exist?, "the move said the file stayed" if @left_behind.any? && !@original.reload.discarded?
    end

    # Whatever happened, the owner undoes it: Saúde's fix first, as a person would, then each change, the newest first.
    # A stick here is this very disk, which has another name while the test says so, and does take its file back.
    def assert_comes_home
      captured.particulars.dig("moved", "one_way") ? on_a_stick { come_home } : come_home
    end

    def come_home
      instance_exec(&ACTS[:fix])
      refused = @original.events.where("json_extract(particulars, '$.move_back_refused') IS NOT NULL").find { Event.standing?(it.id) }
      20.times do
        change = @original.events.where(undoes_event_id: nil).order(id: :desc).find(&:undoable?)
        change ||= refused if refused && Event.standing?(refused.id)
        break unless change
        undo(change)
      end

      assert_equal [ [ @file ], TEXT, 0o640, DAY ], [ @folder.children, @file.read, @file.stat.mode & 0o777, @file.mtime ]
      assert @original.reload.discarded?
      assert_equal "ok", Health::Checks.moves.level
      assert_empty Original::Shelf.workroom.join(Original::MoveLock::FOLDER).glob("*"), "and no lock is left"
    end
end
