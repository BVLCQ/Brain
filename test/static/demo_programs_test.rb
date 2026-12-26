require "test_helper"

# The throwaway demo finds no service manager, scheduler or opener of this computer because its PATH has none
# (Brain::Demo::Environment). A program named by its whole path would go round that, so none of these is, in code a Brain runs.
class DemoProgramsTest < ActiveSupport::TestCase
  PROGRAMS = %w[ launchctl systemctl systemd-run loginctl schtasks osascript xdg-open wslview explorer powershell ].freeze
  WHOLE_PATH = %r{/(?:#{PROGRAMS.join("|")}|bin/open)(?:\.exe)?\b(?![-/\w])}

  # OrbStack is opened by the live jobs that set the memory server up, and a demo starts no live job (Run.start).
  ALLOWED = [ "app/models/memory/runtime/orb_stack.rb" ].freeze

  test "names the programs that reach the login service or open a window by their name alone" do
    named = Rails.root.glob("{app,lib,config,extensions}/**/*.rb").flat_map do |file|
      file.readlines.each_with_index.filter_map { |line, at| file.relative_path_from(Rails.root).to_s if line.sub(/^\s*#.*/, "").match?(WHOLE_PATH) }
    end

    assert_match WHOLE_PATH, %(run("/bin/launchctl", "print")), "the pattern sees one"
    assert_equal ALLOWED, named.uniq
  end
end
