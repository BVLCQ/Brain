module Brain
  module Extensions
    # Loads every extension under a root, one folder each (spec/11 §1): its manifest, its Rails engine, and the
    # points the engine registers. An official extension that breaks a rule stops the boot, so CI catches it.
    class Loader
      MANIFEST = "extension.yml"

      def initialize(registry)
        @registry = registry
      end

      # Once every extension is in, their dependencies must resolve (spec/11 §5.2): a cycle, a missing requirement or a
      # range that cannot be met stops the boot too.
      def load(root)
        Pathname(root).glob("*/#{MANIFEST}").sort.each { load_extension(it.dirname) }
        Resolver.new(@registry.manifests).check
      end

      private
        def load_extension(dir)
          manifest = Manifest.load(dir.join(MANIFEST))
          refuse :folder_mismatch, manifest unless manifest.name == dir.basename.to_s

          engine = engine_of(manifest, dir)
          @registry.add(manifest, engine:)
          engine.register_points(Points.new(@registry, manifest)) if engine.respond_to?(:register_points)
          check_records(manifest)
          check_memory_provider(manifest)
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
