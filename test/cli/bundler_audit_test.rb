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

    def initialize(fails:, at: nil, there: at) = (@fails, @at, @there, @tried = fails, at, there, 0)
    def exists? = @there.present?
    def new = self
    def last_updated_at = @at
    def update!(quiet:) = try { true } || raise(Bundler::Audit::Database::UpdateFailed, "network")
    def download(quiet:) = try { @there = true } || raise(Bundler::Audit::Database::DownloadFailed, "network")

    private
      def try = (@tried += 1) > @fails && yield
  end

  test "asks again after a blink, up to three times, with a copy at hand or none" do
    [ 0, 1, 2 ].each do |fails|
      [ NOW - 90.days, nil ].each do |at|
        advisories = Advisories.new(fails:, at:)
        checked, said = checks?(advisories)

        assert checked, [ fails, at ].inspect
        assert_equal fails + 1, advisories.tried
        assert_no_match(/copy at hand/, said)
      end
    end
  end

  test "checks with the copy at hand when the network does not come back, and says of which day it is" do
    advisories = Advisories.new(fails: 9, at: NOW - 6.days)
    checked, said = checks?(advisories)

    assert checked
    assert_equal 3, advisories.tried
    assert_match "checking with the copy at hand, whose last advisory is of 2026-12-24", said
  end

  test "is red with a copy over seven days old, with one from the future, with one of no day, and with none" do
    [ NOW - 8.days, NOW + 30.days, nil ].each do |at|
      checked, said = checks?(Advisories.new(fails: 9, at:, there: true))

      assert_not checked, at.inspect
      assert_match "NOT CHECKED", said
    end
    checked, said = checks?(Advisories.new(fails: 9))
    assert_not checked
    assert_match "NOT CHECKED: there is no copy at hand", said
  end

  test "is red, by an exit of its own, when git cannot reach the advisories" do
    Dir.mktmpdir do |dir|
      Pathname(dir).join("git").tap { it.write("#!/bin/sh\nexit 128\n") && it.chmod(0o755) }
      code = 'load "bin/bundler-audit"; GemAudit.main(%w[ check --update ], wait: 0)'
      _, err, status = Open3.capture3({ "PATH" => "#{dir}:#{ENV["PATH"]}", "BUNDLER_AUDIT_DB" => "#{dir}/none" }, RbConfig.ruby, "-e", code, chdir: Rails.root.to_s)

      assert_equal 2, status.exitstatus, err
      assert_match "NOT CHECKED", err
    end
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
    def checks?(advisories)
      said = StringIO.new
      [ GemAudit.advisories?(advisories, wait: 0, out: said, now: NOW), said.string ]
    end
end
