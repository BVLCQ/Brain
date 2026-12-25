require "test_helper"

# Letting a kept Brain go, cut by a real SIGKILL at each step, in a process with a database, a data folder and a page of its own
# (P6-05d, ADR-0025 item 29): what the next look leaves is a whole kept Brain with no event, or an event and no folder.
class Backup::Restore::LettingGoCrashTest < ActiveSupport::TestCase
  include ChildBrain

  # The step the process dies just before, by the call that makes it; then two presses at once.
  SCRIPT = <<~'RUBY'
    data = Pathname(ENV.fetch("BRAIN_DATA_DIR"))
    Backup::Restore.availability = -> { true }
    Backup::Restore::Preparation.database_name = -> { "production.sqlite3" }
    keep = lambda do |id|
      data.join("restore/kept-#{id}").tap do |kept|
        %w[ storage files ].each { kept.join(it).mkpath }
        5.times { |n| kept.join("files/#{n}.md").write("nota #{n}") }
        Backup::Source.open(ActiveRecord::Base.connection_db_config.database) { it.execute("VACUUM INTO ?", [ kept.join("storage/production.sqlite3").to_s ]) }
        kept.join("brain.json").write(JSON.generate("until" => "2026-12-20T15:30:00Z", "core" => []))
      end
    end
    look = ->(root) { root.find.select(&:file?).to_h { [ it.relative_path_from(root).to_s, Digest::SHA256.file(it).hexdigest ] } }
    ask = lambda do |name|
      page = ActionDispatch::Integration::Session.new(Rails.application)
      page.host! "127.0.0.1"
      page.get "/dev/session"
      page.delete "/configuracoes/backup/restauracao", params: { kept: name }, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
      ticket = page.response.body[/name="gate\[ticket\]"[^>]*value="([^"]+)"/, 1] or abort "no dialog: #{page.response.status} #{page.response.body.first(500)}"
      -> { page.delete "/configuracoes/backup/restauracao", params: { kept: name, gate: { ticket:, typed: "ok" } }; page.response.status }
    end
    die = Module.new do
      define_method(:die_at) { |step| Process.kill(:KILL, Process.pid) && sleep if $step == step }
    end
    Object.include(die)
    Original::Shelf::Disk.prepend(Module.new do
      def rename(from, to)
        die_at "before #{File.basename(to)[/\A[a-z]+/]}"
        super.tap { die_at "after #{File.basename(to)[/\A[a-z]+/]}" }
      end

      def commit = die_at("the event is there") || super
    end)
    Approval.singleton_class.prepend(Module.new { def grant(...) = die_at("the approval") || super })
    Backup::Eraser::Disk.singleton_class.prepend(Module.new { def unlink(path) = super.tap { die_at "half erased" } })

    # A thread of its own, as a worker has: a request leaves this one with no execution context.
    next_look = -> { Thread.new { Backup::SettleRestoreJob.perform_now }.join }
    steps = [ "before releasing", "after releasing", "the approval", "the event is there", "before released", "after released", "half erased" ]
    said = steps.to_h do |step|
      kept = keep.(SecureRandom.hex(6))
      whole, id = look.(kept), kept.basename.to_s.delete_prefix("kept-")
      pid = fork do
        $step = step
        ask.(kept.basename.to_s).call
        next_look.call
        Process.exit!(0)
      end
      killed = Process.wait2(pid).last.termsig
      events = Event.where(action: "restore_kept_deleted").where("json_extract(particulars, '$.kept') = ?", kept.basename.to_s)
      at_death = data.join("restore").children(false).map(&:to_s).grep(/#{id}/).map { it[/\A[a-z]+/] }
      recorded = [ events.count, Approval.where(approvable: events.to_a).count ]
      next_look.call
      after = data.join("restore").glob("*#{id}*")
      [ step, { killed:, at_death:, recorded:, after: after.map { it.basename.to_s[/\A[a-z]+/] }, whole: after.any? && look.(after.first) == whole } ]
    end

    kept = keep.(SecureRandom.hex(6))
    presses = 2.times.map { ask.(kept.basename.to_s) }
    statuses = presses.map { |press| Thread.new { press.call } }.map(&:value)
    next_look.call
    puts "RESULT#{JSON.generate({ said:, statuses: statuses.sort, events: Event.where(action: "restore_kept_deleted").count { it.particulars["kept"] == kept.basename.to_s }, left: kept.exist? })}"
  RUBY

  KEPT = [ [ 0, 0 ], [ "kept" ], true ].freeze
  GONE = [ [ 1, 1 ], [], false ].freeze

  test "leaves a whole kept Brain with no event, or an event and no folder, wherever it is cut; and two presses let it go once" do
    said = child_result(SCRIPT, "BRAIN_DATA_DIR" => child_brain.join("dados").tap(&:mkpath).to_s)
    { "before releasing" => [ "kept", KEPT ], "after releasing" => [ "releasing", KEPT ], "the approval" => [ "releasing", KEPT ],
      "the event is there" => [ "releasing", GONE ], "before released" => [ "releasing", GONE ], "after released" => [ "released", GONE ], "half erased" => [ "released", GONE ] }.each do |step, (name, outcome)|
      found = said["said"].fetch(step)
      assert_equal [ 9, [ name ] ], found.values_at("killed", "at_death"), step
      assert_equal outcome, found.values_at("recorded", "after", "whole"), step
    end
    assert_equal [ [ 303, 422 ], 1, false ], said.values_at("statuses", "events", "left")
  end
end
