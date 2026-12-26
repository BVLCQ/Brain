require "test_helper"

# An export and its undo cut by a real SIGKILL at every step that changes the disk or the database, in a process with a
# database and folders of its own (P6-03 part c): the versions stay whole wherever they are, and the next look leaves the
# pair the database says.
class Export::CrashTest < ActiveSupport::TestCase
  include ChildBrain

  WORLD = <<~'RUBY'
    Health::Checks.machine = Struct.new(:data_dir).new(Pathname(ENV.fetch("CHILD_FILES")).join("dados").tap(&:mkpath))
    FOLDER = Export::Folder.default.path

    # Each call that writes to the disk is counted, and the one asked for is never made.
    module Steps
      mattr_accessor :left
      def self.dying(*names)
        Module.new { names.each { |name| define_method(name) { |*args, **options, &block| Steps.step; super(*args, **options, &block) } } }
      end
      def self.step = left && (self.left -= 1) < 0 && Process.kill(:KILL, Process.pid) && sleep
    end
    File.singleton_class.prepend Steps.dying(:link, :rename)
    Pathname.prepend Steps.dying(:delete, :mkdir)
    Original::Shelf::Disk.prepend Steps.dying(:sync, :commit)
    Export.after_commit { Steps.step }

    # `runner` caches a query until this process writes, and here others do.
    ActiveRecord::Base.connection_pool.disable_query_cache!

    def owner(&) = Current.set(presence: "owner", &)
    def export(title)
      Goal.find_by!(code: "GOAL-91").update_columns(title:)
      owner { Export.write(kind: "goal", subject: "GOAL-91") }
    end
    def digest(path) = Digest::SHA256.hexdigest(path.binread)
    def files = FOLDER.glob("**/*", File::FNM_DOTMATCH).select(&:file?)

    # SQLite's connections do not cross a fork, so the parent has none open when it does.
    def apart(&)
      ActiveRecord::Base.connection_handler.clear_all_connections!(:all)
      fork(&)
    end

    # In a process of its own, dead before the step after `steps`; whether it died.
    def killed(steps)
      Process.wait(apart { Steps.left = steps; yield; Process.exit!(0) })
      $?.signaled?
    end

    # The look that ends a cut is itself killed at each of its steps, and looked at again.
    def look
      again = 0
      again += 1 while killed(again) { Current.set(presence: "system") { Export.finish_owed } }
      again
    end

    def problems(at)
      whole = Export.pluck(:formats).flat_map { it.values.pluck("sha256") }
      torn = files.reject { it.to_s.match?(/\.novo\z|teste-/) || whole.include?(digest(it)) || it.to_s.include?(digest(it).first(16)) }
      ($looks ||= []) << look
      standing = Export.standing
      placed = { "md" => "md", "html" => "html" }.transform_values { path = FOLDER.join("brain-goal-91.#{it}"); digest(path) if path.exist? }
      [ ("torn: #{torn}" if torn.any?), ("not the pair of #{standing&.code}" unless placed == standing.digests),
        ("still #{standing.status}" unless standing.status == "feito"), ("a change is still open" if Export.moving.any?), ("kept nothing" unless Export.in_force.order(:id).second_to_last.digests.all? { |extension, it| FOLDER.glob(".previous/*#{it.first(16)}.#{extension}").any? }) ]
        .compact.map { "#{at}: #{it}" }
    end
  RUBY

  EXPORT = <<~'RUBY'
    export("Zero") && export("Um")
    found, steps = [], 0
    while killed(steps) { export("Versão #{steps}") }
      found += problems("export, step #{steps}")
      steps += 1
    end
    export("Fim")
    puts "RESULT#{JSON.generate({ found:, steps:, looks: $looks.max, left: files.map(&:to_s).grep(/novo|saindo/) })}"
  RUBY

  UNDO = <<~'RUBY'
    export("Zero") && export("Um")
    found, steps = [], 0
    last = nil
    while (last = export("Versão #{steps}")) && killed(steps) { owner { Event.undo_together([ last.events.last ]) } }
      found += problems("undo, step #{steps}")
      steps += 1
    end
    puts "RESULT#{JSON.generate({ found:, steps:, undone: last.reload.status })}"
  RUBY

  REDO = <<~'RUBY'
    export("Zero") && export("Um")
    found, steps = [], 0
    last = undone = nil
    prepare = -> { last = export("Versão #{steps}"); undone = owner { Event.undo_together([ last.events.last ]) }.sole }
    while prepare.call && killed(steps) { owner { Event.undo_together([ undone ]) } }
      Current.set(presence: "system") { Export.finish_owed }
      standing = Export.standing
      path = FOLDER.join("brain-goal-91.md")
      found << "redo, step #{steps}" unless digest(path) == standing.digests["md"] && Export.moving.none? && standing == (last.reload.status == "feito" ? last : last.previous)
      steps += 1
    end
    puts "RESULT#{JSON.generate({ found:, steps:, redone: last.reload.status })}"
  RUBY

  AT_ONCE = <<~'RUBY'
    export("Zero") && export("Um")
    found = 6.times.flat_map do |round|
      2.times.map { |who| apart { export("Rodada #{round} #{who}"); Process.exit!(0) rescue Export::Refused; Process.exit!(1) } }.each { Process.wait(it) }
      problems("round #{round}")
    end
    puts "RESULT#{JSON.generate({ found:, exports: Export.count, statuses: Export.distinct.pluck(:status) })}"
  RUBY

  test "an export killed at any step leaves whole files, and the next look one whole pair" do
    result = child_result(WORLD + EXPORT)
    assert_equal [ [], [] ], result.values_at("found", "left")
    assert_operator result["steps"], :>, 20
    assert_operator result["looks"], :>, 5
  end

  test "an undo killed at any step does too" do
    result = child_result(WORLD + UNDO)
    assert_equal [ [], "desfeito" ], result.values_at("found", "undone")
    assert_operator result["steps"], :>, 12
  end

  test "a redo killed at any step does too" do
    result = child_result(WORLD + REDO)
    assert_equal [ [], "feito" ], result.values_at("found", "redone")
    assert_operator result["steps"], :>, 12
  end

  test "two exports at once are one after the other, or one of them refused" do
    result = child_result(WORLD + AT_ONCE)
    assert_equal [ [], [ "feito" ] ], result.values_at("found", "statuses")
    assert_operator result["exports"], :>=, 8
  end
end
