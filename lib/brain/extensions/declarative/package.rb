module Brain
  module Extensions
    module Declarative
      # One package, read whole and judged, or refused with the rule it breaks (spec/11 §7, ADR-0030): text files alone, a
      # manifest that says nothing Brain would not do, no name that is Brain's or another extension's, skills whose every
      # character can be seen, and records, commands (P7-01c), templates and routines (P7-01e) and screens (P7-01f) that name only what Brain already
      # does. It registers nothing and writes nothing: the boot reads packages with it, and what validates or installs one asks the same judge.
      class Package
        MANIFEST = "extension.yml"
        PROMPTS = "mcp/prompts/"

        # The manifest's keys a package may use, and those spec/11 §4 has that a package may not yet: each comes with the
        # part of the runtime that runs it, so a manifest never claims what nothing holds it to (`capabilities:
        # [memory.recall]` would turn the real memory off).
        KEYS = %w[ name version requires_brain title summary category requires enhances requires_capability reads routines declarative ].freeze
        LATER = %w[ capabilities exports records doors egress outbound ].freeze
        # What `declarative` lists.
        PARTS = %w[ skills records commands templates screens ].freeze

        SCOPE = /\A[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)?\z/
        TITLE_MAX = 60
        TEXT_MAX = 300
        LIST_MAX = 32
        LISTS = %w[ requires enhances requires_capability reads routines ].freeze
        # Those a title may be written in, one at a time; every other one counts as one more. Japanese and Korean use several.
        ALPHABETS = [ /\p{Latin}/, /\p{Greek}/, /\p{Cyrillic}/, /[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}]/ ].freeze

        # `routines` are the commands Brain runs by itself in Auto-sync's round, by the routine's name; `texts` the package's words.
        # `screens` is nil for a package with no page.
        attr_reader :manifest, :skills, :types, :commands, :templates, :screens, :routines, :texts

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
          @files = texts
          document = StrictYaml.load(texts.fetch(MANIFEST) { refuse :package_manifest_missing }, file: MANIFEST)
          refuse :manifest_not_mapping unless document.is_a?(Hash)

          known_keys(document, KEYS, LATER)
          judge_name(document["name"], folder, reserved)
          @manifest = Manifest.parse({ **document.except("declarative"), **plain_routines(document) })
          texts_of_manifest(reserved)
          declared = document["declarative"]
          refuse :package_declarative unless declared.is_a?(Hash)
          known_keys(declared, PARTS)
          @skills = skills_of(declared, reserved)
          @types = types_of(declared, reserved)
          @commands = part(declared, "commands", Command::FILE, max: Command::MAX_COMMANDS).map { |command, spec| Command.new(command, spec, types:) }.freeze
          judge_revises
          @templates = templates_of(declared)
          @screens = screens_of(declared)
          @routines = routines_of(document.fetch("routines", []))
          give_words
          freeze
        end

        def name = manifest.name

        private
          def judge_name(name, folder, reserved)
            refuse :package_name unless name.is_a?(String) && Manifest::NAME.match?(name)
            refuse :package_folder, name: name unless name == folder
            refuse :package_name_taken, name: name if reserved.name?(name)
          end

          def known_keys(document, known, later = [])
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
            refuse :package_skills_differ unless names.sort == brought(PROMPTS, ".md")

            names.map { skill(it, reserved) }.freeze
          end

          def skill(name, reserved)
            file = "#{PROMPTS}#{name}.md"
            refuse :package_skill_taken, key: name if reserved.skill?(name)

            text = @files.fetch(file).delete("\r")
            refuse :package_hidden, file: file unless Cli::Terminal.clean(text) == text

            prompt = SkillPack.parse(text, name:, meta: -> { StrictYaml.load(it, file:) })
            refuse :package_skill, file:, limit: TEXT_MAX unless line?(prompt.description, TEXT_MAX)
            refuse :package_skill_argument, file: file unless prompt.argument.nil?
            prompt
          rescue SkillPack::Invalid
            refuse :package_skill, file:, limit: TEXT_MAX
          end

          def types_of(declared, reserved)
            types = RecordType.all(part(declared, "records", RecordType::FILE, max: RecordType::MAX_TYPES), extension: name)
            types.each do |type|
              refuse :package_record_taken, key: type.name if reserved.record?(type.name)
              refuse :package_prefix_taken, key: type.prefix if reserved.prefix?(type.prefix)
            end
            twice = types.map(&:prefix).tally.find { |_, times| times > 1 }&.first
            refuse :package_prefix_taken, key: twice if twice
            types
          end

          # The templates it lists are the files it brings, as its skills are.
          def templates_of(declared)
            names = declared.fetch("templates", [])
            refuse :package_declarative unless names.is_a?(Array) && names.size <= Template::MAX_TEMPLATES && names.all? { it.is_a?(String) && Part::NAME.match?(it) }
            refuse :package_templates_differ unless names.sort == brought(Template::FOLDER, Template::EXTENSION)

            names.map do |template|
              source = @files.fetch(Template.file(template))
              Template.new(template, source, extension: name, types:, read_from: Digest::SHA256.hexdigest([ source, *@files.values_at(RecordType::FILE, Texts::FILE) ].to_json))
            end.freeze
          end

          # A page is a board and the detail of its records, and may have forms. A kind nothing draws yet is refused by its name.
          def screens_of(declared)
            names = declared.fetch("screens", [])
            if names.is_a?(Array) && names.any?
              (names & Screens::LATER).each { refuse :package_key_later, key: it }
              refuse :package_screens unless (names - Screens::KINDS).empty? && (%w[ board detail ] - names).empty?
            end

            document = part(declared, "screens", Screens::FILE, max: Screens::KINDS.size)
            Screens.new(document, types:, commands:) if document.any?
          end

          # The manifest's routines without the command each one calls, which the Manifest of an extension with code has no key for.
          def plain_routines(document)
            document["routines"].is_a?(Array) ? { "routines" => document["routines"].map { it.is_a?(Hash) ? it.except("command") : it } } : {}
          end

          # A routine calls a command of the package, in the round, where nobody is there to answer or to say yes.
          def routines_of(declared)
            declared.to_h do |routine|
              name, command = routine["name"], commands.find { it.name == routine["command"] }
              refuse :package_routine, key: Declarative.quote(name) unless name.is_a?(String) && Part::NAME.match?(name) && routine["in"] == AutoSync::KIND && command&.alone?
              [ name, command ]
            end.freeze
          end

          # The package's own words, for everything of it that has a name: no file of words without one, and none without its file.
          def give_words
            wanted = { "records" => types.to_h { [ it.name, it.wording ] }, "templates" => templates.to_h { [ it.name, true ] }, "routines" => routines.transform_values { true } }.compact_blank
            refuse :package_parts_differ, file: Texts::FILE if wanted.any? != @files.key?(Texts::FILE)

            @texts = wanted.any? ? Texts.read(StrictYaml.load(@files.fetch(Texts::FILE), file: Texts::FILE), name, wanted) : {}
            types.each { it.texts = texts.dig("records", it.name) }
            templates.each { it.label = texts.dig("templates", it.name) }
          end

          # The names of the files of a folder of the package, in order.
          def brought(folder, extension) = @files.keys.select { it.start_with?(folder) }.map { File.basename(it, extension) }.sort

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
            refuse :package_parts_differ, file: file unless names.any? == @files.key?(file)
            return {} if names.empty?

            document = StrictYaml.load(@files.fetch(file), file:)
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
