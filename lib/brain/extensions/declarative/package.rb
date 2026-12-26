module Brain
  module Extensions
    module Declarative
      # One package, read whole and judged, or refused with the rule it breaks (spec/11 §7, ADR-0030): text files alone, a
      # manifest that says nothing Brain would not do, no name that is Brain's or another extension's, skills whose every
      # character can be seen, and records and commands (P7-01c) that name only what Brain already does. It registers
      # nothing and writes nothing: the boot reads packages with it, and what validates or installs one asks the same judge.
      class Package
        MANIFEST = "extension.yml"
        PROMPTS = "mcp/prompts/"

        # The manifest's keys a package may use, and those spec/11 §4 has that a package may not yet: each comes with the
        # part of the runtime that runs it, so a manifest never claims what nothing holds it to (`capabilities:
        # [memory.recall]` would turn the real memory off).
        KEYS = %w[ name version requires_brain title summary category requires enhances requires_capability reads declarative ].freeze
        LATER = %w[ capabilities exports records doors routines egress outbound ].freeze
        # What `declarative` lists, with the same two groups.
        PARTS = %w[ skills records commands ].freeze
        LATER_PARTS = %w[ screens templates ].freeze

        SCOPE = /\A[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)?\z/
        TITLE_MAX = 60
        TEXT_MAX = 300
        LIST_MAX = 32
        LISTS = %w[ requires enhances requires_capability reads ].freeze
        # Those a title may be written in, one at a time; every other one counts as one more. Japanese and Korean use several.
        ALPHABETS = [ /\p{Latin}/, /\p{Greek}/, /\p{Cyrillic}/, /[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}]/ ].freeze

        attr_reader :manifest, :skills, :types, :commands

        class << self
          # `reserved` is what is taken already (Reserved).
          def read(dir, reserved:)
            folder = Pathname(dir).basename.to_s
            Declarative.refuse :package_folder_name unless Declarative.name?(folder)

            new(folder, Files.read(dir), reserved)
          end
          private :new
        end

        def initialize(folder, texts, reserved)
          @texts = texts
          document = StrictYaml.load(texts.fetch(MANIFEST) { refuse :package_manifest_missing }, file: MANIFEST)
          refuse :manifest_not_mapping unless document.is_a?(Hash)

          known_keys(document, KEYS, LATER)
          judge_name(document["name"], folder, reserved)
          @manifest = Manifest.parse(document.except("declarative"))
          texts_of_manifest(reserved)
          declared = document["declarative"]
          refuse :package_declarative unless declared.is_a?(Hash)
          known_keys(declared, PARTS, LATER_PARTS)
          @skills = skills_of(declared, reserved)
          @types = types_of(declared, reserved)
          @commands = part(declared, "commands", Command::FILE, max: Command::MAX_COMMANDS).map { |command, spec| Command.new(command, spec, types:) }.freeze
          judge_revises
          freeze
        end

        def name = manifest.name

        private
          def judge_name(name, folder, reserved)
            refuse :package_name unless name.is_a?(String) && Manifest::NAME.match?(name)
            refuse :package_folder, name: name unless name == folder
            refuse :package_name_taken, name: name if reserved.name?(name)
          end

          def known_keys(document, known, later)
            if (key = document.keys.find { known.exclude?(it) })
              refuse later.include?(key) ? :package_key_later : :package_key, key: Declarative.quote(key)
            end
          end

          def texts_of_manifest(reserved)
            refuse :package_text, key: "title", limit: TITLE_MAX unless line?(manifest.title, TITLE_MAX)
            refuse :package_text, key: "summary", limit: TEXT_MAX unless manifest.summary.nil? || line?(manifest.summary, TEXT_MAX)
            refuse :package_title_taken if reserved.title?(manifest.title)
            refuse :package_mixed if mixed?(manifest.title)
            refuse :package_reads unless manifest.reads.all? { SCOPE.match?(it) }
            LISTS.each { |list| refuse :package_list, key: list, limit: LIST_MAX if manifest.public_send(list).size > LIST_MAX }
          end

          # Letters of two alphabets in one title (a Cyrillic `Р` among Latin ones): it would read as another extension's.
          def mixed?(title)
            title.scan(/(?!\p{Common})\p{L}/).map { |letter| ALPHABETS.index { it.match?(letter) } }.uniq.many?
          end

          # The skills it lists are the files it brings, no more and no fewer: nothing lies in the folder unsaid.
          def skills_of(declared, reserved)
            names = declared.fetch("skills", [])
            refuse :package_declarative unless names.is_a?(Array) && names.all? { it.is_a?(String) && it.match?(/\A[a-z][a-z0-9]{0,39}\z/) }
            refuse :package_skills_differ unless names.sort == @texts.keys.select { it.start_with?(PROMPTS) }.map { File.basename(it, ".md") }.sort

            names.map { skill(it, reserved) }.freeze
          end

          def skill(name, reserved)
            file = "#{PROMPTS}#{name}.md"
            refuse :package_skill_taken, key: name if reserved.skill?(name)

            text = @texts.fetch(file).delete("\r")
            refuse :package_hidden, file: file unless Cli::Terminal.clean(text) == text

            prompt = SkillPack.parse(text, name:, meta: -> { StrictYaml.load(it, file:) })
            refuse :package_skill, file:, limit: TEXT_MAX unless line?(prompt.description, TEXT_MAX)
            refuse :package_skill_argument, file: file unless prompt.argument.nil?
            prompt
          rescue SkillPack::Invalid
            refuse :package_skill, file:, limit: TEXT_MAX
          end

          # The types of record, with the package's words for them: no records file without its words, and no words without it.
          def types_of(declared, reserved)
            types = RecordType.all(part(declared, "records", RecordType::FILE, max: RecordType::MAX_TYPES), extension: name)
            refuse :package_parts_differ, file: Texts::FILE if types.any? != @texts.key?(Texts::FILE)
            return types if types.empty?

            types.each do |type|
              refuse :package_record_taken, key: type.name if reserved.record?(type.name)
              refuse :package_prefix_taken, key: type.prefix if reserved.prefix?(type.prefix)
            end
            twice = types.map(&:prefix).tally.find { |_, times| times > 1 }&.first
            refuse :package_prefix_taken, key: twice if twice

            words = Texts.read(StrictYaml.load(@texts.fetch(Texts::FILE), file: Texts::FILE), name, types)
            types.each { it.texts = words.fetch(it.name) }
          end

          # An older record is written only when it fits the whole of today's fields (`schema_version`), so of the commands that
          # change a type one takes every field it requires: with none, a field that comes to be required closes the older ones.
          def judge_revises
            commands.select { it.act == "revise" }.group_by(&:type).each do |type, revises|
              refuse :package_revise_short, key: type.name if revises.none? { (type.required - it.fields).empty? }
            end
          end

          # What a file of the package declares, by name. The manifest lists the names, and they are those of the file.
          def part(declared, key, file, max:)
            names = declared.fetch(key, [])
            refuse :package_declarative unless names.is_a?(Array) && names.all?(String)
            refuse :package_parts_differ, file: file unless names.any? == @texts.key?(file)
            return {} if names.empty?

            document = StrictYaml.load(@texts.fetch(file), file:)
            refuse :package_part, file:, key: file unless document.is_a?(Hash) && document.size <= max
            refuse :package_parts_differ, file: file unless names.sort == document.keys.sort
            document.each_key { refuse :package_part, file:, key: Declarative.quote(it) unless Part::NAME.match?(it) }
          end

          def line?(text, max) = Declarative.line?(text, max)

          def refuse(reason, **values) = Declarative.refuse(reason, **values)
      end
    end
  end
end
