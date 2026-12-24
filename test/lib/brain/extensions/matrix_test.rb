require "test_helper"
require "stringio"

# The extension matrix (P4-14, spec/11 §11, N-07): the plan judged from the manifests alone, what a change can
# touch, and the run's own word — a red suite fails the run and is named, a skipped configuration is said, and
# the summary's counts are the lines'. The child suites are fakes here; the matrix itself runs for real in CI
# and in CI's image, and its transcript is the evidence.
class Brain::Extensions::MatrixTest < ActiveSupport::TestCase
  # The manifest's shape the resolver reads, as `script/extension-matrix` reads extension.yml.
  Manifest = Struct.new(:name, :version, :requires, :enhances, :requires_capability, :capabilities, keyword_init: true)

  # Spelled out once, so a bare `Matrix` is never the stdlib's.
  MATRIX = Brain::Extensions::Matrix

  def setup
    @out = StringIO.new
  end

  test "plans every official extension's suite with all on, each enhances off, and keeps each alias on the line" do
    plan = MATRIX.configurations(manifest("opportunities", enhances: { "processes" => ">=1.0 <2" }))

    assert_equal [
      [ [], [ "all on", "enhances processes on" ] ],
      [ [ "processes" ], [ "enhances processes off" ] ]
    ], plan.map { [ it.off, it.labels ] }
  end

  test "plans each hard dependency off, and holds the extension off with it" do
    plan = MATRIX.configurations(manifest("granola", requires: { "google" => ">=1.0 <2" }, enhances: { "google" => ">=1.0 <2" }))

    assert_equal [
      [ [], [ "all on", "enhances google on" ] ],
      [ [ "google" ], [ "enhances google off" ] ],
      [ [ "google", "granola" ], [ "requires google off (granola off with it)" ] ]
    ], plan.map { [ it.off, it.labels ] }
  end

  test "plans one configuration for an extension that neither requires nor enhances anything" do
    assert_equal [ [ [], [ "all on" ] ] ], MATRIX.configurations(manifest("git_repos")).map { [ it.off, it.labels ] }
  end

  test "runs the real graph: every official suite with all on, and only opportunities holds a switch off" do
    plans = Brain::Extensions.registry.manifests.to_h { |manifest| [ manifest.name, MATRIX.configurations(manifest) ] }

    assert(plans.values.all? { it.first.labels.first == "all on" })
    assert_equal 1, plans.fetch("processes").size
    assert_equal 1, plans.fetch("git_repos").size
    assert_equal [ [], [ "processes" ] ], plans.fetch("opportunities").map(&:off)
  end

  test "selects the suites of whoever requires, enhances or needs a capability of a changed snapshot" do
    manifests = [
      manifest("a", capabilities: [ "memory.recall" ]),
      manifest("b", requires: { "a" => ">=1.0" }),
      manifest("c", enhances: { "a" => ">=1.0" })
    ]
    plan = MATRIX.touched([ "test/snapshots/extension_contracts/a.yml" ], manifests, resolver: resolver_for(manifests))

    assert_equal [ "a", "b", "c" ], plan[:extensions]
    assert_equal [ "a's contract snapshot changed; running the suites that use it: b, c" ], plan[:notes]
  end

  test "says nobody depends on a changed snapshot nobody uses" do
    manifests = [ manifest("google") ]
    plan = MATRIX.touched([ "test/snapshots/extension_contracts/google.yml" ], manifests, resolver: resolver_for(manifests))

    assert_equal [ "google" ], plan[:extensions]
    assert_equal [ "google's contract snapshot changed; nobody depends on it" ], plan[:notes]
  end

  test "selects a changed extension's suite beside its users'" do
    manifests = [ manifest("a"), manifest("b", requires: { "a" => ">=1.0" }) ]
    plan = MATRIX.touched([ "extensions/a/lib/a/engine.rb" ], manifests, resolver: resolver_for(manifests))

    assert_equal [ "a", "b" ], plan[:extensions]
    assert_empty plan[:notes]
  end

  test "runs everything when the matrix's own files change" do
    manifests = [ manifest("a"), manifest("b") ]
    plan = MATRIX.touched([ "script/extension-matrix" ], manifests, resolver: resolver_for(manifests))

    assert_equal :full, plan[:mode]
    assert_equal %w[ a b ], plan[:extensions]
  end

  test "a path that spells no extension's name touches nothing" do
    manifests = [ manifest("google") ]
    assert_empty MATRIX.touched([ "extensions/Google/lib/x.rb", "test/snapshots/extension_contracts/nope.yml" ],
      manifests, resolver: resolver_for(manifests))[:extensions]
  end

  test "a red suite fails the run, names its suite and configuration, and is never retried" do
    runs = []
    command = ->(env, *argv) {
      runs << [ env["BRAIN_MATRIX_OFF"], argv ]
      [ false, 1.2, "1) Failure:\nProcessesTest#test_x:\nboom\n\n1 runs, 1 assertions, 1 failures\n" ]
    }

    green = run_of(entries(suites: { "processes" => true }), command:).call

    refute green
    assert_equal 1, runs.size, "a red suite must be reported, never retried"
    assert_includes @out.string, "processes  all on  test/extensions/processes  fail  1.2s"
    assert_includes @out.string, "the extension matrix failed: test/extensions/processes (all on)"
    assert_includes @out.string, "0 green, 1 red, 0 skipped"
  end

  test "a configuration whose suite does not exist yet is said, never silent" do
    green = run_of(entries(suites: { "google" => nil })).call

    assert green
    assert_includes @out.string, "google  all on  test/extensions/google  skipped  0.0s"
    assert_includes @out.string, "google has no suite yet"
    assert_includes @out.string, "0 green, 0 red, 1 skipped"
  end

  test "the summary's counts are the lines', and the run hands each child its switches" do
    calls = []
    command = ->(env, *argv) {
      calls << env["BRAIN_MATRIX_OFF"]
      [ true, 2.0, "" ]
    }
    prepare = ->(env, *) { [ true, 0.1, "" ] }

    run_of(entries(suites: { "processes" => true, "google" => nil }), command:, prepare:).call

    assert_equal [ "" ], calls, "one child run, with every switch on"
    assert_includes @out.string, "1 green, 0 red, 1 skipped"
    assert_includes @out.string, "== extension matrix: 2 runs =="
  end

  test "a chosen plan with nothing to run says so and stays green" do
    green = MATRIX::Run.new([], mode: :auto, command: ->(*) { flake }, prepare: ->(*) { flake }, out: @out).call

    assert green
    assert_includes @out.string, "nothing to run"
    assert_includes @out.string, "== 0 green, 0 red, 0 skipped, 0.0s =="
  end

  test "the whole matrix with no extension to run fails, and says why" do
    green = MATRIX::Run.new([], mode: :full, command: ->(*) { flake }, prepare: ->(*) { flake }, out: @out).call

    refute green
    assert_includes @out.string, "nothing to run"
    assert_includes @out.string, "the whole matrix has no extension to run: the registry is empty, or the suites moved"
    assert_includes @out.string, "== 0 green, 0 red, 0 skipped, 0.0s =="
  end

  test "a child that cannot prepare the schema stops the matrix before the first suite" do
    command = ->(*) { flake }
    prepare = ->(*) { [ false, 0.1, "LoadError: no schema" ] }

    green = MATRIX::Run.new(entries(suites: { "processes" => true }),
      mode: :full, command:, prepare:, out: @out).call

    refute green
    assert_includes @out.string, "the test schema could not be prepared"
  end

  test "the child spawns an array in the repository and answers success, seconds and output" do
    child = MATRIX::Child.new(Rails.root.to_s)

    ok, = child.call({}, RbConfig.ruby, "-e", "print 'matrix'")

    assert ok
  end

  test "the child answers a failure" do
    child = MATRIX::Child.new(Rails.root.to_s)

    ok, = child.call({}, RbConfig.ruby, "-e", "exit 1")

    refute ok
  end

  private
    def manifest(name, requires: {}, enhances: {}, capabilities: [])
      Manifest.new(name:, version: "1.0.0", requires:, enhances:, requires_capability: [], capabilities:)
    end

    def resolver
      @resolver ||= resolver_for(Brain::Extensions.registry.manifests)
    end

    # A resolver over the manifests handed, as the script builds one from the manifests it reads.
    def resolver_for(manifests)
      Brain::Extensions::Resolver.new(manifests, brain_version: Brain::Extensions::BRAIN_VERSION)
    end

    # Entries for the extensions named, one "all on" configuration each, with or without a suite.
    def entries(suites:)
      suites.map do |name, has_suite|
        configuration = MATRIX::Configuration.new(name, [], [ "all on" ])
        MATRIX::Entry.new(name, configuration, has_suite ? "test/extensions/#{name}" : nil)
      end
    end

    def run_of(entries, command: ->(*) { flake }, prepare: ->(*) { [ true, 0.1, "" ] })
      MATRIX::Run.new(entries, mode: :full, command:, prepare:, out: @out)
    end
end
