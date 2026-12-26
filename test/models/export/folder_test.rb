require "test_helper"

# Where the exports go (P6-03 part c; ADR-0029 items 5 and 8): his choice alone, and never a folder that is not only his.
class Export::FolderTest < ActiveSupport::TestCase
  include DiskFixtures, ExportFixtures

  test "takes a folder of his, one a cloud service syncs too, and nothing for Brain's own" do
    assert_equal chosen_folder.to_s, Export::Folder.choose(" #{chosen_folder} ").stored
    assert_nil Export::Folder.choose("").stored
    assert_nil Export::Folder.choose(Export::Folder.default_path.to_s).stored
    assert_empty chosen_folder.children

    cloud = chosen_folder.join("Library/CloudStorage/GoogleDrive-demo/Exportações").tap(&:mkpath)
    at_home(chosen_folder) { assert_equal "Google Drive", Export::Folder.choose(cloud.to_s).synced }
  end

  test "refuses Brain's folders, the system's, his settings, his whole home and a repository" do
    data = Health::Checks.machine.data_dir.join("originais").tap(&:mkpath)
    code = Pathname(File.realpath(clone_folder("forno-site-demo"))).join("docs").tap(&:mkpath)
    [ ".ssh", "Library/Preferences", "Library/CloudStorage" ].each { chosen_folder.join(it).mkpath }

    at_home(chosen_folder) do
      { data => :folder_brains, "/" => :folder_systems, "/usr" => :folder_systems, chosen_folder => :folder_systems,
        "~" => :folder_systems, "~/.ssh" => :folder_systems, "~/Library/Preferences" => :folder_systems, "~/Library/CloudStorage" => :folder_systems,
        code => :folder_repository, "notas" => :folder_relative, "/nada-demo" => :folder_missing }.each do |path, reason|
        assert_refused(reason) { Export::Folder.choose(path.to_s) }
      end
    end
  end

  test "refuses a shortcut to a folder whose name is no text" do
    unreadable = "#{chosen_folder}/\xFF"
    begin
      Dir.mkdir(unreadable)
    rescue Errno::EILSEQ
      skip "this disk keeps no such name"
    end
    File.symlink(unreadable, chosen_folder.join("atalho"))
    assert_refused(:folder_invalid) { Export::Folder.choose(chosen_folder.join("atalho").to_s) }
  end

  test "refuses a disk with no hard links, and clears a proof a kill left" do
    just_before(File, :link) { raise Errno::ENOTSUP }
    assert_refused(:no_links) { Export::Folder.choose(chosen_folder.to_s) }
    assert_empty chosen_folder.children

    old, new, his = %w[ .brain-export-teste-0a1b2c3d .brain-export-teste-0a1b2c3e .brain-export-teste-minha ].map { |name| chosen_folder.join(name).tap { it.write("ok") } }
    [ old, his ].each { File.utime(1.day.ago.to_time, 1.day.ago.to_time, it) }
    Export::Folder.choose(chosen_folder.to_s)
    assert_equal [ new, his ].sort, chosen_folder.children.sort
  end

  test "is changed by him in person alone, with its undo, and refused where it turned into a shortcut since" do
    %i[ agent relay unattended ].each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { Preference.current.change_export_folder(chosen_folder.to_s) } }
    end
    acting_as(:owner) { 2.times { Preference.current.change_export_folder(chosen_folder.to_s) } }
    event = Event.where(action: "preference_export_folder_changed").sole
    export("Um", as: :relay)
    assert_equal 3, chosen_folder.children.size
    assert_no_match chosen_folder.to_s, ApplicationController.helpers.activity_fields(event).to_json + ApplicationController.helpers.activity_fields(exported(Export.last)).to_json

    assert_raises(Brain::Error::ForbiddenPresence) { undo(event, as: :relay) }
    away = chosen_folder.sub_ext(".outra")
    chosen_folder.rename(away)
    chosen_folder.make_symlink(away)
    assert_refused(:folder_moved) { export("Dois") }
    undo(event)
    assert_nil Export::Defaults.current.folder
    assert_equal "feito", export("Dois").status
    assert_nil Export.last.previous, "in another folder it replaces nothing"
  ensure
    chosen_folder.delete if chosen_folder.symlink?
    away&.rmtree if away&.exist?
  end

  test "keeps only what it knows, beside the backup's settings" do
    preference = acting_as(:owner) { Preference.current.tap { it.change_export_folder("") && it.save! } }
    [ "x", { "folder" => "notas" }, { "kinds" => { "goal" => { "local" => "sim" } } }, { "outro" => 1 } ].each do |bag|
      assert_not preference.tap { it.export_defaults = { "exports" => bag } }.valid?, bag.inspect
    end
    assert preference.tap { it.export_defaults = { "exports" => { "folder" => "/x", "kinds" => { "goal" => { "local" => true } } } } }.valid?
  end

  private
    def at_home(home)
      before, ENV["HOME"] = ENV["HOME"], home.to_s
      yield
    ensure
      ENV["HOME"] = before
    end
end
