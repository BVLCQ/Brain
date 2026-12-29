module Brain
  module Extensions
    # Loads every extension under a root, one folder each (spec/11 §1): its manifest, its Rails engine, and the
    # points the engine registers. An official extension that breaks a rule stops the boot, so CI catches it.
    class Loader
      MANIFEST = "extension.yml"
      OFFICIAL_ROOT = Brain::Extensions::OFFICIAL

      def initialize(registry)
        @registry = registry
      end

      # Once every extension is in, their dependencies must resolve (spec/11 §5.2): a cycle, a missing requirement or a
      # range that cannot be met stops the boot too.
      def load(root)
        official = official?(root)
        packages, engines = Pathname(root).glob("*/#{MANIFEST}").sort.map(&:dirname).partition { official && Declarative.package?(it) }
        engines.each { load_extension(it, official:) }
        # Those of text files alone hold their names from here. They are judged against the Core's texts, which Rails reads after this at a
        # start (Declarative.register).
        packages.each { @registry.add(Manifest.parse(Declarative::StrictYaml.load(it.join(MANIFEST).read, file: MANIFEST).except("declarative"), official)) }
        Resolver.new(@registry.manifests).check
        Declarative.register_official(@registry) if packages.any? && ::Rails.application.initialized?
      end

      # One native local extension (spec/11 §8), never official, judged alone: its rules, then the whole graph with it in.
      # What it breaks raises, and the caller takes it out again (Brain::NativeExtensions.register), so one native that
      # fails never stops the boot nor takes another with it.
      def load_native(dir)
        load_extension(Pathname(dir), official: false)
        Resolver.new(@registry.manifests).check
      end

      private
        # Only the folder `extensions/` of this repository holds official extensions (R7): what a manifest may claim only
        # an official one is granted, so a root anywhere else (an installed or a test one) never is.
        def official?(root)
          Pathname(root).exist? && Pathname(root).realpath == Rails.root.join(OFFICIAL_ROOT).realpath
        end

        def load_extension(dir, official:)
          manifest = Manifest.load(dir.join(MANIFEST), official)
          refuse :folder_mismatch, manifest unless manifest.name == dir.basename.to_s

          engine = engine_of(manifest, dir)
          @registry.add(manifest, engine:)
          engine.register_points(Points.new(@registry, manifest, root: dir)) if engine.respond_to?(:register_points)
          register_doors(manifest)
          check_records(manifest)
          check_memory_provider(manifest)
        end

        # The doors an extension declares (N-07, spec/06 §2), registered with where they run, the tools their agent
        # may use and the actions' approval modes (the P4-12 hand-off: the consent carries this declaration's
        # fingerprint, DoorSetting#fingerprint). The Core runs them, so the runner reads the declaration from the
        # registry, never from the extension. A door's name is taken once (R13).
        def register_doors(manifest)
          manifest.doors.each do |door, fields|
            @registry.register(:door, extension: manifest.name, key: door, via: fields.fetch("via", "agent"),
              tools: fields.fetch("tools", []).freeze, approval: fields.fetch("approval", {}).freeze,
              **{ unattended: fields["unattended"].presence&.freeze, interactive_only: fields["interactive_only"].presence&.freeze }.compact)
          end
        end

        # `extensions/<name>/lib/<name>/engine.rb`, defining `<Name>::Engine` rooted in that same folder.
        def engine_of(manifest, dir)
          path = dir.join("lib", manifest.name, "engine.rb")
          refuse :engine_missing, manifest unless path.file?

          require path.to_s
          engine = "#{manifest.name.camelize}::Engine".safe_constantize
          if engine.is_a?(Class) && engine < ::Rails::Engine && Pathname(engine.config.root).realpath == dir.realpath
            engine
          else
            refuse :engine_missing, manifest
          end
        end

        def check_records(manifest)
          registered = @registry.entries(:record_type).select { it.extension == manifest.name }.map(&:key)

          if (missing = (manifest.records - registered).first)
            refuse :record_unregistered, manifest, record: missing
          end
        end

        # A memory provider is what the manifest's `memory.recall` capability promises (spec/11 §5.2), so the resolver
        # and the one-provider-on rule can judge it from the manifest alone.
        def check_memory_provider(manifest)
          if @registry.memory_provider_of(manifest.name) && manifest.capabilities.exclude?(MemoryProvider::CAPABILITY)
            refuse :memory_capability_missing, manifest, capability: MemoryProvider::CAPABILITY
          end
        end

        def refuse(reason, manifest, **values)
          raise Refused.new(reason, field: "name", extension: manifest.name, **values)
        end
    end
  end
end
