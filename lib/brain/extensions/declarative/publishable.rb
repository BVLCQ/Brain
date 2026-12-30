module Brain
  module Extensions
    module Declarative
      # What the public catalog refuses of a package that Brain itself would load (P7-04, R12, R13, ADR-0030 item 50): the rules of
      # `BVLCQ/brain-extensions`, lib/catalog/package.rb and names.rb, that Package does not hold. `brain extensions validate` asks both, so
      # what it lets by, the catalog lets by. What only an entry has (its author, its commit, the names others took there) is the catalog's.
      class Publishable
        VERSION = /\A(?:0|[1-9]\d{0,5})\.(?:0|[1-9]\d{0,5})\.(?:0|[1-9]\d{0,5})\z/
        RANGE_MAX = 60
        WORD_MAX = 80
        # What nobody sees or that turns a line around, in any file.
        UNSEEN = /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Co}\p{Cn}\u115F\u1160\u3164\uFFA0\u2800\u034F\u{FE00}-\u{FE0F}\u{E0100}-\u{E01EF}]/
        # What no public package may carry: a guard against a slip, not against who hides it.
        PRIVATE = {
          key: /-----BEGIN [A-Z ]*PRIVATE KEY-----/,
          token: /\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_\w{30,}|sk-[A-Za-z0-9_-]{24,}|xox[abprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}|AIza[\w-]{35})/,
          email: /[\w.+-]+@(?!(?:[\w-]+\.)*(?:example|test|invalid)\b)(?:[\w-]+\.)+[a-z]{2,}\b/i,
          cpf: /(?<!\d)\d{3}\.\d{3}\.\d{3}-\d{2}(?!\d)/
        }.freeze
        CLAIMS = /\bbrain\b|segundo\W*cerebro|\boffici?al\b|\boficial\b/i
        RESERVED = %w[ brain brain2 brain3 core official oficial bvlcq extension extensions extensao extensoes catalog catalogo
          actions commands decisions deliveries docs doors events forms health inbox memory notes people plan probes proposals questions review runs settings sources
          overview person planning portfolio project query read records search tasks timeline wins ].freeze
        # As `skeleton` leaves them: "official" and "oficial" have an i in the place of their l.
        OURS = /brain(?!storm)|officiai|oficiai|bvicq/

        def self.judge(...) = new(...).judge

        # `registry` has what comes with Brain, whose names no other may read like.
        def initialize(package, registry:, programs: [])
          @package, @registry, @programs = package, registry, programs
        end

        # Raises the first rule it breaks.
        def judge
          refuse :catalog_program, file: Declarative.quote(@programs.first) if @programs.any?
          @package.files.each { |file, text| judge_text(file, text) }
          judge_manifest(@package.manifest)
          judge_name(@package.name)
        end

        private
          def judge_text(file, text)
            unseen = text.tr("\r\n\t", " ").index(UNSEEN)
            refuse :package_hidden, file: file, line: text[...unseen].count("\n") + 1 if unseen
            found = PRIVATE.find { |_, pattern| text.match?(pattern) }&.first
            refuse :catalog_private, file: file, what: I18n.t(found, scope: "extensions.refusals.catalog_private_kinds") if found
          end

          def judge_manifest(manifest)
            refuse_field "version" unless VERSION.match?(manifest.version)
            refuse_field "requires_brain" if [ manifest.requires_brain, *manifest.requires.values, *manifest.enhances.values ].any? { it.length > RANGE_MAX || it.match?(UNSEEN) }
            refuse_field "summary" if manifest.summary.nil?
            refuse_field "title" if manifest.title.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").match?(CLAIMS)
            { "reads" => manifest.reads, "requires_capability" => manifest.requires_capability }.each do |key, words|
              refuse_field key unless words.uniq == words && words.all? { it.length <= WORD_MAX }
            end
          end

          def judge_name(name)
            ours = @registry.manifests.reject { |manifest| @registry.packages[manifest.name]&.official? == false }
            reads_like = ours.any? { close?(skeleton(name), skeleton(it.name)) }
            refuse :catalog_name, name: name if RESERVED.include?(name) || skeleton(name).match?(OURS) || reads_like
          end

          # What the eye reads: the marks go, and the letters that look alike are one.
          def skeleton(name) = name.delete("_").gsub("rn", "m").gsub("vv", "w").tr("01l5", "oiis")

          # The same, or one letter changed, added, left out or swapped.
          def close?(a, b)
            return a == b if a == b || (a.length - b.length).abs > 1

            start = (0...[ a.length, b.length ].min).find { a[it] != b[it] } || [ a.length, b.length ].min
            a[start + 1..] == b[start + 1..] || a[start + 1..] == b[start..] || a[start..] == b[start + 1..] ||
              (a[start, 2] == b[start, 2].to_s.reverse && a[start + 2..] == b[start + 2..])
          end

          def refuse_field(key) = refuse(:catalog_field, key:, why: I18n.t(key, scope: "extensions.refusals.catalog_field_why"))
          def refuse(reason, **values) = Declarative.refuse(reason, **values)
      end
    end
  end
end
