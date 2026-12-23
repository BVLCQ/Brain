require "test_helper"

# A copy on the disk (Backup::Copy): what its list says is judged before it is believed, as a synced folder may hold anything.
class Backup::CopyTest < ActiveSupport::TestCase
  include BackupWorkspace

  setup do
    source
    add_file("um")
    @copy = make_copy
  end

  test "says when, why, how big and how many files" do
    assert_predicate @copy, :ok?
    assert_predicate @copy, :own?
    assert_equal Backup::ASKED, @copy.why
    assert_in_delta Time.current, @copy.moment, 5
    assert_equal picture(@copy.path).except("manifest.json").keys.sum { @copy.path.join(it).size }, @copy.bytes
    assert_equal 1, @copy.files
  end

  test "believes no list that is not one" do
    good = @copy.manifest
    entry = good["entries"].last
    bad = {
      "nothing" => "", "not JSON" => "{", "a list" => "[]", "another format" => good.merge("format" => 99), "no mark" => good.except("mark"),
      "a word for why" => good.merge("why" => "porque sim"), "no moment" => good.merge("moment" => "ontem"), "an entry that leaves" => good.merge("entries" => good["entries"] + [ entry.merge("path" => "arquivos/../../fora") ]),
      "an absolute entry" => good.merge("entries" => good["entries"] + [ entry.merge("path" => "/etc/hosts") ]), "an entry twice" => good.merge("entries" => good["entries"] * 2),
      "no database" => good.merge("entries" => good["entries"].drop(1)), "a null byte" => good.merge("entries" => good["entries"] + [ entry.merge("path" => "arquivos/a\0b") ])
    }

    bad.each do |what, list|
      @copy.path.join("manifest.json").write(list.is_a?(String) ? list : JSON.generate(list))
      copy = Backup::Copy.new(@copy.path)
      assert_equal "broken", copy.state, what
      assert_not copy.own?, what
      assert_raises(Backup::Refused, what) { copy.verify }
      assert_not copy.untouched?, what
    end
  end

  test "refuses a file more, a file less, one of the same size with other bytes, and a link" do
    file = @copy.path.join("arquivos").find.find(&:file?)
    body = file.binread

    file.binwrite("x" * body.bytesize)
    assert_raises(Backup::Refused) { Backup::Copy.new(@copy.path).verify }
    file.delete
    assert_raises(Backup::Refused) { Backup::Copy.new(@copy.path).verify }
    file.dirname.join("outro-nome").binwrite(body)
    assert_raises(Backup::Refused) { Backup::Copy.new(@copy.path).verify }
    file.dirname.join("outro-nome").delete
    file.make_symlink(@workspace.join("vivo/brain.sqlite3"))
    assert_raises(Backup::Refused) { Backup::Copy.new(@copy.path).verify }
    file.delete
    file.binwrite(body)
    assert Backup::Copy.new(@copy.path).verify
    @copy.path.join("bilhete.txt").write("meu")
    assert_raises(Backup::Refused) { Backup::Copy.new(@copy.path).verify }
  end

  test "refuses a list whose rows are not the database's" do
    file = @copy.path.join("manifest.json")
    list = JSON.parse(file.read)
    file.write(JSON.generate(list.merge("rows" => list["rows"].merge("tasks" => list["rows"]["tasks"] + 1))))

    assert_match "the rows", assert_raises(Backup::Refused) { Backup::Copy.new(@copy.path).verify }.details[:what]
  end

  test "names no document when it does not match" do
    add_file("contrato secreto.md")
    copy = make_copy
    file = copy.path.join("arquivos").find.find { it.basename.to_s == "contrato secreto.md" }
    said = -> { assert_raises(Backup::Refused) { Backup::Copy.new(copy.path).verify }.details[:what] }

    file.binwrite("X" * file.size)
    assert_match(/\Aentry \d+ changed\z/, said.call)
    file.delete
    assert_no_match(/secreto/, said.call)
    file.make_symlink(@copy.path)
    assert_no_match(/secreto/, said.call)
  end

  test "takes the system's own litter for nothing" do
    @copy.path.join(".DS_Store").write("x")
    @copy.path.join("arquivos/._um").write("x")

    assert Backup::Copy.new(@copy.path).verify
    assert_predicate Backup::Copy.new(@copy.path), :untouched?
  end

  test "reads the moment from the name when the list cannot be read, and nothing from a name that is no date" do
    unreadable = folder.path.join("brain-backup-2026-12-20-030000").tap(&:mkpath)
    nonsense = folder.path.join("brain-backup-2026-99-99-999999").tap(&:mkpath)

    assert_equal Current.zone.local(2026, 12, 20, 3), Backup::Copy.new(unreadable).moment
    assert_nil Backup::Copy.new(nonsense).moment
    assert_equal "broken", Backup::Copy.new(nonsense).state
  end

  test "shows itself in its folder through one fixed command" do
    calls = []
    launcher = Original::InFolder.launcher
    Original::InFolder.launcher = ->(command) { calls << command }
    @copy.reveal(platform: Struct.new(:kind).new("apple_silicon"))
    @copy.reveal(platform: Struct.new(:kind).new("linux"))

    assert_equal [ [ "open", "-R", @copy.path.to_s ], [ "xdg-open", folder.to_s ] ], calls
  ensure
    Original::InFolder.launcher = launcher
  end
end
