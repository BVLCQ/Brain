module Brain
  module Extensions
    module Declarative
      # Reads every package of the folder and registers the sound ones, dependencies first. One that breaks a rule is left
      # out, with its reason, and never stops the boot nor takes another with it. Nothing is written: the owner's switch
      # stays as he set it, so a repaired package comes back as it was.
      class Loader
        # A package left out: the name its card has, its folder's name as a title, and why, in the owner's words.
        Left = Data.define(:name, :title, :message)
        # The card of the whole folder, when nothing of it was read. No package can have this name (Manifest::NAME).
        FOLDER_NAME = "pasta-de-pacotes"

        # `pins` answers the fingerprint each package was admitted with, by name; one with none is taken as it is.
        # `known` answers whether he has a package already, with these very texts (Package.read). `only` is one folder, read alone.
        def initialize(registry, root, pins: -> { {} }, known: ->(_package) { false }, only: nil)
          @only = only
          @registry = registry
          @pins = pins
          @known = known
          @root = Pathname(root)
          @reserved = Reserved.new(registry)
        end

        # The outer `attempt` is for what no package is to blame for: the start goes on with none of them.
        def load
          attempt do
            packages = settle(folders.filter_map { |dir| attempt(dir.basename.to_s) { pinned(Package.read(dir, reserved: @reserved, known: @known)) } })
            order = resolver(packages).order
            packages.sort_by { order.index(it.name) }.each { register(it) }
          end
        end

        # Why a package that is to come would not hold together with what is loaded now, in the owner's words; nil when it would.
        def misfit(package)
          (unmet([ package ]).presence || clash([ package ]) || cycle([ package ]))&.fetch(package.name)
        end

        # Of those loaded, the first that would not hold together with `package` in the place of the version it had, as { name => why }: one that asks
        # for a range it is out of, or has a link to records it has no more. Nil when all of them would.
        def broken_by(package)
          resolver = resolver([ package ])
          @registry.manifests.each do |manifest|
            why = refusal { resolver.check_one(manifest.name) }&.message
            why ||= @registry.packages[manifest.name]&.then { lost_link(it, [ it, package ]) }
            return { manifest.name => why } if why
          end
          nil
        end

        # Loads one now, or leaves it out with its reason, as a start would.
        def register(package)
          attempt(package.name) do
            @registry.add_package(package)
          rescue StandardError
            @registry.forget(package.name)
            raise
          end
        end

        private
          # One whose files are not those that were admitted does not run (R2), whoever changed them.
          def pinned(package)
            pin = (@admitted ||= @pins.call)[package.name]
            Declarative.refuse :package_digest unless pin.nil? || pin == package.digest

            package
          end

          def folders = @only ? [ @only ] : attempt { Declarative.folders(@root) } || []

          # What the block answers, or nil when it fails, whatever way: a stack that ends is no StandardError. What runs
          # once it failed has the same bad input in hand, so `leave_out` takes any bytes. No `folder` is the packages' own.
          def attempt(folder = nil)
            yield
          rescue Refused => refused
            leave_out(folder, refused.message)
          rescue StandardError, SystemStackError => error
            ::Rails.logger.warn("extensions: a package was left out: #{error.class}")
            leave_out(folder, I18n.t("extensions.refusals.package_failed"))
          end

          # The card of a package whose folder's name is no name (not even UTF-8, perhaps), or is taken, has a name of its
          # own: it never stands in for the extension that holds that one.
          def leave_out(folder, message)
            name = if folder.nil? then FOLDER_NAME
            elsif Declarative.name?(folder) && !@reserved.name?(folder) then folder
            else "pacote-#{Digest::SHA256.hexdigest(folder.b)[0, 8]}"
            end
            @registry.leave_out(Left.new(name:, title: Declarative.quote(folder || FOLDER).presence || name, message: Declarative.message(message)))
            nil
          end

          # The packages that hold together: each one whose own needs are not met leaves, then whoever needed it, until the
          # rest do.
          def settle(packages)
            until (left = unmet(packages).presence || clash(packages) || cycle(packages)).blank?
              packages = packages.reject { left.key?(it.name) }
              left.each { |name, message| leave_out(name, message) }
            end
            packages
          end

          def unmet(packages)
            resolver = resolver(packages)
            packages.to_h { |package| [ package.name, broken_need(package) || refusal { resolver.check_one(package.name) }&.message || lost_link(package, packages) ] }.compact
          end

          def broken_need(package)
            if (dependency = package.manifest.requires.keys.find { @registry.broken.key?(it) })
              I18n.t("extensions.refusals.package_needs", dependency:)
            end
          end

          # A link names a record of the Core, of the package's own, or of an extension it requires: any other could go away
          # with nothing said.
          def lost_link(package, packages)
            own = package.types.map(&:prefix)
            link = package.types.flat_map(&:links).find do |field|
              prefix = field.to
              owner = packages.find { |other| other.types.any? { it.prefix == prefix } }&.name || @registry.record_type_with_prefix(prefix)&.extension
              !Links::CORE.key?(prefix) && own.exclude?(prefix) && !package.manifest.requires.key?(owner)
            end
            I18n.t("extensions.refusals.package_link_unknown", key: link.to, name: link.name, known: Links::CORE.keys.join(", ")) if link
          end

          # Two skills, types of record, code prefixes, kinds of export or steps of the round of one name: the first package's, in
          # name order, stays. The last two are named by the extension and the template or routine (`a_b` and `c`, `a` and `b_c`),
          # so an extension that is loaded already may have one.
          def clash(packages)
            seen = @registry.entries(:export_kind).map { [ :package_template_taken, it.key ] }.to_set
            seen.merge(@registry.manifests.flat_map { |manifest| steps(manifest) })
            packages.each do |package|
              claims = { package_skill_taken: package.skills, package_record_taken: package.types }.transform_values { |all| all.map(&:name) }
              claims[:package_prefix_taken] = package.types.map(&:prefix)
              claims[:package_template_taken] = package.templates.map(&:key)
              claims[:package_address_taken] = [ package.name, package.address ].uniq
              claims = claims.flat_map { |reason, keys| keys.map { [ reason, it ] } } + steps(package.manifest)
              reason, key = claims.find { seen.include?(it) }
              return { package.name => I18n.t("extensions.refusals.#{reason}", key:) } if key

              seen.merge(claims)
            end
            nil
          end

          def steps(manifest) = manifest.routines.map { [ :package_routine_taken, AutoSync.step_key(manifest.name, it["name"]) ] }

          # A circle always goes through a package: the officials and the natives held without them. One that does not is no
          # package's to answer for, and nothing leaving would end it.
          def cycle(packages)
            if (refused = refusal { resolver(packages).order })
              name = (refused.cycle & packages.map(&:name)).first || raise(refused)
              { name => refused.message }
            end
          end

          def refusal
            yield
            nil
          rescue Refused => refused
            refused
          end

          def resolver(packages) = Resolver.new(@registry.manifests + packages.map(&:manifest))
      end
    end
  end
end
