module Brain
  module Extensions
    module Declarative
      # What `brain extensions validate` answers of one folder (P7-04, spec/11 §10): the judge every start of Brain asks, then the
      # catalog's rules, then whether what it needs comes with Brain. Nothing of the folder runs, and nothing is written.
      # bin/brain-extension-check calls it, in a process that ends with the answer.
      class Check
        # `refusal` is why it is no package, in Brain's words, or nil; `missing` the extensions it needs that do not come with Brain, whose
        # part of the answer only a Brain that has them can give; `litter` the files beside it that are not of it.
        Verdict = Data.define(:package, :refusal, :missing, :litter) do
          def ok? = refusal.nil?
        end

        def self.call(dir) = new(dir).call

        def initialize(dir, registry: Extensions.registry)
          @dir, @registry = Pathname(dir), registry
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
          def verdict(refusal:, package: nil, missing: [])
            Verdict.new(package:, refusal:, missing:, litter: package ? litter : [])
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
