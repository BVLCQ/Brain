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

  # What may start a run with nobody there under the one yes of his that stays (J-05), and what calls it; and who may give that yes.
  # The switch from Brain 2 starts a copy inside a step of its own, which he started in person.
  STANDING = { "public_send(of_a_round? ? :standing : :call" => %w[ app/models/doors/folder/sending.rb ], "AgentRun.standing" => [], "Folder::Round.new" => %w[ lib/brain/extensions/drive.rb ],
    "Drive.make_missing" => %w[ extensions/opportunity_drive/app/models/opportunity_drive/make_missing.rb ], "Run.start_inside" => %w[ app/models/brain2/switch.rb app/models/doors/folder/round.rb ],
    "let_folders(" => %w[ app/models/door_setting.rb lib/brain/extensions/drive.rb ], "Drive.let(" => %w[ extensions/opportunity_drive/app/models/opportunity_drive/let_sync.rb ] }.freeze

  test "the one yes that stays is of the action J-05 names, given and used in one place each" do
    declared = Dir[Rails.root.join("extensions/*/extension.yml")].flat_map do |path|
      manifest = YAML.load_file(path)
      manifest["doors"].to_h.flat_map { |door, fields| fields["approval"].to_h.select { |_, mode| mode != "per_item_exact_payload" }.keys.map { "#{manifest["name"]}.#{door}.#{it}" } }
    end

    assert_equal %w[ opportunity_drive.opportunity_drive.sync ], declared
    assert_equal %w[ opportunity_drive.sync ], Approval::STANDING
    STANDING.each { |call, paths| assert_equal paths.sort, sources.select { |_, source| source.include?(call) }.keys.sort, call }
  end

  test "one place starts a run with nobody's yes" do
    CALLERS.each { |call, paths| assert_equal paths, sources.select { |_, source| source.include?(call) }.keys, call }
    assert_equal %w[ app/models/doors/agent_run.rb ], sources.select { |_, source| source.include?("authorize_unattended(setting, action)") && source.exclude?("def authorize_unattended") }.keys
  end

  private
    def sources = @sources ||= Dir[Rails.root.join("{app,lib,extensions,config}/**/*.rb")].to_h { [ Pathname(it).relative_path_from(Rails.root).to_s, File.read(it).lines.grep_v(/\A\s*#/).join ] }
end
