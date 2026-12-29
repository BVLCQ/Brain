module Brain
  module Extensions
    # How extensions depend on each other (N-07, spec/11 §5), judged from their manifests alone:
    # - `requires` is hard: an extension turns on only with what it requires, and in a range of its versions;
    # - `enhances` is optional: nothing turns on for it, but a present extension it names must be in range;
    # - `requires_capability` is met by any extension whose `capabilities` provide it.
    #
    # Every kind is a dependency that runs one way, so a cycle through any of them is refused. Dependencies come before
    # their dependents wherever order matters: turning on, routines (spec/11 §5.7); dependents come first when turning
    # off or removing.
    class Resolver
      def initialize(manifests, brain_version: BRAIN_VERSION)
        @manifests = manifests.index_by(&:name)
        @brain_version = Gem::Version.new(brain_version)
      end

      # Refuses the first extension whose dependencies cannot be met, and any cycle.
      def check
        @manifests.each_value { check_manifest(it) }
        order
        self
      end

      # Refuses extension `name` when what it needs itself cannot be met, whatever the others need.
      def check_one(name) = check_manifest(@manifests.fetch(name))

      # The names, each after what it depends on; ties go by name, so the order is the same on every machine.
      def order(names = @manifests.keys)
        pending = names.index_with { dependencies_of(it) & names }
        [].tap do |ordered|
          until pending.empty?
            if (ready = pending.keys.sort.find { (pending[it] - ordered).empty? })
              ordered << ready
              pending.delete(ready)
            else
              refuse_cycle(pending)
            end
          end
        end
      end

      # What turning `name` on turns on, dependencies first and `name` last: what it requires, and for a required
      # capability that nothing on provides, its one installed provider. What it enhances stays as it is.
      def chain(name, on:)
        order(collect_chain(name, on, []))
      end

      # What turning `name` off turns off, dependents first and `name` last: whatever is on and would lose something it
      # requires. What only enhanced it, or has another provider of its capability on, stays on.
      def shutdown(name, on:)
        on &= @manifests.keys | [ name ]
        order(lost_with(name, on:) & on).reverse
      end

      # What leaves with `name`, dependents first and `name` last. Two whose folders were changed by hand to need each other have no order, and
      # leave together all the same: a refusal would keep both for good.
      def leaving_with(name, on:)
        shutdown(name, on:)
      rescue Refused => error
        raise unless error.reason == :dependency_cycle

        lost_with(name, on:).reverse
      end

      # The installed extensions that would lose something they require without `name`: they block its removal.
      def dependents(name)
        shutdown(name, on: @manifests.keys) - [ name ]
      end

      # Who reads `name`'s exports: what requires or enhances it, or requires a capability it provides. A change to its
      # contract snapshot names them (spec/11 §11).
      def contract_users(name)
        @manifests.keys.sort.select { it != name && dependencies_of(it).include?(name) }
      end

      # The routines of the extensions that are on, in dependency order: pairs of the extension and its routine.
      def routines(on:)
        order(on & @manifests.keys).flat_map { |name| @manifests[name].routines.map { [ name, it ] } }
      end

      private
        def lost_with(name, on:)
          off = [ name ]
          while (dependent = (on - off).sort.find { loses_a_need?(it, off, on) })
            off << dependent
          end
          off
        end

        def check_manifest(manifest)
          unless requirement(manifest.requires_brain).satisfied_by?(@brain_version)
            refuse :brain_version, manifest, field: "requires_brain", range: manifest.requires_brain, version: @brain_version.to_s
          end

          manifest.requires.each { |dependency, range| check_range(manifest, "requires", dependency, range, required: true) }
          manifest.enhances.each { |dependency, range| check_range(manifest, "enhances", dependency, range, required: false) }
          if (capability = manifest.requires_capability.find { providers(it, manifest).empty? })
            refuse :capability_missing, manifest, field: "requires_capability", capability:
          end
        end

        def check_range(manifest, field, dependency, range, required:)
          if (installed = @manifests[dependency])
            unless requirement(range).satisfied_by?(Gem::Version.new(installed.version))
              refuse :dependency_version, manifest, field:, dependency:, range:, version: installed.version
            end
          elsif required
            refuse :dependency_missing, manifest, field:, dependency:
          end
        end

        def collect_chain(name, on, chain)
          if on.exclude?(name) && chain.exclude?(name)
            manifest = @manifests.fetch(name)
            check_manifest(manifest)
            chain << name
            manifest.requires.each_key { collect_chain(it, on, chain) }
            manifest.requires_capability.each { |capability| collect_provider(manifest, capability, on, chain) }
          end
          chain
        end

        # A capability nothing on provides is met by its one installed provider; with several, the owner picks.
        def collect_provider(manifest, capability, on, chain)
          providers = providers(capability, manifest)

          if (providers & (on | chain)).none?
            if providers.one?
              collect_chain(providers.first, on, chain)
            else
              refuse :capability_choice, manifest, field: "requires_capability", capability:, providers: providers.to_sentence
            end
          end
        end

        def loses_a_need?(name, off, on)
          if (manifest = @manifests[name])
            manifest.requires.keys.intersect?(off) || manifest.requires_capability.any? do |capability|
              providers = providers(capability, manifest)
              providers.intersect?(off) && !providers.intersect?(on - off)
            end
          end
        end

        def dependencies_of(name)
          if (manifest = @manifests[name])
            needed = manifest.requires.keys + manifest.enhances.keys + manifest.requires_capability.flat_map { providers(it, manifest) }
            needed.uniq & @manifests.keys
          else
            []
          end
        end

        def providers(capability, manifest)
          @manifests.values.select { it != manifest && it.capabilities.include?(capability) }.map(&:name).sort
        end

        def requirement(range)
          Gem::Requirement.new(*range.split)
        end

        # Every pending name still waits on another pending one, so following the first of them comes back round.
        def refuse_cycle(pending)
          path = [ pending.keys.min ]
          path << (pending[path.last] & pending.keys).min until path.count(path.last) == 2
          cycle = path.drop(path.index(path.last))
          raise Refused.new(:dependency_cycle, field: "requires", extension: cycle.first, cycle: cycle.join(" → "))
        end

        def refuse(reason, manifest, field:, **values)
          raise Refused.new(reason, field:, extension: manifest.name, **values)
        end
    end
  end
end
