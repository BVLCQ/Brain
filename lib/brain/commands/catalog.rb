module Brain
  module Commands
    # The command catalog (spec/03 §1, ADR-0002): every declared command, joined with the route that serves it. It is
    # built from the controllers and the routes each time, never kept by hand, so it cannot drift from either. Only the
    # Core's own controllers are read: a controller defined by a test declares commands that work, and stays out of the
    # catalog. An extension's commands enter through its registry (`ExtensionCommand`), with their owner, while the
    # extension is on (P3-02).
    module Catalog
      class DuplicateName < StandardError; end

      # A record's code or id in a path (`TASK-0902`, `PROJ-91`, an event's number): nothing that could reach another path.
      SEGMENT = /\A[A-Za-z0-9](?:[A-Za-z0-9_-]|\.(?!\.)){0,99}\z/

      Entry = Data.define(:declaration, :verb, :path) do
        delegate :name, :kind, :gate, :inverse, :example, :owner, :summary, :presence, :schema, to: :declaration

        def irreversible = declaration.irreversible_reason
        def ui = declaration.ui_note

        # The params its path names (`/tarefas/:task_id/conclusao` takes `task_id`), which a call gives beside the rest.
        def path_params
          path.scan(/:(\w+)/).flatten
        end

        # Its JSON path with the record filled in from the params, checked to reach this command's own controller action:
        # a code that tried to reach another path is refused before anything is dispatched. An extension command's needs
        # no lookup (P3-02): its address is the catch-all route whose constraint is the registry, and the registry holds
        # it only while the command is routed — the dispatch answers through the command layer's own refusals.
        def json_path(params)
          return "#{path}.json" if declaration.controller_path == "extension_commands"

          filled = path.gsub(/:(\w+)/) { segment(params, $1) } + ".json"
          routed = Rails.application.routes.recognize_path(filled, method: verb)

          if routed.values_at(:controller, :action, :format) == [ declaration.controller_path, declaration.action, "json" ] &&
              path_params.all? { routed[it.to_sym].to_s == params[it].to_s }
            filled
          else
            raise Brain::Error::NotFound
          end
        rescue ActionController::RoutingError
          raise Brain::Error::NotFound
        end

        def as_json(*)
          { "name" => name, "owner" => owner, "method" => verb, "path" => path, "summary" => summary, "kind" => kind,
            "gate" => gate, "requires" => declaration.required_scope, "presence" => presence, "schema" => schema,
            "inverse" => inverse, "irreversible" => irreversible, "example" => example, "ui" => ui }
        end

        private
          def segment(params, field)
            raise Brain::Error::Usage.new(I18n.t("brain.errors.param_missing", field:), field:) unless params.key?(field)

            value = params[field]
            unless (value.is_a?(String) || value.is_a?(Integer)) && SEGMENT.match?(value.to_s)
              raise Brain::Error::Usage.new(I18n.t("mcp.errors.path_param", field:), field:)
            end

            value.to_s
          end
      end

      # Where `bin/rails commands:snapshot` writes the catalog, and the test that compares it reads it.
      SNAPSHOT = "test/snapshots/command_catalog.json"

      ROOT = Rails.root.join("app/controllers").to_s.freeze

      class << self
        # The commands a route serves, by name: the Core's, and those of the extensions that are on.
        def entries
          extension = extension_entries
          declarations(extension).filter_map { |declaration| extension.find { it.declaration == declaration } || entry(declaration) }.sort_by(&:name)
        end

        # What `bin/rails commands:snapshot` writes: the Core's commands alone, so the contract the diff shows does not
        # depend on which extensions the machine has on.
        def snapshot
          { "commands" => entries.select { it.owner == "core" }.map(&:as_json) }
        end

        # Extension commands registered with no class to call: they are no route yet, so they stay out of the catalog.
        # Each extension task that serves one takes it off the list the parity test keeps.
        def unserved
          Brain::Extensions.registry.entries(:command).reject { it.attributes[:with] }.map(&:key).sort
        end

        def find(name)
          entries.find { it.name == name.to_s }
        end

        # Declared commands no route serves: a bug the parity test names.
        def orphans
          core_declarations.reject { entry(it) }
        end

        def declarations(extension = extension_entries)
          unique core_declarations + extension.map(&:declaration)
        end

        # A subclass inherits its parent's declarations, so the same one is dedupped; two that share a name are not the
        # same command (a Core one and an extension's included), and the catalog cannot say which one a caller means.
        def unique(declarations)
          declarations.uniq(&:itself).group_by(&:name).map do |name, same|
            raise DuplicateName, "#{name} is declared by #{same.map { "#{it.controller_path}##{it.action} (#{it.owner})" }.join(" and ")}" if same.many?

            same.first
          end
        end

        def as_json(*)
          { "commands" => entries.map(&:as_json) }
        end

        # An extension command's entry (P3-02, P4-12): the verb and address it declared, at the catch-all route whose
        # constraint is the registry itself. Its `json_path` needs no lookup: the route holds no segment of its own.
        def entry_of(command)
          Entry.new(declaration: command.declaration, verb: command.verb.upcase, path: command.path)
        end

        private
          def core_declarations
            load_controllers
            controllers.flat_map { it.command_declarations.values }
          end

          def extension_entries
            ExtensionCommand.served.map { Entry.new(declaration: it.declaration, verb: it.verb.upcase, path: it.path) }
          end

          def controllers
            ApplicationController.descendants.select do |controller|
              location = controller.name && Object.const_source_location(controller.name)&.first.to_s
              location.start_with?(ROOT)
            end
          end

          # Development and test load controllers on first use; a command's declaration runs when its class loads.
          def load_controllers
            Rails.autoloaders.main.eager_load_dir(ROOT) unless Rails.application.config.eager_load
          end

          def entry(declaration)
            route = Rails.application.routes.routes.find do
              it.defaults[:controller] == declaration.controller_path && it.defaults[:action] == declaration.action
            end

            Entry.new(declaration:, verb: route.verb, path: route.path.spec.to_s.delete_suffix("(.:format)")) if route
          end
      end
    end
  end
end
