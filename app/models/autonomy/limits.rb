# What an agent may bring to Brain in the owner's name (D-14, P4-16): one switch for each thing that asks for his yes. On, a yes of his
# that an agent relays (`quote`) is heard, and allows what Autonomy::Policy allows a relay, never more. Off, it is not, and he does it in Brain.
#
# Each switch names the commands it answers for. A fact goes without one only when it says why it takes back nothing he decided
# (`owner_word`, in words): of one that could, only that part needs his yes, so an agent goes on doing the rest alone. An extension that is
# not Brain's has one for each thing it writes, for its reason is only its own claim. test/integration/agent_limits_catalog_test.rb holds
# the list to the catalog. A command that needs his yes and no switch names, a new one or a stranger's, has one of its own, which starts off.
#
# `acts` are the event actions a switch answers for, and `runs` the kinds of live job, for a yes that comes by another command: an undo,
# an accepted proposal, a job taken up again (Autonomy::Policy.authorize_carried). A name that ends in `_` is of every action it begins.
# `rule_grant` has no command of its own: it is what one answer to a question does (Question::Answerable).
#
# How each starts is said here, by what a mistaken yes would cost: `back`, what stays in Brain, touches one thing and one click puts right,
# starts on, and the rest off. Only what he changed is kept (Preference::AgentLimits).
module Autonomy::Limits
  # What a yes that was a mistake would cost him, in the drawing's order (P-24); of what no switch names, nobody said.
  STAKES = %i[ back plan many brain gone outside unsaid ].freeze

  Switch = Data.define(:key, :group, :stake, :commands, :acts, :runs, :declaration) do
    def initialize(key:, group:, stake:, commands:, acts: [], runs: [], declaration: nil) = super

    def starts_on? = stake == :back
    def on?(choices = Preference.current.agent_limits) = choices.fetch(key, starts_on?)

    # Its words: Brain's own, or what the command says of itself.
    def name = declaration ? summary : words(:name)
    def when_on = declaration ? I18n.t("agent_limits.unknown.on") : words(:on)
    def when_off = declaration ? I18n.t("agent_limits.unknown.off") : words(:off)

    private
      # Brain writes its own sentence, and that of a declarative package's command, with the package's words quoted in it. Any other is a
      # stranger's whole.
      def summary
        line = AgentText::Cleaning.line(declaration.summary).delete_suffix(".").truncate(120, omission: "…")
        declaration.owner == "core" || Brain::Extensions.registry.packages.key?(declaration.owner) ? line : "“#{line}”"
      end

      def words(part) = I18n.t(part, scope: "agent_limits.switches.#{key}")
  end

  SWITCHES = [].tap do |list|
    switch = ->(key, group, stake, commands, **rest) { list << Switch.new(key: key.to_s, group:, stake:, commands:, **rest) }

    switch.(:task_close, :tasks, :back, %w[ actions.close ], acts: %w[ task_closed ])
    switch.(:task_due, :tasks, :back, %w[ actions.confirm_due actions.update actions.open ], acts: %w[ task_due_ task_updated task_opened task_blocked task_unblocked task_noted task_note_removed task_involved task_uninvolved ])
    switch.(:task_park, :tasks, :back, %w[ actions.park actions.unpark actions.move ], acts: %w[ task_parked task_unparked ])
    switch.(:task_drop, :tasks, :back, %w[ actions.drop ], acts: %w[ task_dropped ])
    switch.(:task_reopen, :tasks, :back, %w[ actions.reopen ], acts: %w[ task_reopened ])
    switch.(:task_merge, :tasks, :back, %w[ actions.merge ], acts: %w[ task_merged task_unmerged ])
    switch.(:focus_arrange, :tasks, :back, %w[ focus.move focus.take_out ], acts: %w[ focus_rearranged ])

    switch.(:proposal_accept, :review, :back, %w[ proposals.accept ], acts: %w[ proposal_accepted ])
    switch.(:proposal_reject, :review, :back, %w[ proposals.reject ], acts: %w[ proposal_rejected proposal_reopened ])
    switch.(:question_answer, :review, :back, %w[ questions.answer questions.retract_answer ], acts: %w[ question_answered question_answer_retracted ])
    switch.(:proposal_batch, :review, :many, %w[ review.accept_batch ])
    switch.(:question_resume, :review, :gone, %w[ questions.resume ], runs: %w[ question_resume ])
    switch.(:rule_grant, :review, :outside, [])

    switch.(:decision_replace, :decisions, :back, %w[ decisions.supersede decisions.add ], acts: %w[ decision_made decision_superseded decision_reinstated ])
    switch.(:owner_word_undo, :decisions, :many, %w[ events.undo people.update people.alias docs.link docs.unlink deliveries.record deliveries.revise
      inbox.discard inbox.archive inbox.artifact_write settings.area_update actions.not_dup questions.drop focus.plan
      opportunities.add opportunities.update opportunities.rename processes.add processes.update reports.generate reports.comment ],
      acts: %w[ win_withdrawn approval_granted approval_withdrawn ])

    switch.(:plan_add, :plan, :plan, %w[ plan.add_goal plan.add_project ], acts: %w[ goal_added project_added ])
    switch.(:plan_revise, :plan, :plan, %w[ plan.revise_goal plan.revise_project ], acts: %w[ goal_revised project_revised ])
    switch.(:plan_close, :plan, :plan, %w[ plan.close_goal plan.close_project ])
    switch.(:plan_remove, :plan, :plan, %w[ plan.remove_goal plan.remove_project ], acts: %w[ goal_removed project_removed ])
    switch.(:plan_progress, :plan, :back, %w[ plan.declare_progress plan.retract_progress ], acts: %w[ goal_progress_ project_progress_ ])
    switch.(:deliverable_change, :plan, :back, %w[ plan.set_deliverable plan.add_deliverable plan.revise_deliverable ], acts: %w[ deliverable_ ])

    switch.(:opportunity_stage, :portfolio, :back, %w[ opportunities.status ], acts: %w[ opportunity_status_changed ])
    switch.(:opportunity_score, :portfolio, :back, %w[ opportunities.score ], acts: %w[ opportunity_scored ])
    switch.(:opportunity_promote, :portfolio, :plan, %w[ opportunities.promote ], acts: %w[ opportunity_promoted ])
    switch.(:process_retire, :portfolio, :back, %w[ processes.retire processes.reinstate ], acts: %w[ process_retired process_reinstated ])

    switch.(:file_copy, :documents, :back, %w[ inbox.capture ])
    switch.(:file_move, :documents, :outside, %w[ inbox.move ])
    switch.(:inbox_read, :documents, :back, %w[ inbox.agent_run ], runs: %w[ inbox_dump ])
    switch.(:note_edit, :documents, :back, %w[ inbox.note_update ], acts: %w[ original_note_edited ])
    switch.(:export_file, :documents, :back, %w[ doors.export ], acts: %w[ export_exported export_redone export_undone export_refreshed ])

    switch.(:person_merge, :people, :many, %w[ people.merge ], acts: %w[ person_merged person_unmerged ])

    switch.(:profile_change, :routine, :brain, %w[ settings.profile_update settings.profile_apply settings.profile_discard settings.profile_propose ], acts: %w[ profile_ ])
    switch.(:shift_change, :routine, :back, %w[ settings.shift_add settings.shift_remove ], acts: %w[ shift_ ])
    switch.(:auto_sync_now, :routine, :back, %w[ settings.auto_sync_run ], runs: %w[ auto_sync ])
    switch.(:auto_sync_schedule, :routine, :brain, %w[ settings.auto_sync_update settings.auto_sync_time_add settings.auto_sync_time_remove ], acts: %w[ preference_auto_sync_changed ])
    switch.(:look_change, :routine, :back, %w[ settings.theme_set settings.number_key_set settings.number_key_reset settings.letter_keys_set ],
      acts: %w[ preference_theme_changed preference_number_keys_changed preference_letter_keys_changed ])

    switch.(:source_change, :memory, :brain, %w[ settings.source_add settings.source_update settings.source_remove ], acts: %w[ source_added source_revised source_removed ])
    switch.(:repository_change, :memory, :brain, %w[ settings.repository_add settings.repository_remove ], acts: %w[ repository_added repository_removed ])
    switch.(:conversation_rename, :memory, :back, %w[ memory.conversation_rename ], acts: %w[ conversation_renamed ])
    switch.(:conversation_delete, :memory, :gone, %w[ memory.conversation_delete ], acts: %w[ conversation_discarded conversation_restored ])
    switch.(:memory_care, :memory, :back, %w[ memory.sync memory.slot_test memory.repair ], runs: %w[ memory_sync memory_slot_test memory_verify memory_repair memory_repair_ decider_verify decider_repair_ ])
    switch.(:run_control, :memory, :back, %w[ runs.cancel runs.resume runs.retry ], acts: %w[ run_canceled ], runs: %w[ demo ])
    switch.(:health_fix, :memory, :brain, %w[ health.fix health.fix_safe ], acts: %w[ health_ ])
    switch.(:memory_pages, :memory, :gone, %w[ memory.models_refresh memory.models_sync memory.mental_models_set ])
    switch.(:memory_service, :memory, :gone, %w[ memory.mode_set memory.provider_set settings.credential_set ], runs: %w[ memory_install memory_apply decider_install decider_stop ])
    switch.(:memory_rebuild, :memory, :gone, %w[ memory.rebuild ], runs: %w[ memory_rebuild memory_renew ])
    switch.(:memory_update, :memory, :gone, %w[ memory.update ], runs: %w[ memory_update ])

    switch.(:developer_mode, :extensions, :brain, %w[ settings.developer_mode_on ], acts: %w[ preference_developer_mode_enabled ])
    switch.(:extension_on, :extensions, :brain, %w[ settings.extension_on ], acts: %w[ extension_enabled ])

    switch.(:calendar_send, :doors, :outside, %w[ focus.apply focus.remove ], acts: %w[ focus_sent focus_put_back focus_cleared ])
    switch.(:drive_document, :doors, :outside, %w[ doors.export_send ], acts: %w[ export_drive_asked export_drive_approved ])
    switch.(:drive_folder, :doors, :outside, %w[ opportunity_drive.make opportunity_drive.remove ])
    switch.(:drive_folder_change, :doors, :outside, %w[ opportunity_drive.rename opportunity_drive.rename_over opportunity_drive.rename_back opportunity_drive.close opportunity_drive.reopen ])
    switch.(:drive_page, :doors, :outside, %w[ opportunity_drive.page_make opportunity_drive.page_sync opportunity_drive.page_add_rows
      opportunity_drive.page_suggest opportunity_drive.page_remove opportunity_drive.copy_make opportunity_drive.copy_remove ])
    switch.(:drive_later, :doors, :back, %w[ opportunity_drive.later opportunity_drive.bring_back opportunity_drive.leave_line opportunity_drive.bring_line_back ], acts: %w[ door_setting_closing_ door_setting_line_ ])
    switch.(:drive_folders_stop, :doors, :back, %w[ opportunity_drive.sync_stop ])
    switch.(:drive_give_up, :doors, :back, %w[ doors.export_drop ], acts: %w[ export_drive_dropped ])
    switch.(:door_open, :doors, :brain, %w[ settings.door_on ], acts: %w[ door_setting_enabled ])
    switch.(:backup_now, :doors, :back, %w[ doors.backup ], runs: %w[ backup ])
    switch.(:backup_off, :doors, :brain, %w[ settings.door_off ])
  end.freeze

  GROUPS = SWITCHES.map(&:group).uniq.freeze
  BY_COMMAND = SWITCHES.flat_map { |switch| switch.commands.map { [ it, switch ] } }.to_h.freeze
  # What takes back a fact of his that no switch of its own names.
  TAKES_BACK = SWITCHES.find { it.key == "owner_word_undo" }
  # "Liberar sempre": what the agent may do from then on, outside Brain too.
  GRANTS_RULE = SWITCHES.find { it.key == "rule_grant" }

  class << self
    # Every switch there is, with those of the commands no switch names (`unknown`), by group.
    def all = SWITCHES + unknown
    def by_group = all.group_by(&:group)
    def find(key) = all.find { it.key == key }

    # The switch a command answers to, or nil for one that needs no yes of his, or takes none from an agent.
    def of(declaration)
      BY_COMMAND[declaration.name] || (alone(declaration) if asks_him?(declaration))
    end

    # The same by the command's name: nil for one that is not there now, as when its extension is off or gone.
    def of_command(name) = BY_COMMAND[name] || unknown.find { it.commands.include?(name) }

    # The one an event's action answers to, by the class its verb has: any fact is at least his word taken back.
    def of_act(action, kind: "fact") = named(:acts, action) || (TAKES_BACK if kind.to_s == "fact")

    # The one a live job answers to: its own command's, where it says which started it.
    def of_run(run) = BY_COMMAND[run.arguments["command"]] || named(:runs, run.kind)

    # Every one off, as what is kept of him has it: what holds when nobody can tell what he chose.
    def closed = SWITCHES.select(&:starts_on?).to_h { [ it.key, false ] }

    # Whether an agent needs his yes to a command, and may bring it.
    def asks_him?(declaration)
      !declaration.read? && declaration.refused_voice("relay").nil? && !(declaration.kind == "fact" && harmless?(declaration))
    end

    private
      # A fact that says why it takes nothing of his back, in words of Brain's own or of an extension's that ships with it.
      def harmless?(declaration)
        declaration.owner_word.is_a?(String) && (declaration.owner == "core" || Brain::Extensions.registry.manifest(declaration.owner)&.official? == true)
      end

      def unknown
        Brain::Commands::Catalog.declarations(ExtensionCommand.all).filter_map { of(it) if BY_COMMAND.exclude?(it.name) }
      end

      # An extension's is of that installation of it: one removed and brought back is another, and starts off again.
      def alone(declaration)
        row = Extension.where(name: declaration.owner).pick(:id) unless declaration.owner == "core"
        Switch.new(key: [ declaration.name, row ].compact.join("#"), group: :extensions, stake: :unsaid, commands: [ declaration.name ], declaration:)
      end

      def named(list, name)
        SWITCHES.find { |switch| switch.public_send(list).any? { it.end_with?("_") ? name.to_s.start_with?(it) : it == name.to_s } }
      end
  end
end
