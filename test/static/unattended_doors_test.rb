require "test_helper"

# What a door may do with nobody present is one thing, named by a ruling (P-11, D-10, ADR-0003 Amendment): Foco's `remove_closed`, which takes the
# future focus blocks of closed tasks out of the owner's calendar. A second one is a ruling of his first, and then a line here.
class UnattendedDoorsTest < ActiveSupport::TestCase
  DECLARED = { "focus" => { "focus" => %w[ remove_closed ] } }.freeze
  # The only code that starts a run with nobody's yes, and what it calls.
  CALLERS = { "Doors::AgentRun.unattended" => %w[ app/models/doors/calendar/removal.rb ], "Calendar::Removal.new" => %w[ lib/brain/extensions/calendar.rb ],
    "Calendar.take_out" => %w[ extensions/focus/app/models/focus/remove_closed.rb ] }.freeze

  test "the official extensions declare that one action, and the parser lets no other through" do
    declared = Dir[Rails.root.join("extensions/*/extension.yml")].to_h do |path|
      manifest = YAML.load_file(path)
      [ manifest["name"], manifest["doors"].to_h.filter_map { |door, fields| [ door, fields["unattended"] ] if fields.key?("unattended") }.to_h ]
    end

    assert_equal DECLARED, declared.reject { |_, doors| doors.empty? }
    assert_equal DECLARED, Brain::Extensions::Manifest::UNATTENDED.map { |(extension, door), actions| [ extension, { door => actions } ] }.to_h
  end

  test "one place starts a run with nobody's yes" do
    sources = Dir[Rails.root.join("{app,lib,extensions,config}/**/*.rb")].to_h { [ Pathname(it).relative_path_from(Rails.root).to_s, File.read(it).lines.grep_v(/\A\s*#/).join ] }

    CALLERS.each { |call, paths| assert_equal paths, sources.select { |_, source| source.include?(call) }.keys, call }
    assert_equal %w[ app/models/doors/agent_run.rb ], sources.select { |_, source| source.include?("authorize_unattended(setting, action)") && source.exclude?("def authorize_unattended") }.keys
  end
end
