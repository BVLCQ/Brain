require "test_helper"

# What a cut move leaves in the owner's folder, and Saúde's fix for it (P3-12c): his file gets its name back, Brain's
# unfinished draft goes, and nothing else in the folder is ever touched.
class Original::MoveLeftoverTest < ActiveSupport::TestCase
  include DropFixtures

  setup do
    @file = drop_file(drop_folder.join("nota.md"), "# Nota")
    @event = captured_event(drop(@file, move: true))
    @mark = @event.particulars.dig("moved", "mark")
  end

  test "has nothing to say of a move that ended, nor of files that only look like Brain's" do
    drop_file(beside("saindo-para-o-brain-0123456789abcdef"))
    drop_file(beside("voltando-do-brain-0123456789abcdef"))

    assert_equal [ "ok", nil ], [ Health::Checks.moves.level, Health::Checks.moves.repair ]
    assert_nil fix
    assert_equal 2, @file.dirname.children.size
  end

  test "names a file left on its way out, without its folder, and gives it its name back" do
    aside = drop_file(beside("saindo-para-o-brain-#{@mark}"), "# Nota")

    finding = Health::Checks.moves
    assert_equal [ "aviso", "moves" ], [ finding.level, finding.repair.check ]
    assert_match "nota.md (agora #{aside.basename}; a cópia é #{@event.code})", finding.cause
    assert_no_match @file.dirname.to_s, finding.cause

    assert_equal [ @event.code ], fix.particulars["originals"]
    assert_equal [ [ @file ], "# Nota" ], [ @file.dirname.children, @file.read ]
  end

  test "never gives the name back over another file, says so, and keeps both" do
    aside = drop_file(beside("saindo-para-o-brain-#{@mark}"), "# Nota")
    @file.write("outra nota")

    error = assert_raises(Brain::Error::Validation) { fix }

    assert_match "Nada mudou", error.message
    assert_equal [ "outra nota", "# Nota" ], [ @file.read, aside.read ]
  end

  test "takes away Brain's own unfinished draft, and never one that is not the start of the file" do
    draft = drop_file(beside("voltando-do-brain-#{@mark}"), "# No")
    assert_equal "aviso", Health::Checks.moves.level
    fix
    assert_not draft.exist?

    draft.write("# Outra coisa")
    assert_raises(Brain::Error::Validation) { fix }
    assert draft.exist?

    draft.delete
    File.symlink(drop_file(beside("alvo.md"), "# No"), draft)
    assert_raises(Brain::Error::Validation) { fix }
    assert_equal "# No", beside("alvo.md").read
  end

  test "settles nothing that an act took between the look and the fix" do
    draft = @file.dirname.join(Original::Return.name_of(@mark)).tap { it.write(@event.eventable.file.download.first(2)) }
    found = Original::MoveLeftover.all.sole
    lock = Original::MoveLock.take(@mark)

    assert_not found.settle
    assert draft.exist?
  ensure
    lock&.release
  end

  test "says nothing of one that an act settled before the second look, which is under the lock" do
    aside = drop_file(beside("saindo-para-o-brain-#{@mark}"), "# Nota")
    just_before(Original::MoveLock, :take) { |*| aside.delete }

    assert_equal "ok", Health::Checks.moves.level
  end

  test "is named all the same when Brain's own corner takes no lock" do
    drop_file(beside("saindo-para-o-brain-#{@mark}"), "# Nota")
    just_before(Original::MoveLock, :take) { |*| raise Errno::EACCES }

    assert_match "1 arquivo seu, que está inteiro", Health::Checks.moves.cause
  end

  test "asks him to rename a file whose disk gives Brain no safe way, and offers no fix that would only refuse" do
    drop_file(beside("saindo-para-o-brain-#{@mark}"), "# Nota")

    on_a_stick do
      finding = Health::Checks.moves
      assert_match "nota.md (agora saindo-para-o-brain-#{@mark}; a cópia é #{@event.code})", finding.cause
      assert_match "renomeie o arquivo você, na pasta", finding.cause
      assert_no_match "O conserto", finding.cause
      assert_equal [ "aviso", nil ], [ finding.level, finding.repair ]

      drop_file(beside("voltando-do-brain-#{@mark}"), "# No")
      both = Health::Checks.moves
      assert_match(/renomeie o arquivo você, na pasta\. .*O conserto apaga o rascunho/, both.cause)
      assert_equal "moves", both.repair.check
    end
  end

  test "leaves the draft of an undo that is under way" do
    draft = drop_file(beside("voltando-do-brain-#{@mark}"), "# No")
    lock = Original::MoveLock.take(@mark)

    assert_equal "ok", Health::Checks.moves.level
    assert_nil fix
    assert draft.exist?

    lock.release
    fix
    assert_not draft.exist?
  ensure
    lock&.release
  end

  # A kill between the link and the delete of a name given back.
  test "takes the private name away when the file already has its own name back" do
    aside = drop_file(beside("saindo-para-o-brain-#{@mark}"), "# Nota")
    File.link(aside, @file)

    assert_equal "aviso", Health::Checks.moves.level
    fix

    assert_equal [ [ @file ], "# Nota", "ok" ], [ @file.dirname.children, @file.read, Health::Checks.moves.level ]
  end

  test "says of a draft that it is a draft, and of a file that it is whole, each with what the fix does to it" do
    drop_file(beside("voltando-do-brain-#{@mark}"), "# No")
    draft = Health::Checks.moves

    assert_match "deixou 1 rascunho dele", draft.cause
    assert_match "O conserto apaga o rascunho", draft.cause
    assert_match @event.code, draft.cause
    assert_no_match(/inteiro|devolve o nome/, draft.cause)
    assert_no_match(/incompleto/, draft.cause, "after a cut between the link and the delete it is whole, and the file is back")

    drop_file(beside("saindo-para-o-brain-#{@mark}"), "# Nota")
    both = Health::Checks.moves
    assert_match "1 arquivo seu, que está inteiro", both.cause
    assert_match "deixou 1 rascunho dele", both.cause
  end

  test "is the owner's fix: an agent alone is asked, an unattended run refused" do
    drop_file(beside("saindo-para-o-brain-#{@mark}"), "# Nota")

    assert_raises(Brain::Error::GateRequired) { fix(as: :agent) }
    assert_raises(Brain::Error::ForbiddenPresence) { fix(as: :unattended) }
    assert_not @file.exist?
  end

  private
    def beside(name)
      @file.dirname.join(name)
    end

    def fix(as: :owner)
      acting_as(as) { Health::Fix[:moves].run(Health::Checks.machine) }
    end
end
