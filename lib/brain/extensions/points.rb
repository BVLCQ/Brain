module Brain
  module Extensions
    # The registry of points as one extension sees it: its engine's `register_points(ext)` receives one, and each call
    # registers under that extension's name, with the rules the point inherits (spec/11 §3). The points other phases
    # build (skills, doors, health checks…) are open slots for now; each phase adds its rules when it lands.
    class Points
      PREFIX = /\A[A-Z]{2,10}\z/
      COMMAND = /\A[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+\z/
      LOCALE_KEY = /\A[a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+\z/
      PATH = %r{\A(?:/[a-z0-9_-]+)+\z}
      CONSTANT = /\A[A-Z][A-Za-z0-9_]*(?:::[A-Z][A-Za-z0-9_]*)*\z/
      IMPORT_TYPE = /\A[a-z_]+\.[a-z_]+\z/

      # ADR-0003's classes, plus reads; and the gate kinds of spec/03 §1.
      KINDS = %w[ read fact autonomous owner_act door ].freeze
      GATES = %w[ none confirm exact_payload structural reason typed_consent ].freeze

      attr_reader :manifest

      def initialize(registry, manifest)
        @registry = registry
        @manifest = manifest
      end

      # A model and its code prefix (R13): declared in the manifest's records, and never a prefix already taken.
      def record_type(name, model:, prefix:)
        name = name.to_s
        refuse :record_undeclared, field: "records", record: name unless manifest.records.include?(name)
        refuse :prefix_invalid, field: "prefix", prefix: prefix.to_s unless prefix.is_a?(String) && PREFIX.match?(prefix)
        if (owner = @registry.prefix_owner(prefix))
          refuse :prefix_taken, field: "prefix", prefix:, owner:
        end

        register :record_type, name, model: model.to_s, prefix:
      end

      # An action in the catalog (spec/03 §1). A command that writes declares its undo, or why it has none (R11). It is
      # named under the extension, so it never stands in for a Core command or another extension's; and a door shows
      # the owner its exact payload (R7): the catalog lets no extension lower a Core gate.
      def command(name, summary:, kind:, gate: "none", inverse: nil, irreversible: nil)
        unless COMMAND.match?(name.to_s) && LOCALE_KEY.match?(summary.to_s) && KINDS.include?(kind) && GATES.include?(gate) &&
            (inverse.nil? || COMMAND.match?(inverse.to_s))
          refuse :command_invalid, field: "command", command: name.to_s
        end
        refuse :command_foreign, field: "command", command: name.to_s unless name.to_s.start_with?("#{manifest.name}.")
        refuse :door_gate, field: "gate", command: name.to_s if kind == "door" && gate != "exact_payload"
        refuse :command_undo, field: "inverse", command: name if kind != "read" && inverse.present? == irreversible.present?

        register :command, name, summary:, kind:, gate:, inverse:, irreversible:
      end

      # An entry in the nav registry: a locale key for its label, and a path inside the app.
      def nav_item(key, label:, path:)
        unless Manifest::KEY.match?(key.to_s) && LOCALE_KEY.match?(label.to_s) && PATH.match?(path.to_s)
          refuse :nav_item_invalid, field: "nav_item", key: key.to_s
        end

        register :nav_item, key.to_s, label:, path:
      end

      # Hears the Core's events with this action (spec/11 §5.3). The handler is a class of the extension's own, called
      # with an Event once the change commits.
      def subscribe(action, to:)
        unless Manifest::KEY.match?(action.to_s) && own_class?(to)
          refuse :subscription_invalid, field: "subscription", action: action.to_s, to: to.to_s
        end

        register :subscription, "#{action} #{to}", action: action.to_s, to: to.to_s
      end

      # This extension's implementation of the memory contract (MemoryProvider, spec/05 §4): a class of its own that
      # answers `recall`. One per extension; the loader requires the manifest to provide `memory.recall`.
      def memory_provider(key, provider:)
        unless Manifest::KEY.match?(key.to_s) && own_class?(provider) && @registry.memory_provider_of(manifest.name).nil?
          refuse :memory_provider_invalid, field: "memory_provider", key: key.to_s
        end

        register :memory_provider, key.to_s, provider: provider.to_s
      end

      # How `brain2_import` writes this extension's Brain 2 records (spec/09): a class of its own, called with the
      # ImportRecords of the Brain 2 event types it accepts. One per extension, found by the extension's name; a type may
      # be accepted by more than one extension's entry.
      def import_entry(key, to:, types:)
        unless Manifest::KEY.match?(key.to_s) && own_class?(to) && import_types?(types) && @registry.import_entry_of(manifest.name).nil?
          refuse :import_entry_invalid, field: "import_entry", key: key.to_s
        end

        register :import_entry, key.to_s, to: to.to_s, types: types.map { -it }.freeze
      end

      (Registry::POINTS - %i[ record_type command nav_item subscription memory_provider import_entry ]).each do |point|
        define_method(point) { |key, **attributes| register(point, key.to_s, **attributes) }
      end

      private
        # A class name inside the extension's own namespace, never the Core's or another extension's.
        def own_class?(name)
          CONSTANT.match?(name.to_s) && name.to_s.start_with?("#{namespace}::")
        end

        def namespace
          manifest.name.camelize
        end

        def import_types?(types)
          types.is_a?(Array) && types.any? && types.all? { it.is_a?(String) && IMPORT_TYPE.match?(it) } && types.uniq.size == types.size
        end

        def register(point, key, **attributes)
          @registry.register(point, extension: manifest.name, key:, **attributes)
        end

        def refuse(reason, field:, **values)
          raise Refused.new(reason, field:, extension: manifest.name, **values)
        end
    end
  end
end
