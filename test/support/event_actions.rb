# Every event action Brain records, read from where each is declared rather than kept by hand: the Core's models' `acts`
# (test/static/undo_declared_test.rb holds every `track_event` to one), each Saúde fix and its undo, the models that
# write their events by hand (`HAND_DECLARED`, which Event::UndoableTest keeps complete by a scan of the models), and
# the events each official extension's manifest exports. A Brain 2 event (`v2_<type>`) is history, not an action.
module EventActions
  # The models that answer act_of by hand, not through Eventable's `acts`, and the events each records.
  HAND_DECLARED = { "Uninstall" => %w[ uninstall_started ], "Update::Apply" => %w[ update_started update_applied update_rolled_back update_failed ],
    "Backup::Restore" => %w[ restore_started restore_applied restore_rolled_back restore_failed restore_kept_closed restore_kept_deleted ],
    "Setup::Given" => %w[ setup_given setup_given_back ],
    "Setup::ExtensionChoices" => %w[ setup_extensions_chosen setup_extensions_taken_back ] }.freeze

  MODELS = Rails.root.join("app/models").to_s.freeze
  MANIFESTS = "extensions/*/extension.yml".freeze

  class << self
    def all
      (core + health + HAND_DECLARED.values.flatten + extensions).uniq.sort
    end

    # The Core's models' declared verbs, as their events name them (`task_closed`).
    def core
      Rails.application.eager_load!
      ApplicationRecord.descendants.select { core_model?(it) }.flat_map do |model|
        model.declared_acts.keys.map { "#{model.event_prefix}_#{it}" }
      end
    end

    # A fix's event, and its undo's for a fix that has one (Health::Fix.track).
    def health
      Health::Fix.registry.flat_map { |check, fix| [ "health_#{check}_repaired", ("health_#{check}_undone" if fix.act.undo) ].compact }
    end

    def extensions
      Dir[Rails.root.join(MANIFESTS)].flat_map { YAML.load_file(it).dig("exports", "events") || [] }
    end

    private
      def core_model?(model)
        model.name && !model.abstract_class? && model.include?(Eventable) &&
          Object.const_source_location(model.name)&.first.to_s.start_with?(MODELS)
      end
  end
end
