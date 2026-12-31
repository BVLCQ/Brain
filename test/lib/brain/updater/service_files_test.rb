require "test_helper"

# The files that start Brain, brought by an update and taken back when its version fails (spec/08 §5): this version's updater against a
# made-up one of years from now, on macOS and on Linux. What each case ends on is one thing: the version that runs and its file agree, or a
# file that is not Brain's is as it was.
class Brain::Updater::ServiceFilesTest < ActiveSupport::TestCase
  include DiskFixtures

  SYSTEMS = ServiceFilesRig::HOSTS.keys

  teardown { @rigs&.each(&:remove) }

  test "brings the new version's files with it, between the switch and the start, and keeps the old ones" do
    SYSTEMS.each do |system|
      rig = rig(system)
      # An editor has it open: it goes on reading the old one, and the new one is whole in its place.
      open = rig.service_path.open("rb")

      job = rig.apply

      assert_equal [ "succeeded", rig.after, rig.after ], [ job["status"], rig.texts, rig.seen.sole ], rig.logged.join("\n")
      assert_equal rig.before["service"], open.read
      open.close
      assert_match(/Nice/, rig.texts["service"])
      kept = rig.installation.data_dir.join("update/service-#{job["id"]}")
      assert_equal rig.before, rig.paths.keys.to_h { [ it, kept.join("#{it}.old").binread ] }
      assert_equal %w[ environment service ], job.dig("service_files", "changed").keys.sort
      assert_equal [ 0o600 ], rig.paths.values.map { it.stat.mode & 0o777 }.uniq
      assert_empty rig.leftovers
    end
  end

  test "puts the old files back before the old version starts, however the new one failed" do
    SYSTEMS.product(%w[ health boot ]).each do |system, breaks|
      rig = rig(system, breaks:)

      job = rig.apply

      assert_equal [ "rolled_back", rig.before ], [ job["status"], rig.texts ]
      assert_equal [ rig.after, rig.before ], rig.seen
      assert_not rig.new_version?
      assert_empty rig.leftovers
    end
  end

  test "changes no file for a version whose migration fails" do
    rig = rig("macos", breaks: :migration)
    assert_equal [ "failed", "migration" ], rig.apply.values_at("status", "reason")
    assert_equal rig.before, rig.texts
    assert_empty rig.leftovers
  end

  test "takes the files of an older installer as Brain's, and keeps the facts they were written with" do
    SYSTEMS.each do |system|
      rig = rig(system, without: %w[ ExitTimeOut BRAIN_DEMO BRAIN_PREVIEW BRAIN_PREVIEW_HOSTS ])
      assert_equal "succeeded", rig.apply["status"]
      assert_equal rig.after, rig.texts
      assert_match(/PORT=8791/, rig.texts["environment"])
      assert_includes rig.texts["service"], RbConfig.ruby
    end
  end

  test "leaves alone, and notes, a file that is not as Brain writes it, by hand or through a link" do
    own = {
      "by hand" => ->(path) { path.binwrite(path.binread.sub("25", "60").sub("RestartSec=5", "RestartSec=9")) },
      "a link" => ->(path) { path.rename("#{path}.real") && File.symlink("#{path}.real", path) }
    }
    SYSTEMS.product(own.to_a).each do |system, (how, change)|
      rig = rig(system)
      change.call(rig.service_path)
      assert_stays(rig, "other", how)
      assert_equal how == "a link", rig.service_path.symlink?
    end
  end

  # Found out while Brain still runs: met after the switch, each would take the whole update back, at every try.
  test "leaves alone, and notes, a file closed to changes, whatever closes it" do
    SYSTEMS.each do |system|
      rig = rig(system)
      rig.service_path.chmod(0o400)
      assert_stays(rig, "closed", "its mode")

      # As the system answers for an access list, a file of somebody else's in a folder with the sticky bit, chattr +a or +i, a read-only disk.
      [ Errno::EPERM, Errno::EACCES, Errno::EROFS ].each do |error|
        rig = rig(system)
        assert_stays(rig, "closed", error.name, durable: ServiceFilesRig::Closed.new(rig.service_path, error))
      end
    end
  end

  test "leaves alone, and notes, a file locked in the Finder, and one with an access list that lets nobody replace it" do
    skip "a Mac's own locks" unless RUBY_PLATFORM.include?("darwin")
    { [ "/usr/bin/chflags", "uchg" ] => [ "/usr/bin/chflags", "nouchg" ], [ "/bin/chmod", "+a", "everyone deny delete" ] => [ "/bin/chmod", "-N" ] }.each do |lock, unlock|
      rig = rig("macos")
      system(*lock, rig.service_path.to_s, exception: true)
      assert_stays(rig, "closed", lock.join(" "), leftovers: lock.first.end_with?("chmod") ? 1 : 0)
    ensure
      rig.service_path.dirname.children.each { system(*unlock, it.to_s) }
    end
  end

  test "leaves alone, and notes, a file in a folder closed to writing" do
    skip "root writes anywhere" if Process.uid.zero?
    rig = rig("linux")
    rig.service_path.dirname.chmod(0o500)
    assert_stays(rig, "closed", "its folder")
  ensure
    rig&.service_path&.dirname&.chmod(0o700)
  end

  test "notes that it could not tell, for each file there, when service.env is gone or open to others" do
    { "open" => ->(path) { path.chmod(0o644) }, "gone" => ->(path) { path.delete } }.each do |how, change|
      rig = rig("macos")
      change.call(rig.instance.service_env_path)
      texts = rig.texts

      job = rig.apply

      assert_equal [ "succeeded", texts ], [ job["status"], rig.texts ]
      assert_equal how == "open" ? { "service" => "unread", "environment" => "unread" } : { "service" => "unread" }, job.dig("service_files", "left")
    end
  end

  test "never touches the service of another data folder, and makes no file where there was none" do
    SYSTEMS.each do |system|
      rig = rig(system)
      others = rig.service_path.binread.gsub(rig.installation.data_dir.to_s, "/another/data")
      rig.service_path.binwrite(others)
      assert_equal "succeeded", rig.apply["status"]
      assert_equal others, rig.service_path.binread

      bare = rig(system, service: false)
      assert_equal "succeeded", bare.apply["status"]
      assert_not bare.service_path.exist?
      assert_equal bare.after["environment"], bare.texts["environment"]
      assert_equal "environment", bare.job.read.dig("service_files", "starts")
    end
  end

  test "goes on with the file as it is when the new version gives no text this Brain could find itself by" do
    [ nil, "exit 3", "", "print 'x'", "print 'BRAIN_DATA_DIR=/another'", "print 'BRAIN_DATA_DIR=' + 'x' * 300_000", "puts ARGV; exit 1" ].each do |asks|
      rig = rig("linux", asks:)
      job = rig.apply
      assert_equal [ "succeeded", %w[ unsaid ] ], [ job["status"], job.dig("service_files", "left").values.uniq ], asks.inspect
      assert_equal rig.before, rig.texts
    end
  end

  test "notes nothing when the new version writes what this one does" do
    rig = rig("macos", asks: Rails.root.join("bin/service-files").read.sub("../lib", Rails.root.join("lib").to_s).sub("require_relative", "require"))
    assert_equal rig.before, rig.after
    job = rig.apply
    assert_equal "succeeded", job["status"]
    assert_nil job["service_files"]
  end

  test "keeps what he changes while the update runs, on the way there and on the way back" do
    rig = rig("macos")
    just_before(rig.installation.service, :stop) { rig.service_path.write("his") }
    assert_equal [ "succeeded", "other" ], rig.apply.then { [ it["status"], it.dig("service_files", "left", "service") ] }
    assert_equal "his", rig.service_path.read

    back = rig("linux", breaks: :health)
    just_before(back.installation.service, :restart) { back.service_path.write("his") }
    assert_equal "rolled_back", back.apply["status"]
    assert_equal "his", back.service_path.read
    assert_equal back.before["environment"], back.texts["environment"]
    assert_empty rig.leftovers + back.leftovers
  end

  test "refuses the update with Brain still running and nothing changed when the disk is full or failing" do
    SYSTEMS.product([ Errno::ENOSPC, Errno::EDQUOT, Errno::EIO ]).each do |system, error|
      rig = rig(system)

      job = rig.apply(durable: ServiceFilesRig::Full.new(error))

      assert_equal [ "failed", "service_file" ], job.values_at("status", "reason")
      assert_equal [ rig.before, false, [] ], [ rig.texts, rig.new_version?, rig.installation.log ]
      assert_empty rig.leftovers
    end
  end

  test "switches the version back when its file cannot go in, and still owes nothing" do
    rig = rig("macos")
    disk = refusing(rig.service_path, 1..1)
    assert_equal [ "rolled_back", "service_file" ], rig.apply(durable: disk).values_at("status", "reason")
    assert_equal rig.before, rig.texts
    assert_nil rig.job.read.dig("service_files", "owed")
  end

  test "opens the old Brain though its file cannot go back yet, and puts it back at a later start" do
    rig = rig("linux", breaks: :health)
    disk = refusing(rig.service_path, 2..)
    job = rig.apply(durable: disk)
    assert_equal [ "rolled_back", "old" ], [ job["status"], job.dig("service_files", "owed") ]
    assert_equal rig.after["service"], rig.texts["service"]
    assert rig.installation.service.running

    assert_equal :none, rig.start(durable: refusing(rig.service_path)).action
    assert_equal "old", rig.job.read.dig("service_files", "owed")
    assert_equal :none, rig.start.action
    assert_equal [ rig.before, nil, [] ], [ rig.texts, rig.job.read.dig("service_files", "owed"), rig.leftovers ]
  end

  test "writes no owed file under a version installed by hand since" do
    rig = rig("linux", breaks: :health)
    rig.apply(durable: refusing(rig.service_path, 2..))
    current = rig.installation.app_dir.join("current")
    current.delete
    File.symlink("versions/brain-3.0.7", current)

    assert_equal :none, rig.start.action
    assert_equal rig.after["service"], rig.texts["service"]
    assert_nil rig.job.read.dig("service_files", "owed")
  end

  test "a second updater changes nothing while one works" do
    rig = rig("macos")
    second = nil
    just_before(rig.installation.service, :stop) { second = rig.apply(job: rig.open_job, plan: { "changed" => {}, "left" => { "service" => "unsaid" } }) && rig.texts }
    assert_equal "succeeded", rig.apply["status"]
    assert_equal rig.before, second
    assert_equal [ rig.after, {} ], [ rig.texts, rig.job.read.dig("service_files", "left") ]
  end

  # Every flush and rename is a point, counted and not chosen, so a step added later is covered by itself.
  { "a version that holds" => nil, "a version that fails" => :health }.each do |what, breaks|
    test "killed before each step on the disk, #{what}: the next start leaves the version and its files agreeing" do
      sides = SYSTEMS.flat_map do |system|
        (1..).each_with_object([]) do |n, found|
          rig = rig(system, breaks:)
          plan = rig.plan
          killed = rig.in_child { disk_that_kills(n).then { |durable| rig.apply(job: rig.open_job(durable:), durable:, plan:) } }.signaled?
          2.times { rig.start }

          assert_equal rig.new_version? ? rig.after : rig.before, rig.texts, "#{system}, step #{n}: #{rig.job.read.slice("status", "journal")}"
          assert_empty rig.leftovers, "#{system}, step #{n}"
          found << rig.new_version?
          rig.remove
          break found unless killed
        end
      end
      assert_equal [ false, true ], sides.uniq.sort_by(&:to_s), "kills on both sides of the switch"
      assert_operator sides.size, :>, 60
    end
  end

  private
    # The update goes on, that file is as it was, and the other one, still Brain's, is brought.
    def assert_stays(rig, why, how, leftovers: 0, **options)
      mine = rig.service_path.binread
      job = rig.apply(**options)
      assert_equal [ "succeeded", { "service" => why }, %w[ environment ] ], [ job["status"], *job["service_files"].values_at("left", "changed").then { [ it.first, it.last.keys ] } ], how
      assert_equal [ mine, rig.after["environment"] ], [ rig.service_path.binread, rig.texts["environment"] ], how
      assert_equal leftovers, rig.leftovers.size, how
    end

    def rig(...) = ServiceFilesRig.new(...).tap { (@rigs ||= []) << it }

    def refusing(path, tries = (1..)) = ServiceFilesRig::Refusing.new(path, tries)

    def disk_that_kills(n) = RestoreRig::CountingDisk.new(at: ->(count) { Process.kill(:KILL, Process.pid) && sleep if count == n })
end
