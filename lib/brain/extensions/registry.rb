module Brain
  module Extensions
    # What the loaded extensions registered, by point (spec/11 §3). One process holds one registry; the Core reads it
    # for code prefixes (Codes), event subscribers (Event), memory providers (Memory::Router), import entries
    # (Brain::Extensions.import) and, as each subsystem lands, its own slot. A key is taken once per point, whoever took
    # it first: two extensions never share a command, a nav item or a record type.
    class Registry
      POINTS = %i[ record_type command nav_item page record_tab home_block jump_action review_item_kind skill routine
        source_kind door export_kind resource memory_provider health_check settings_panel wizard_step import_entry instance_import phone_way subscription ].freeze

      # Extension codes are padded like the Core's long ones (`OPP-0012`).
      CODE_WIDTH = 4

      Entry = Data.define(:point, :extension, :key, :attributes) do
        # A record type a package declares: every package's share one model and one table (ExtensionRecord), so neither says
        # whose a record is.
        def declared? = attributes.key?(:declared)
      end

      def initialize
        @manifests = {}
        @engines = {}
        @entries = POINTS.index_with { [] }
        @packages, @shipped = {}, {}
        @broken = {}
      end

      # The packages in the data folder that loaded, and those left out, by the name their card has (spec/11 §7).
      attr_reader :packages, :broken

      # A package by its name: one of the data folder's, or one that ships with Brain, which holds its name since its manifest was read
      # and is no stranger's (`packages`).
      def package(name) = packages[name.to_s] || @shipped[name.to_s]

      # A word of an extension's as a page says it: a stranger's package's in the quotation marks that say it is not Brain's.
      def worded(name, word) = packages.key?(name.to_s) ? "“#{word}”" : word

      def add_package(package)
        add(package.manifest) unless package.official?
        (package.official? ? @shipped : packages)[package.name] = package
        package.skills.each { register(:skill, extension: package.name, key: it.name, prompt: it) }
        package.types.each { register(:record_type, extension: package.name, key: it.name, model: "ExtensionRecord", table: "extension_records", prefix: it.prefix, declared: it) }
        points = Declarative::PackagePoints.new(self, package.manifest)
        package.commands.each { it.register(points, shown: package.screens&.commands.to_a.include?(it)) }
        package.templates.each { it.register(points) }
        package.screens&.register(points, address: package.address)
        package.routines.each { |name, command| register_routine(points, package, name, command) }
      end

      # An extension's title as a page says it: a package's in the quotation marks that say the word is not Brain's.
      def shown_title(name)
        worded(name, manifest(name)&.title || name.to_s)
      end

      def leave_out(left)
        broken[left.name] = left
      end

      def add(manifest, engine: nil)
        raise Refused.new(:name_taken, field: "name", extension: manifest.name) if @manifests.key?(manifest.name)

        @engines[manifest.name] = engine if engine
        @manifests[manifest.name] = manifest
      end

      def manifests
        @manifests.values
      end

      # Takes an extension out again, with everything it registered: a native one that failed after it began registering
      # (spec/11 §8) leaves nothing behind.
      def forget(name)
        name = name.to_s
        @manifests.delete(name)
        @engines.delete(name)
        @packages.delete(name)
        @shipped.delete(name)
        @entries.each_value { |entries| entries.reject! { it.extension == name } }
        @view_resolvers = nil
      end

      # The same registry with one extension taken out, as a copy: what another version of it is judged against, and what holds that version
      # in its place, while this one goes on answering (Extension::Shelf.exchange).
      def without(name) = dup.tap { it.forget(name) }

      def initialize_copy(other)
        super
        @manifests, @engines, @packages, @shipped, @broken = [ @manifests, @engines, @packages, @shipped, @broken ].map(&:dup)
        @entries = @entries.transform_values(&:dup)
      end

      def manifest(name)
        @manifests[name.to_s]
      end

      def engine(name)
        @engines[name.to_s]
      end

      def entries(point)
        @entries.fetch(point)
      end

      def register(point, extension:, key:, **attributes)
        if (taken = entries(point).find { it.key == key })
          raise Refused.new(:point_taken, field: point.to_s, extension:, key:, owner: taken.extension,
            point: Refused.text("extensions.points.#{point}"))
        end

        Entry.new(point:, extension:, key:, attributes: attributes.freeze).tap { entries(point) << it }
      end

      # The folders of the extensions' own views that the app does not already read, as resolvers built once: the Core
      # renders an extension's templates (P2-12), and an engine loaded after boot (a test-only extension) is not on the
      # app's view paths.
      def view_resolvers
        @view_resolvers ||= begin
          known = ActionController::Base.view_paths.map(&:to_s)
          @engines.values.flat_map { it.paths["app/views"].existent }.uniq.excluding(known).map { ActionView::FileSystemResolver.new(it) }
        end
      end

      # A command of the catalog by its name, whoever registered it.
      def command(name)
        entries(:command).find { it.key == name.to_s }
      end

      def code_widths
        entries(:record_type).to_h { [ it.attributes[:prefix], CODE_WIDTH ] }
      end

      # Who holds a code prefix already, as a refusal names it: the Core, an extension, or nobody (R13).
      def prefix_owner(prefix)
        if Codes::WIDTHS.key?(prefix)
          Refused.text("extensions.core")
        else
          record_type_with_prefix(prefix)&.extension
        end
      end

      # The record type numbered under a code prefix, if an extension registered one.
      def record_type_with_prefix(prefix)
        entries(:record_type).find { it.attributes[:prefix] == prefix }
      end

      # The record type a model is; nil for the one the packages share, whose records say it themselves.
      def record_type_of(model_name)
        entries(:record_type).find { it.attributes[:model] == model_name.to_s && !it.declared? }
      end

      # The memory provider an extension registered, if any (spec/05 §4).
      def memory_provider_of(extension)
        memory_providers.find { it.extension == extension.to_s }
      end

      # Every registered memory provider; the router asks the one whose extension is on.
      def memory_providers
        entries(:memory_provider)
      end

      # The entry `brain2_import` writes an extension's Brain 2 records through, if it has one (spec/09).
      def import_entry_of(extension)
        entries(:import_entry).find { it.extension == extension.to_s }
      end

      def subscribed?(action)
        subscriptions_to(action).any?
      end

      # The actions an extension hears, so it can catch up on those it missed while off (spec/11 §5.6).
      def actions_heard_by(extension)
        entries(:subscription).select { it.extension == extension.to_s }.map { it.attributes[:action] }.uniq
      end

      # Hands a committed event to each extension subscribed to its action, except those turned off (spec/11 §5.3,
      # §5.6). Each subscriber runs as its own extension (P1-17). A failing subscriber is reported and skipped: an
      # extension never undoes the Core's write.
      def deliver(event, skipping: [])
        hand event, subscriptions_to(event.action).reject { skipping.include?(it.extension) }
      end

      # Hands one extension an event it missed while it was off (spec/11 §5.6), and no one else.
      def catch_up(extension, event)
        hand event, subscriptions_to(event.action).select { it.extension == extension.to_s }
      end

      private
        # The step has the package's word for it, in a sentence of Brain's.
        def register_routine(points, package, name, command)
          label = I18n.t("extension_records.routine", label: package.texts.dig("routines", name), extension: package.manifest.title)
          I18n.backend.store_translations(I18n.default_locale, runs: { kinds: { auto_sync: { steps: { AutoSync.step_key(package.name, name).to_sym => label } } } })
          points.routine(name, with: Declarative::Command.name, command: command.key)
        end

        def subscriptions_to(action)
          entries(:subscription).select { it.attributes[:action] == action.to_s }
        end

        # The Core's hand-over: the subscriber acts as its own extension even when another one's write recorded the
        # event, so the identity the caller had is set aside first (acting_as refuses one extension taking another's).
        def hand(event, subscriptions)
          subscriptions.each do |entry|
            ::Current.set(actor_kind: nil, actor_name: nil) do
              Brain::Extensions.acting_as(entry.extension) { entry.attributes[:to].constantize.call(Event.from(event)) }
            end
          rescue StandardError => error
            Rails.error.report(error, handled: true, context: { extension: entry.extension, action: event.action.to_s })
          end
        end
    end
  end
end
