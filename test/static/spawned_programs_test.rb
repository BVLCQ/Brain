require "test_helper"

# Every program Brain starts is given its input, its output and its errors, and no other descriptor (`close_others`): what it
# inherits of the server's, the listening port above all, it holds for as long as it lives (Brain::Launcher::DetachedTest).
class SpawnedProgramsTest < ActiveSupport::TestCase
  ROOTS = %w[ app/**/*.rb lib/**/*.rb config/**/*.rb extensions/**/*.rb bin/* ].freeze
  # The developer's own, run from his terminal.
  NOT_BRAINS = %w[ bin/setup ].freeze
  # A fork has every descriptor of who forks.
  FORKS = { "lib/brain/launcher/handoff.rb" => "the launcher's own process, which has no port" }.freeze

  test "starts no program that inherits the server's descriptors" do
    assert_empty files.reject { it.to_s.include?("/test/") || relative(it).in?(NOT_BRAINS) }.flat_map { |path| offences_in(path.read).map { "#{relative(path)}: #{it}" } }
    assert_equal FORKS.keys, files.select { it.read.match?(/(?<![\w.])fork\b *(?:do|\{)|Process\.fork/) }.map { relative(it) }
  end

  test "flags one that does, on one line or on many" do
    assert_equal 1, offences_in("Process.spawn(env, *argv.map(&:to_s), pgroup: true)").size
    assert_equal 1, offences_in("pid = Process.spawn(env, f(a),\n  in: File::NULL)\nother(close_others: true)").size
    assert_equal 3, offences_in("Open3.capture2(\"df\", to_s)\nIO.popen([ \"ps\" ], &:read)\nx = system(\"ls\")").size
    assert_empty offences_in("Process.spawn(env, *argv.map(&:to_s),\n  close_others: true, in: feed)\nfile_system(1)")
  end

  private
    def files = ROOTS.flat_map { Rails.root.glob(it) }.select(&:file?).uniq
    def relative(path) = path.relative_path_from(Rails.root).to_s

    def offences_in(source)
      source.scan(/(?:Process\.spawn|Open3\.\w+|IO\.popen|(?<![\w.:])(?:Kernel\.)?(?:spawn|system))(?<call>\((?:[^()]|\g<call>)*\))/).flatten.reject { it.include?("close_others: true") }
    end
end
