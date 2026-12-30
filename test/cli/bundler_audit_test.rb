require "test_helper"
require "tmpdir"
require "open3"

load Rails.root.join("bin/bundler-audit").to_s

# bin/bundler-audit, the gem audit of every CI (workflow.md §5): a network blink is asked again, a recent copy serves when the
# network does not come back, and nothing is passed by a list that could not be read or is old.
class BundlerAuditTest < ActiveSupport::TestCase
  NOW = Time.utc(2026, 12, 30, 12)

  # The advisories' place, which fails as many times as it is told and then answers.
  class Advisories
    attr_reader :tried

    def initialize(path, fails:, at: nil, there: at) = (@path, @fails, @at, @there, @tried = path, fails, at, there, 0)
    def path = @path
    def exists? = @there.present?
    def new = self
    def last_updated_at = @at
    def update!(quiet:) = try { true } || raise(Bundler::Audit::Database::UpdateFailed, "network")
    def download(quiet:) = try { @there = true } || raise(Bundler::Audit::Database::DownloadFailed, "network")

    private
      def try = (@tried += 1) > @fails && yield
  end

  setup do
    @folder = Pathname(Dir.mktmpdir)
    @copy = @folder.join("advisories").tap(&:mkpath)
    @copy.join("gems").mkpath
    @copy.join("gems/forno.yml").write("gem: forno\n")
    @copy.join("gems/massa.yml").write("gem: massa\n")
    git "init", "-q"
    git "add", "."
    git "commit", "-q", "-m", "advisories"
  end

  teardown { @folder.rmtree }

  test "asks again after a blink, up to three times, with a copy at hand or none" do
    [ 0, 1, 2 ].each do |fails|
      [ NOW - 90.days, nil ].each do |at|
        advisories = Advisories.new(@copy, fails:, at:)
        checked, said = checks?(advisories)

        assert checked, [ fails, at ].inspect
        assert_equal fails + 1, advisories.tried
        assert_no_match(/copy at hand/, said)
      end
    end
  end

  test "checks with the copy at hand when the network does not come back, and says of which day it is" do
    advisories = Advisories.new(@copy, fails: 9, at: NOW - 6.days)
    checked, said = checks?(advisories)

    assert checked
    assert_equal 3, advisories.tried
    assert_match "checking with the copy at hand, whose last advisory is of 2026-12-24", said
  end

  test "is red with a copy over seven days old, with one from the future, with one of no day, and with none" do
    [ NOW - 8.days, NOW + 30.days, nil ].each do |at|
      checked, said = checks?(Advisories.new(@copy, fails: 9, at:, there: true))

      assert_not checked, at.inspect
      assert_match "NOT CHECKED", said
    end
    checked, said = checks?(Advisories.new(@copy, fails: 9))
    assert_not checked
    assert_match "NOT CHECKED: there is no copy at hand", said
  end

  test "is red, by an exit of its own, when git cannot reach the advisories" do
    said, exit_code = audit "exit 128", at: @folder.join("none")

    assert_equal 2, exit_code, said
    assert_match "NOT CHECKED", said
  end

  test "asks of its own copy, wherever git was led by who calls" do
    said, = audit '[ -n "$GIT_DIR$GIT_WORK_TREE$GIT_INDEX_FILE" ] && echo LED >&2; exit 128', at: @copy, "GIT_DIR" => "/x", "GIT_WORK_TREE" => "/x", "GIT_INDEX_FILE" => "/x/index"

    assert_match "NOT CHECKED", said
    assert_no_match "LED", said
  end

  # git leaves the folder when the clone came and the checkout did not, as on a full disk: what is there reads as a copy, and
  # an advisory that is not in it as a gem with nothing wrong.
  test "is red when a clone stops halfway and leaves a part of the list" do
    said, exit_code = audit <<~SH, at: @folder.join("part")
      case "$1" in
        clone) "$REAL" clone -q "#{@copy}" "#{@folder.join("part")}"; rm "#{@folder.join("part/gems/massa.yml")}"; exit 128 ;;
        pull) exit 0 ;;
      esac
      exec "$REAL" "$@"
    SH

    assert_path_exists @folder.join("part/gems/forno.yml")
    assert_equal 2, exit_code, said
    assert_match "NOT CHECKED: the copy at hand is not whole", said
  end

  test "checks with no copy that is not whole, fresh or at hand" do
    spoiled = {
      "files missing" => -> { @copy.join("gems/massa.yml").delete },
      "a file cut" => -> { @copy.join("gems/massa.yml").write("") },
      "a file git was told not to look at" => -> { git("update-index", "--skip-worktree", "gems/massa.yml") and @copy.join("gems/massa.yml").delete },
      "a file git takes as unchanged" => -> { git("update-index", "--assume-unchanged", "gems/massa.yml") and @copy.join("gems/massa.yml").delete },
      "nothing checked out" => -> { git "clone", "-q", "--no-checkout", @copy.to_s, @folder.join("bare").to_s and @copy = @folder.join("bare") },
      "no commit" => -> { @copy.join(".git").rmtree and git("init", "-q") },
      "a repository with nothing in it" => -> { @copy.children.each(&:rmtree) and git("init", "-q") },
      "no .git" => -> { @copy.join(".git").rmtree },
      "an empty .git, inside another repository" => -> do
        @copy.join(".git").tap(&:rmtree).mkpath
        git "init", "-q", at: @folder
        git "add", "advisories", at: @folder
        git "commit", "-q", "-m", "around", at: @folder
        @folder.join(".gitignore").write("*\n")
      end
    }

    spoiled.each do |how, spoil|
      whole = @copy
      kept = @folder.join("kept")
      FileUtils.cp_r whole, kept
      spoil.call
      [ 0, 9 ].each do |fails|
        checked, said = checks?(Advisories.new(@copy, fails:, at: NOW - 1.day))

        assert_not checked, "#{how}, #{fails}"
        assert_match "NOT CHECKED: the copy at hand is not whole", said
      end
      @copy = whole.tap(&:rmtree)
      FileUtils.mv kept, whole
    end
    assert checks?(Advisories.new(@copy, fails: 9, at: NOW - 1.day)).first
  end

  # script/deps-report reads an exit 1 as "advisories found": whatever stops this program is not one.
  test "is red by its own exit whatever goes wrong while the list is judged" do
    broken = Class.new(Advisories) { def last_updated_at = raise(ArgumentError, "no time information") }.new(@copy, fails: 9, at: NOW)
    checked, said = checks?(broken)

    assert_not checked
    assert_match "NOT CHECKED: ArgumentError", said
  end

  # One place: whoever wants the update asks this program for it, so no other line of a CI updates the list by itself.
  test "is what every CI asks" do
    files = Rails.root.glob("{.forgejo,.github}/**/*.yml") + [ Rails.root.join("config/ci.rb"), Rails.root.join("script/deps-report") ]
    lines = files.flat_map { it.read.lines }.grep(/bundler?-audit/).grep_v(/\A\s*#/).map(&:strip)

    assert_operator lines.size, :>=, 3
    assert_empty lines.grep(/bundle-audit|bundle exec|ruby-advisory-db/)
    assert_equal lines.grep(/run:|step |capture\(/), lines.grep(%r{bin/bundler-audit(?: |", ")check(?: |", ")--update})
  end

  private
    def git(*, at: @copy)
      system("git", "-c", "user.name=demo", "-c", "user.email=demo@example.com", "-c", "commit.gpgsign=false", *, chdir: at.to_s, exception: true)
    end

    # The program itself, with a `git` of the test's before the machine's and the list kept in a folder of the test's.
    def audit(script, at:, **env)
      real = ENV["PATH"].split(":").map { File.join(it, "git") }.find { File.executable?(it) }
      @folder.join("bin").mkpath
      @folder.join("bin/git").tap { it.write("#!/bin/sh\n#{script}\n") && it.chmod(0o755) }
      code = 'load "bin/bundler-audit"; GemAudit.main(%w[ check --update ], wait: 0)'
      out, status = Open3.capture2e({ "PATH" => "#{@folder.join("bin")}:#{ENV["PATH"]}", "REAL" => real, "BUNDLER_AUDIT_DB" => at.to_s, **env }, RbConfig.ruby, "-e", code, chdir: Rails.root.to_s)
      [ out, status.exitstatus ]
    end

    def checks?(advisories)
      said = StringIO.new
      [ GemAudit.advisories?(advisories, wait: 0, out: said, now: NOW), said.string ]
    end
end
