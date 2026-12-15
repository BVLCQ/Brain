module Brain
  module Extensions
    # Contract snapshots (spec/11 §11): each extension's `exports` block, kept as YAML with its keys sorted. An
    # extension is used by others only through its exports (N-07), so a change to them names those that depend on it,
    # and their suites run with it.
    class Contract
      SNAPSHOTS = "test/snapshots/extension_contracts"

      def initialize(manifests, dir)
        @manifests = manifests
        @dir = Pathname(dir)
      end

      # The extensions whose exports differ from their snapshot, or that have none yet, each with those that use it.
      def changes
        resolver = Resolver.new(@manifests)

        @manifests.sort_by(&:name).filter_map do |manifest|
          [ manifest.name, resolver.contract_users(manifest.name) ] if snapshot_of(manifest) != recorded(manifest)
        end.to_h
      end

      def write
        @dir.mkpath
        @manifests.each { path(it).write(snapshot_of(it)) }
      end

      private
        def snapshot_of(manifest)
          sorted(manifest.exports).to_yaml
        end

        def recorded(manifest)
          path(manifest).read if path(manifest).file?
        end

        def path(manifest)
          @dir.join("#{manifest.name}.yml")
        end

        def sorted(value)
          case value
          when Hash then value.sort_by { |key, _| key.to_s }.to_h { |key, nested| [ key.to_s, sorted(nested) ] }
          when Array then value.map { sorted(it) }
          else value
          end
        end
    end
  end
end
