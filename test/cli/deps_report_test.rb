require "test_helper"
require "tmpdir"

load Rails.root.join("script/deps-report").to_s

# script/deps-report files the weekly dependency issue (A-12). Its parts that decide something are pure.
class DepsReportTest < ActiveSupport::TestCase
  PINNED = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1"

  test "flags actions not pinned to a full commit SHA and images not pinned by digest" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "w.yml")
      File.write(path, <<~YAML)
        on: push
        jobs:
          a:
            runs-on: ubuntu-24.04
            container: ruby:4.0.10
            steps:
              - uses: actions/checkout@v7
              - uses: #{PINNED}
              - uses: ./.forgejo/actions/bin-ci
          b:
            runs-on: ubuntu-24.04
            container:
              image: ubuntu:24.04@sha256:#{'a' * 64}
            steps:
              - uses: https://data.forgejo.org/actions/checkout@#{'b' * 40}
      YAML

      found = DepsReport.unpinned([ path ])

      assert_equal 2, found.size
      assert_match(/image ruby:4\.0\.10 is not pinned/, found.first)
      assert_match(/action actions\/checkout@v7 is not pinned/, found.last)
    end
  end

  test "ignores an image that a repository variable names, and reads composite actions" do
    Dir.mktmpdir do |dir|
      workflow = File.join(dir, "w.yml")
      action = File.join(dir, "action.yml")
      File.write(workflow, "on: push\njobs:\n  a:\n    runs-on: ci\n    container:\n      image: ${{ vars.CI_IMAGE }}\n    steps:\n      - run: true\n")
      File.write(action, "runs:\n  using: composite\n  steps:\n    - uses: some/action@main\n")

      found = DepsReport.unpinned([ workflow, action ])

      assert_equal 1, found.size
      assert_match(/some\/action@main/, found.first)
    end
  end

  test "the issue carries the marker, the options table and every section" do
    body = DepsReport.issue_body(advisories: [ "Name: rack" ], outdated: [], pins: [ "x: action y is not pinned" ])

    assert_includes body, DepsReport::MARKER
    assert_includes body, "| # | Question | Options (A–D) | Recommended | Why |"
    assert_includes body, "- Name: rack"
    assert_includes body, "Outdated gems (bundle outdated)\nNone."
    assert_includes body, "- x: action y is not pinned"
  end

  test "the repository's own workflows hold no unpinned action or image" do
    files = Dir[Rails.root.join(".forgejo/workflows/*.yml"), Rails.root.join(".forgejo/actions/*/action.yml"), Rails.root.join(".github/workflows/*.yml")]

    assert_empty DepsReport.unpinned(files)
  end
end
