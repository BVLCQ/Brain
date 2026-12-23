require "test_helper"

# A restore's switch killed with SIGKILL before every flush and every rename it makes, then Brain's next start: always one
# whole Brain, today's or the restored one, never the databases of one with the files of the other, and the job says which
# (spec/06 §6). The points are counted, not chosen, so a step added later is covered by itself.
class Brain::Updater::Restore::KillTest < ActiveSupport::TestCase
  # [ what is switched, whose Brain is live before, whose after ]
  WAYS = { "the restore" => %w[ today copy ], "the way back" => %w[ copy today ] }.freeze

  WAYS.each do |way, (before, after)|
    { "that holds" => "", "whose Brain never answers" => "boot" }.each do |how, marks|
      test "#{way} #{how}: killed before each step on the disk, the next start has one whole Brain and says which" do
        outcomes = each_point do |n|
          rig = rig_for(way, marks:)
          killed = kill_at(n, rig)
          [ rig, killed, *settle(rig, before:, after:, at: n) ]
        end

        assert_operator outcomes.size, :>, 25, "every flush and rename was a point"
        assert_equal [ before, after ].sort, outcomes.uniq.sort, "kills on both sides of the switch"
      end
    end
  end

  test "a start killed on its own way back, before each step on the disk, is finished by the next one" do
    WAYS.each do |way, (before, after)|
      { "between the databases and the files" => "storage_swapped", "with everything moved" => nil }.each do |where, journal|
        points = each_point do |n|
          rig = rig_for(way)
          # Dead right after the databases moved; or with both moved and the journal not saying so yet.
          stop_after(rig, journal)
          killed = rig.in_child { rig.start(durable: disk_that_kills(n)) }.signaled?
          [ rig, killed, *settle(rig, before:, after:, at: "#{way}, #{where}, #{n}") ]
        end
        assert_equal [ before ], points.uniq
        assert_operator points.size, :>, 5
      end
    end
  end

  test "what the owner wrote on the restored Brain, when only the program died, is never moved aside by a later start" do
    rig = RestoreRig.new.prepare
    stop_after(rig, "started")
    SQLite3::Database.new(rig.data.join("storage/primary.sqlite3").to_s) { it.execute("INSERT INTO rows VALUES ('days later')") }

    3.times { assert_equal :forward, rig.start(boot: "another").action }

    assert_equal "copy|days later", rig.installation.database
    assert_equal rig.whole("today"), rig.brain(rig.kept)
  ensure
    rig&.remove
  end

  test "refuses with nothing moved when a folder is gone, and keeps refusing" do
    rig = RestoreRig.new.prepare
    stop_after(rig, "storage_swapped")
    FileUtils.rm_rf(rig.kept)
    FileUtils.rm_rf(rig.data.join("storage"))

    2.times { assert_equal :refused, rig.start.action }
    assert_equal [ "failed", "incomplete", "refused" ], rig.job.read.values_at("status", "rollback", "journal")
    assert rig.data.join("files").directory?
  ensure
    rig&.remove
  end

  test "stands only on folders the renames left so: a journal that says finished over anything else is refused, with nothing moved" do
    rig = RestoreRig.new.prepare
    stop_after(rig, "started")
    # The files put back by somebody's hand: today's files under the restored databases.
    File.rename(rig.data.join("files"), rig.staging.join("files"))
    File.rename(rig.kept.join("files"), rig.data.join("files"))

    assert_equal :refused, rig.start.action
    assert_equal "mismatch", rig.job.read["refused"]
    assert_equal "copy", rig.installation.database
    assert_equal "today", rig.installation.database(dir: rig.kept.join("storage"))
  ensure
    rig&.remove
  end

  test "a Brain that starts in the middle of the switch waits, and opens nothing" do
    rig = RestoreRig.new.prepare
    seen = []
    disk = RestoreRig::CountingDisk.new(at: ->(_) { seen << rig.start.action })

    rig.switch(durable: disk)

    assert_equal [ :waiting ], seen.uniq
    assert_equal rig.whole("copy"), rig.brain
  ensure
    rig&.remove
  end

  private
    # Runs the block with 1, 2, 3… until nothing is killed, so every point is tried; answers each point's outcome.
    def each_point
      (1..).each_with_object([]) do |n, outcomes|
        rig, killed, outcome = yield n
        outcomes << outcome
        break outcomes unless killed
      ensure
        rig&.remove
      end
    end

    def rig_for(way, marks: "")
      rig = RestoreRig.new.prepare
      if way == "the way back"
        rig.switch
        rig.prepare("today", files_from: rig.kept.basename.to_s)
      end
      rig.installation.app_dir.join("current/.marks").write(marks)
      rig
    end

    def disk_that_kills(n) = RestoreRig::CountingDisk.new(at: ->(count) { Process.kill(:KILL, Process.pid) && sleep if count == n })

    # The whole switch in another process, with the job's own flushes counted too.
    def kill_at(n, rig)
      durable = disk_that_kills(n)
      status = rig.in_child { rig.switch(job: rig.open_job(durable:), durable:) }
      assert_equal 9, status.termsig if status.signaled?
      status.signaled?
    end

    # The program dead just after it wrote `journal`; with nil, just before it wrote that the files moved too.
    def stop_after(rig, journal)
      job = rig.open_job
      job.define_singleton_method(:journal!) do |state|
        Process.kill(:KILL, Process.pid) && sleep if journal.nil? && state == "current_swapped"
        super(state)
        Process.kill(:KILL, Process.pid) && sleep if state == journal
      end
      assert_equal 9, rig.in_child { rig.switch(job:) }.termsig
    end

    # Brain's next start, twice, and what it finds. Answers whose Brain is live.
    def settle(rig, before:, after:, at:)
      rig.start(boot: "another")
      state = rig.job.read
      live = [ before, after ].find { rig.brain == rig.whole(it) }
      assert live, "#{at}: a mix: #{rig.brain}"

      stands = state["status"] == "succeeded" || state["journal"].in?(%w[ current_swapped started ])
      assert_equal live == after, stands, "#{at}: the job says which: #{state.slice("status", "journal", "rollback")}"
      assert_includes [ nil, "none", "done" ], state["rollback"], at
      other = live == after ? before : after
      assert whole_somewhere?(rig, other), "#{at}: #{other} is lost" unless live == before && before == "today"

      assert_includes %i[ none forward ], rig.start(boot: "yet another").action, at
      assert_equal rig.whole(live), rig.brain, at
      [ live ]
    end

    # The Brain that is not live is whole in a kept folder: today's after a restore, and before a way back.
    def whole_somewhere?(rig, name)
      rig.restore.glob("kept-*").any? { |folder| folder.join("storage").directory? && folder.join("files").directory? && rig.brain(folder) == rig.whole(name) }
    end
end
