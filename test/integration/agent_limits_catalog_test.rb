require "test_helper"

# The switches of Limites dos agentes against what there is to bring (D-14, P4-16): a command that needs the owner's yes and has no switch, a
# switch of a command that is gone, or a verb of his that an undo could carry past them, is found here.
class AgentLimitsCatalogTest < ActiveSupport::TestCase
  Limits = Autonomy::Limits

  # Verbs of his that no agent brings by any way, each by why: no relay is let past the model.
  HIS_IN_PERSON = {
    "access_token_" => "what an agent may do at all is his, on Agentes", "device_" => "his phones", "restore_" => "a copy put back", "uninstall_" => "the machine",
    "update_" => "the version, on its page", "harness_" => "connecting an agent", "setup_" => "the guided setup", "extension_" => "installing and removing",
    "preference_agent_limits_changed" => "these very switches", "preference_backup_changed" => "where the copies go", "preference_export_folder_changed" => "a path",
    "preference_login_start_changed" => "the machine", "goal_folder_" => "a path", "memory_setup_" => "undone by no agent: the setup is asked again by its command",
    "run_" => "by the job's own kind (Autonomy::Limits.of_run)", "attempt_" => "by what it sends", "person_introduced" => "who he is", "question_" => "a rule of an agent's",
    "door_setting_" => "each send has its own Desfazer, by its command", "goal_export_folder_changed" => "a path", "person_renamed" => "who he is",
    "area_" => "Perfil's own", "proposal_reopened" => "with the refusal it takes back"
  }.freeze

  test "every command that needs his yes has one switch, and every switch a command there is" do
    needing = declarations.select { Limits.asks_him?(it) }.map(&:name)

    assert_empty needing - Limits::BY_COMMAND.keys, "place each under its subject in Autonomy::Limits"
    assert_empty Limits::BY_COMMAND.keys - needing, "gone, or no yes is asked for it"
    assert_equal Limits::BY_COMMAND.size, Limits::SWITCHES.sum { it.commands.size }
    assert_equal Limits::SWITCHES.map(&:key).uniq.size, Limits::SWITCHES.size
    assert_equal Limits::SWITCHES, Limits.all
  end

  test "starts on only what one click puts right" do
    assert_equal 60, Limits::SWITCHES.size
    assert_equal 30, Limits::SWITCHES.count(&:starts_on?)
    assert_empty Limits::SWITCHES.select(&:starts_on?).flat_map(&:commands).select { |name| declarations.find { it.name == name }.kind == "door" } - %w[ doors.backup doors.export_drop ]
    assert_empty Limits::SWITCHES.map(&:stake).uniq - Limits::STAKES
  end

  test "each has its words, its subject and what it costs" do
    Limits::SWITCHES.each do |switch|
      [ switch.name, switch.when_on, switch.when_off ].each { assert_no_match(/translation missing/i, it, switch.key) }
      assert I18n.exists?("agent_limits.groups.#{switch.group}"), switch.key
      assert switch.starts_on? || I18n.exists?("agent_limits.stakes.#{switch.stake}"), switch.key
    end
    assert_equal Limits::SWITCHES.map(&:key).sort, I18n.t("agent_limits.switches").keys.map(&:to_s).sort
  end

  test "a verb of his that an undo could carry answers to a switch, or is his in person" do
    Rails.application.eager_load!
    acts = ApplicationRecord.descendants.select { it.include?(Eventable) && shipped?(it) }.flat_map { |type|
      type.declared_acts.reject { |_, act| act.kind == "fact" }.map { |verb, act| [ "#{type.event_prefix}_#{verb}", act.kind ] }
    }.uniq

    assert_operator acts.size, :>, 60
    left = acts.reject { |action, kind| Limits.of_act(action, kind:) || HIS_IN_PERSON.keys.any? { |start| action.start_with?(start) } }
    assert_empty left.map(&:first)
    named = Limits::SWITCHES.flat_map(&:acts)
    all = EventActions.all
    assert_empty named.reject { |name| name.end_with?("_") ? all.any? { it.start_with?(name) } : all.include?(name) }, "no event has it"
  end

  test "a job an agent may take up again answers to a switch" do
    shipped = Run.kinds.reject { |kind, definition| definition.in_person? || definition.as == "fact" || kind.to_s.start_with?("test_") }
    sent = %w[ calendar_send folder_send page_send copy_send export_send ]

    without = shipped.keys.map(&:to_s).reject { Limits.of_run(Run.new(kind: it, arguments: {})) }
    assert_equal sent.sort, without.sort, "a send answers by its own command, kept with it"
    assert_equal "calendar_send", Limits.of_run(Run.new(kind: "calendar_send", arguments: { "command" => "focus.apply" })).key
  end

  test "one that no switch names has its own, off, with a stranger's words cleaned" do
    I18n.backend.store_translations(:"pt-BR", limits_probe: "Envia a \u202Efornada\e[31m\n<b>de hoje</b>" + "a" * 200)
    declaration = declarations.find { it.name == "actions.close" }.with(name: "padaria.enviar", owner: "padaria_demo", summary_key: "limits_probe")
    switch = Limits.of(declaration)

    assert_equal [ "padaria.enviar", :extensions, false ], [ switch.key, switch.group, switch.on?({}) ]
    assert_no_match(/[\u202E\e\n]/, switch.name)
    assert_operator switch.name.length, :<=, 125
    row = Extension.create!(name: "padaria_demo", version: "1.0.0")
    assert_equal "padaria.enviar##{row.id}", Limits.of(declaration).key, "one installed again starts off again"
  end

  private
    def declarations = @declarations ||= Brain::Commands::Catalog.declarations(ExtensionCommand.all)

    def shipped?(type)
      type.name && %w[ app/ extensions/ ].any? { |root| Object.const_source_location(type.name)&.first.to_s.start_with?(Rails.root.join(root).to_s) }
    end
end
