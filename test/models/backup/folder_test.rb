require "test_helper"

# Where the copies go (Backup::Folder; Brain 2's #235): the folder is judged on the disk, when it is saved and again before
# every step.
class Backup::FolderTest < ActiveSupport::TestCase
  include BackupWorkspace, DiskFixtures

  setup do
    @machine, Health::Checks.machine = Health::Checks.machine, FakeHealthMachine.new
    @data = Health::Checks.machine.data_dir.realpath
  end

  teardown do
    Health::Checks.machine.remove
    Health::Checks.machine = @machine
  end

  test "says a disk that fails is failing while the folder is there, and that the folder is away once it is not" do
    folder = Pathname(File.realpath(Dir.mktmpdir("copias-demo-")))
    just_before(File, :open) { raise Errno::EIO }
    assert_equal :disk_failed, assert_raises(Backup::Refused) { Backup::Folder.new(folder).prepare }.reason

    just_before(File, :open) { folder.rmdir && raise(Errno::EIO) }
    assert_equal :folder_missing, assert_raises(Backup::Refused) { Backup::Folder.new(folder).prepare }.reason
  end

  test "takes a folder that exists and takes a file, by its whole address" do
    chosen = Backup::Folder.choose("  #{folder}  ")

    assert_equal folder.to_s, chosen.to_s
    assert_equal folder.to_s, chosen.stored
    assert_empty folder.path.children, "the file it tried is gone"
  end

  test "is the data folder's own backups when nothing is typed, or that one is" do
    [ nil, "", "  ", @data.join("backups").to_s ].each do |text|
      chosen = Backup::Folder.choose(text)
      assert_predicate chosen, :default?, text.inspect
      assert_nil chosen.stored
      assert_equal @data.join("backups").to_s, chosen.to_s
    end
    assert_equal 0o700, @data.join("backups").stat.mode & 0o777
  end

  test "opens ~ to the home, and refuses any address that is not whole" do
    home, ENV["HOME"] = ENV["HOME"], @workspace.to_s
    folder

    assert_equal folder.to_s, Backup::Folder.choose("~/copias").to_s
    [ "copias", "./copias", "../copias", "~outro/copias", "file:///tmp" ].each { assert_refused :folder_relative, it }
  ensure
    ENV["HOME"] = home
  end

  test "refuses what is missing, a file, one it cannot write in, and an address it cannot show" do
    @workspace.join("arquivo").write("x")
    closed = @workspace.join("fechada").tap { it.mkpath; it.chmod(0o500) }

    assert_refused :folder_missing, @workspace.join("nada").to_s
    assert_refused :folder_not_one, @workspace.join("arquivo").to_s
    assert_refused :folder_read_only, closed.to_s
    assert_refused :folder_invalid, "/tmp/a\u0000b"
    assert_refused :folder_invalid, "/tmp/a\u2028b"
    assert_refused :folder_invalid, "/tmp/a\u0085b"
    assert_refused :folder_invalid, "/#{"a" * 2_000}"
    assert_refused :folder_invalid, "/tmp/\xFF"
  end

  test "follows a shortcut once, when it is saved, and refuses the kept folder once it became one" do
    link = @workspace.join("atalho").tap { it.make_symlink(folder.path) }
    assert_equal folder.to_s, Backup::Folder.choose(link.to_s).to_s

    folder.path.rename(@workspace.join("outra"))
    folder.path.make_symlink(@workspace.join("outra"))

    error = assert_raises(Backup::Refused) { Backup::Folder.new(folder.path).prepare }
    assert_equal :folder_moved, error.reason
    assert_equal I18n.t("backups.refusals.folder_moved"), Backup::Folder.new(folder.path).problem
  end

  test "refuses Brain's own folders, however they are spelled or reached" do
    inside = @data.join("storage/x").tap(&:mkpath)
    link = @workspace.join("para-dentro").tap { it.make_symlink(@data) }
    spellings = [ @data, inside, link, Rails.root, Rails.root.join("app") ]
    spellings << Pathname(@data.to_s.upcase) if File.identical?(@data.to_s.upcase, @data)

    spellings.each { assert_refused :folder_brains, it.to_s }
  end

  test "refuses a default folder that somebody turned into a shortcut" do
    @data.join("backups").make_symlink(folder.path)

    error = assert_raises(Backup::Refused) { Backup::Folder.default.prepare }
    assert_equal :folder_moved, error.reason
  end

  test "knows the folders a cloud service keeps in step" do
    { "/casa/Library/Mobile Documents/com~apple~CloudDocs/Brain" => "iCloud", "/casa/Library/CloudStorage/GoogleDrive-x@y.z/Meu Drive/Brain" => "Google Drive",
      "/casa/Google Drive/Brain" => "Google Drive", "/casa/Dropbox" => "Dropbox", "/casa/OneDrive - Empresa/b" => "OneDrive",
      "/Volumes/GoogleDrive/Brain" => "Google Drive", "/casa/Dropbox (Pessoal)/b" => "Dropbox", "/casa/Box/b" => "Box", "/casa/Box Sync" => "Box",
      "/casa/Library/CloudStorage/Box-Box/b" => "Box", "/casa/Library/CloudStorage/ProtonDrive-x@y.z-folder/b" => "Proton Drive", "/casa/Proton Drive/b" => "Proton Drive",
      "/casa/Nextcloud/b" => "Nextcloud", "/casa/MEGA/b" => "MEGA", "/casa/MEGAsync" => "MEGA", "/Volumes/pCloudDrive/b" => "pCloud", "/casa/pCloud Drive" => "pCloud",
      "/casa/library/cloudstorage/Egnyte-empresa/b" => "Egnyte", "/casa/GOOGLE DRIVE/b" => "Google Drive", "/casa/iCloudDrive/b" => "iCloud",
      "/casa/Boxes/b" => nil, "/casa/omega/b" => nil, "/casa/caixa\xFF/b" => nil, "/casa/Documents/dropboxes" => nil, "/Volumes/Disco/Brain" => nil }.each do |path, service|
      service ? assert_equal(service, Backup::Folder.new(path).synced, path) : assert_nil(Backup::Folder.new(path).synced, path)
    end
  end

  # The one reading Privacidade, Portas and the backup's consent say (ADR-0025 item 12).
  test "says that a folder stays only of Brain's own, where Brain keeps its data, and of one it does not know that nobody can tell" do
    [ Backup::Folder, Export::Folder ].each do |kind|
      [ File.join(Dir.home, "Documents"), File.join(Dir.home, "Desktop/Brain"), File.join(Dir.home, "Sync"), "/Volumes/nas/Brain" ].each do |path|
        assert_equal :unknown, kind.new(path).whereabouts, "#{kind} #{path}"
      end
      assert_equal :synced, kind.new("/casa/Google Drive/Brain").whereabouts
      assert_equal :own, kind.default.whereabouts

      Health::Checks.machine.data_dir_usual = false
      assert_equal :unknown, kind.default.whereabouts, "#{kind}: his data folder is somewhere he chose"
      Health::Checks.machine.data_dir_usual = true
      before, Health::Checks.machine.data_dir = Health::Checks.machine.data_dir, @workspace.join("Dropbox/dados").tap(&:mkpath)
      assert_equal :synced, kind.default.whereabouts, "#{kind}: his data folder is in a synced one"
      Health::Checks.machine.data_dir = before
    end
  end

  test "is told by the consent in the same words, for each folder the copies may go to" do
    says = ->(folder) { Backup::Consent.new(settings: Backup::Settings.new({ "folder" => folder })).lines.map(&:plain) }
    unknown = I18n.t("backups.consent.unrecognized")

    [ File.join(Dir.home, "Documents"), "/Volumes/nas/Brain" ].each { assert_includes says.(it), unknown, it }
    assert_includes says.("/casa/Google Drive/Brain").join, "essa pasta é do Google Drive"
    assert_includes says.(nil), I18n.t("backups.consent.own")
    assert_not_includes says.(nil), unknown
  end

  test "says how much room the disk has, and nothing for a folder that is gone" do
    assert_operator folder.free_bytes, :>, 1.megabyte
    assert_nil Backup::Folder.new(@workspace.join("nada")).free_bytes
  end

  # A network folder that is gone keeps `df` waiting for good (#383), and the copy with it.
  test "waits for the disk's room only so long, and goes on without it" do
    stuck = @workspace.join("bin").tap(&:mkpath)
    stuck.join("df").tap { it.write("#!/bin/sh\nexec sleep 60\n") }.chmod(0o755)
    path, ENV["PATH"] = ENV["PATH"], "#{stuck}:#{ENV["PATH"]}"
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    assert_nil folder.free_bytes
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 25
  ensure
    ENV["PATH"] = path
  end

  test "says the room in the demo too, where no other tool of the computer runs" do
    demo, ENV["BRAIN_DEMO"] = ENV["BRAIN_DEMO"], "1"

    assert_operator folder.free_bytes, :>, 1.megabyte
    assert_not Brain::Launcher::Runner.new.run("ps").ok?
  ensure
    ENV["BRAIN_DEMO"] = demo
  end

  private
    def assert_refused(reason, text)
      error = assert_raises(Backup::Refused, text.inspect) { Backup::Folder.choose(text) }
      assert_equal reason, error.reason, text.inspect
    end
end
