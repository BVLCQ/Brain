require "test_helper"

# A copy on the disk (Backup::Copy): what its list says is judged before it is believed, as a synced folder may hold anything.
class Backup::CopyTest < ActiveSupport::TestCase
  include BackupWorkspace

  setup do
    source
    add_file("um")
    @asked = Time.current.floor
    @copy = make_copy
  end

  test "says when, why, how big and how many files" do
    assert_predicate @copy, :ok?
    assert_predicate @copy, :own?
    assert_equal Backup::ASKED, @copy.why
    assert_operator @asked..Time.current, :cover?, @copy.moment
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
      "no database" => good.merge("entries" => good["entries"].drop(1)), "a file of no row" => good.merge("entries" => good["entries"][..-2] + [ entry.except("id") ]), "a file with no checksum" => good.merge("entries" => good["entries"][..-2] + [ entry.except("md5") ]),
      "a null byte" => good.merge("entries" => good["entries"] + [ entry.merge("path" => "arquivos/a\0b") ])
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

  test "shows itself through each system's own file manager: selected on a Mac, by its folder on Linux and on Windows" do
    calls = []
    launcher, distro = Original::InFolder.launcher, ENV["WSL_DISTRO_NAME"]
    Original::InFolder.launcher, ENV["WSL_DISTRO_NAME"] = ->(command) { calls << command }, "Debian"

    { "apple_silicon" => [ "open", "-R", @copy.path.to_s ], "intel_mac" => [ "open", "-R", @copy.path.to_s ], "linux" => [ "xdg-open", folder.to_s ],
      "wsl2" => [ "explorer.exe", "\\\\wsl.localhost\\Debian#{folder.to_s.tr("/", "\\")}" ] }.each do |kind, command|
      calls.clear
      @copy.reveal(platform: Brain::Platform.new(kind))
      assert_equal [ command ], calls, kind
      calls.clear
      Brain::Platform.as(kind) { @copy.reveal }
      assert_equal [ command ], calls, kind
    end
  ensure
    Original::InFolder.launcher, ENV["WSL_DISTRO_NAME"] = launcher, distro
  end

  test "takes a file with no bytes on the disk for one in a cloud on a Mac, and nowhere else" do
    away, here, empty = [ [ 10, 0 ], [ 10, 8 ], [ 0, 0 ] ].map { Struct.new(:size, :blocks).new(*it) }

    { "arm64-darwin25" => [ true, false, false ], "x86_64-linux" => [ false, false, false ] }.each do |platform, answers|
      stub_const(Object, :RUBY_PLATFORM, platform) do
        assert_equal answers, [ away, here, empty ].map { @copy.send(:in_the_cloud?, it) }, platform
      end
    end
  end
end
