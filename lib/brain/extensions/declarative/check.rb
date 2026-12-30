module Brain
  module Extensions
    module Declarative
      # What `brain extensions validate` answers of one folder (P7-04, spec/11 §10): the judge every start of Brain asks, then the
      # catalog's rules, then whether what it needs comes with Brain. Nothing of the folder runs, and nothing is written.
      # bin/brain-extension-check calls it, in a process that ends with the answer.
      class Check
        # `refusal` is why it is no package, in Brain's words, or nil; `missing` the extensions it needs that do not come with Brain, whose
        # part of the answer only a Brain that has them can give; `litter` the files beside it that are not of it. `native` is the manifest of
        # a folder that is no package, and code instead.
        Verdict = Data.define(:package, :refusal, :missing, :litter, :native) do
          def ok? = refusal.nil?
        end

        def self.call(dir) = new(dir).then { it.native || it.call }

        def initialize(dir, registry: Extensions.registry)
          @dir, @registry = Pathname(dir), registry
        end

        # The answer for a folder of a native extension (spec/11 §8): one with code in `lib` and a manifest, read as a package's is, that
        # declares no package. Nil for any other, which is judged as a package, so nothing of it ever runs.
        def native
          return unless @dir.join("lib").lstat.directory?

          document = StrictYaml.load(Files.new(@dir).only(Package::MANIFEST) || Declarative.refuse(:package_manifest_missing), file: Package::MANIFEST)
          return unless document.is_a?(Hash) && !document.key?("declarative")

          manifest = Manifest.parse(document)
          Declarative.refuse :package_folder, name: manifest.name unless manifest.name == @dir.basename.to_s
          verdict(native: manifest, refusal: nil)
        rescue Errno::ENOENT
          nil
        rescue Refused => refused
          verdict(refusal: Declarative.message(refused.message))
        end

        def call
          package = Package.read(@dir, reserved: Reserved.new(@registry))
          Publishable.judge(package, registry: @registry, programs: package.files.keys.select { @dir.join(it).lstat.mode.anybits?(0o111) })
          missing = package.manifest.requires.keys.reject { it == package.name || @registry.manifest(it) }
          verdict(package:, missing:, refusal: (left_out(package) if missing.empty?))
        rescue Refused => refused
          verdict(refusal: Declarative.message(refused.message))
        rescue StandardError, SystemStackError
          verdict(refusal: I18n.t("extensions.refusals.package_failed"))
        end

        private
          def verdict(refusal:, package: nil, missing: [], native: nil)
            Verdict.new(package:, refusal:, missing:, native:, litter: package ? litter : [])
          end

          # Why a start would leave it out though it is sound by itself: a version it cannot have, a link to nobody's records, a name taken.
          def left_out(package)
            Loader.new(@registry, @dir.dirname, only: @dir).load
            @registry.broken.values.map(&:message).first unless @registry.package(package.name)
          end

          def litter = [ "", *Files::FOLDERS ].flat_map { |folder| Files::LITTER.map { File.join(*[ folder.presence, it ].compact) } }.select { @dir.join(it).exist? }
      end
    end
  end
end
