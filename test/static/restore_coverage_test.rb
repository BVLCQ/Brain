require "test_helper"

# A restore knows everything there is (P6-05c, ADR-0025 items 25 and 26): a new table is one its gate speaks of or leaves out for a
# reason, and a new switch is one it keeps as he has it. Whoever adds one and says nothing here finds out now, not the owner after.
class RestoreCoverageTest < ActiveSupport::TestCase
  PLAN = Backup::Restore::Plan

  # The kind of opening (Backup::Restore::Side#openings) each event changes. By its start: every event of that record.
  OPENED_BY = { "door_setting_" => "door", **%w[ extension_enabled extension_disabled extension_installed extension_reinstalled extension_updated extension_removed extension_skills_accepted extension_reads_accepted ].index_with("extension"),
    **%w[ extension_egress_ extension_credential_ ].index_with("network"), "source_" => "source", "repository_" => "repository", "access_token_" => "agent", "harness_" => "agent", "device_" => "device", "question_" => "rule",
    "approval_" => "approval", "memory_setup_" => "memory_setup", "preference_auto_sync_changed" => "auto_sync", "preference_backup_changed" => "backup_settings", "preference_agent_limits_changed" => "agent_limits",
    "preference_developer_mode_" => "developer_mode" }.freeze
  # Those that open nothing: a record's, how the app looks, and Brain's own work. A watched link's source is the opening. The phone's
  # way is a file of the data folder, which no copy has, and stands only while its extension is on (Phone::Way).
  OPENS_NOTHING = %w[ area_ artifact_ attempt_ conversation_ decision_ deliverable_ doc_ evidence_ export_ extension_phone_way_ extension_record_ focus_ goal_ health_ narrative_ opportunity_ original_ person_ process_
    profile_ project_ proposal_ restore_ run_ setup_extensions_ setup_given shift_ task_ uninstall_ update_ win_ preference_agent_yes_refused preference_export_folder_changed preference_letter_keys_changed preference_login_start_changed preference_number_keys_changed preference_theme_changed ].freeze
  SETTINGS_OPEN = { "settings.door_" => "door", "settings.source_" => "source", "settings.repository_" => "repository", "settings.auto_sync_" => "auto_sync",
    "settings.developer_mode_" => "developer_mode", "settings.credential_set" => "memory_setup", "settings.rule_withdraw" => "rule", "settings.extension_" => "extension", "settings.native_off" => "extension" }.freeze
  SETTINGS_OPEN_NOTHING = %w[ settings.area_ settings.egress settings.letter_keys_set settings.number_key_ settings.phones settings.profile_ settings.shift_ settings.show settings.theme_set settings.update_check ].freeze
  # Every yes-or-no column that is a switch of his, and those that are not.
  SWITCHES = { "door_settings.enabled" => "door", "extensions.enabled" => "extension", "sources.enabled" => "source", "preferences.developer_mode" => "developer_mode",
    "memory_setups.mental_models" => "memory_setup" }.freeze
  NO_SWITCH = %w[ people.owner opportunities_opportunities.ice_suggested doc_links.watch originals.reference harnesses.mcp_registered harnesses.cli_installed
    harnesses.hook_installed harnesses.skill_installed tasks.due_suggested tasks.parked egress_entries.allowed questions.free ].freeze

  test "speaks of every table once: counted, said together, or left out for a reason" do
    core = PLAN::COUNTED + PLAN::TOGETHER.values.flatten + PLAN::LEFT_OUT.values.flatten
    extensions = Brain::Extensions.registry.entries(:record_type).map { Extension::RecordTable.new(it).name }
    tables = connection.tables.grep_v(/\Asearch_records_/) - %w[ schema_migrations ar_internal_metadata ]

    assert_equal core.uniq, core
    assert_equal tables.sort, (core | extensions).sort
    (PLAN::COUNTED + PLAN::TOGETHER.values.flatten + extensions).each do |table|
      written = Backup::Restore::Side::WRITTEN_ONCE.include?(table) ? [] : %w[ updated_at ]
      assert_empty %w[ id created_at ] + written - connection.columns(table).map(&:name), table
    end
  end

  test "has words for each, and knows every type the history speaks of" do
    PLAN::COUNTED.each { assert I18n.exists?("restores.gate.records.#{it}.one"), it }
    [ *PLAN::TOGETHER.keys, "appearance", "sources", "others" ].each { assert I18n.exists?("restores.gate.together_names.#{it}"), it }
    kinds.each { assert I18n.exists?("restores.openings.#{it}"), it }

    Rails.application.eager_load!
    # What Brain ships: other tests of this process define records of their own.
    shipped = %w[ app/ extensions/ ].map { Rails.root.join(it).to_s }
    types = ApplicationRecord.descendants.reject(&:abstract_class?).select { it.include?(Eventable) && it.name && Object.const_source_location(it.name)&.first.to_s.start_with?(*shipped) }.map(&:table_name)
    assert_empty %w[ tasks opportunities_opportunities ] - types
    assert_empty types - connection.tables
    assert_empty Dir[Rails.root.join("app/models/**/*.rb")].flat_map { File.read(it).scan(/eventable_type: ([A-Z][\w:]+)\.name/) }.flatten - PLAN::NO_RECORD
  end

  test "keeps every switch he has: by the events that change one, the commands, and the columns" do
    assert_covered EventActions.all, OPENED_BY, OPENS_NOTHING
    assert_covered Brain::Commands::Catalog.entries.map(&:name).grep(/\Asettings\./), SETTINGS_OPEN, SETTINGS_OPEN_NOTHING
    booleans = connection.tables.flat_map { |table| connection.columns(table).select { it.type == :boolean }.map { "#{table}.#{it.name}" } }
    assert_equal booleans.sort, (SWITCHES.keys + NO_SWITCH).sort
    assert_equal kinds.sort, (OPENED_BY.values + SWITCHES.values).uniq.sort
  end

  private
    def connection = ApplicationRecord.connection

    # One of each, as the table reads them.
    def kinds
      @kinds ||= begin
        DoorSetting.find_or_create_by!(door: "backup").then { Approval.create!(approvable: it, presence: "owner", via: "ui") }
        Extension.find_or_create_by!(name: "hindsight") { it.version = "1.0.0" }.update!(enabled: true)
        acting_as(:owner) { Extension.find_by!(name: "hindsight").send(:track_event, :egress_allowed, particulars: { declaration: "cobertura" }) }
        Source.create!(kind: "slack", key: "cobertura", window: "7d")
        Repository.create!(path: "/srv/cobertura-demo")
        AccessToken.create!(name: "agente-demo", scopes: %w[ read ])
        Device.create!(status: "autorizado", name: "Celular da bancada", kind: "iphone", session_digest: "a" * 64, session_ends_at: 1.day.from_now)
        run = Run.create!(kind: "question_resume", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "harness" => harnesses(:claude_code).id })
        question = Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Read", detail: nil) ], run:).sole
        Current.set(presence: "owner", via: "ui") { question.respond(answer: Question::ALLOW_ALWAYS) }
        Preference.current.tap { it.auto_sync = { "enabled" => true } }.save!
        Backup::Restore::Side.live.openings.keys.map { it.split(":").first }.uniq
      end
    end

    def assert_covered(names, opening, nothing)
      assert_empty names.reject { |name| [ *opening.keys, *nothing ].one? { name.start_with?(it) } }, "in Backup::Restore::Side#openings, or here as opening nothing"
      assert_empty opening.values - kinds
    end
end
