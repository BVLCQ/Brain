require "test_helper"

# The repository is public and the mirror publishes every tracked file, so no file may name the build machine or the
# owner's network (A-07, ADR-0009 §2): not the tailnet, not a private-network address, not the registry host (which is
# the tailnet's). Workflows read them from repository variables. The data gate refuses the owner's own tailnet name
# once he adds it to the private term list; this test refuses the shapes, so a name nobody listed cannot slip in.
class BuildMachineNamesTest < ActiveSupport::TestCase
  OCTET = /(?:25[0-5]|2[0-4]\d|1?\d?\d)/
  SHAPES = {
    "a tailnet host name" => /\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.ts\.net\b/i,
    "a tailnet device name" => /\btail[0-9a-f]{5,}\b/i,
    "a 10.x.x.x address" => /(?<![\d.])10\.#{OCTET}\.#{OCTET}\.#{OCTET}(?![\d.])/,
    "a 192.168.x.x address" => /(?<![\d.])192\.168\.#{OCTET}\.#{OCTET}(?![\d.])/,
    "a 172.16-31.x.x address" => /(?<![\d.])172\.(?:1[6-9]|2\d|3[01])\.#{OCTET}\.#{OCTET}(?![\d.])/,
    "a 100.64-127.x.x (tailnet) address" => /(?<![\d.])100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.#{OCTET}\.#{OCTET}(?![\d.])/
  }.freeze
  SKIPPED = %r{\A(?:Gemfile\.lock|public/|docs/mockups/|vendor/|test/fixtures/files/)}

  test "no tracked file names the tailnet, a private-network address or the registry host" do
    findings = tracked_text_files.flat_map do |path, text|
      SHAPES.filter_map { |what, shape| "#{path}: #{what}" if text.match?(shape) }
    end

    assert_empty findings, "Name the machine through a repository variable instead (the value stays out of git)"
  end

  test "the shapes catch what they claim to" do
    synthetic = {
      "a tailnet host name" => "registry.#{[ [ 'tail', '1a2b3c' ].join, 'ts', 'net' ].join('.')}",
      "a tailnet device name" => [ "tail", "9f8e7d6c" ].join,
      "a 10.x.x.x address" => [ 10, 1, 2, 3 ].join("."),
      "a 192.168.x.x address" => [ 192, 168, 0, 12 ].join("."),
      "a 172.16-31.x.x address" => [ 172, 20, 4, 9 ].join("."),
      "a 100.64-127.x.x (tailnet) address" => [ 100, 101, 9, 7 ].join(".")
    }

    synthetic.each { |what, sample| assert_match SHAPES.fetch(what), "see #{sample} here", what }
  end

  test "loopback, the container host alias and public examples are not private-network names" do
    clean = [ [ 127, 0, 0, 1 ], [ 0, 0, 0, 0 ], [ 8, 8, 8, 8 ], [ 100, 20, 1, 1 ], [ 172, 32, 0, 1 ] ].map { |parts| parts.join(".") }
    clean = (clean + [ "host.docker.internal", "localhost", "example.com", "version 3.10.4.2" ]).join(" ")

    SHAPES.each { |what, shape| refute_match shape, clean, what }
  end

  private
    def tracked_text_files
      paths = IO.popen([ "git", "-C", Rails.root.to_s, "ls-files", "-z" ], &:read).split("\0")
      paths.reject { |p| p.match?(SKIPPED) }.filter_map do |path|
        full = Rails.root.join(path)
        next unless full.file?

        data = full.binread
        next if data.include?("\0")

        [ path, data.force_encoding(Encoding::UTF_8).scrub ]
      end
    end
end
