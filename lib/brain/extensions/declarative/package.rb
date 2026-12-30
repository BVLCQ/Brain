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
        KEYS = %w[ name version requires_brain title summary category requires enhances requires_capability reads routines egress credential declarative ].freeze
        LATER = %w[ capabilities exports records doors outbound ].freeze
        # What `declarative` lists.
        PARTS = %w[ skills records commands templates screens ].freeze
        # The address of its page, when that is not its name.
        ADDRESS = /\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z/
        ADDRESS_MAX = 40

        # What of the Core a package may say it reads (R6): an area, or `<area>.read`. Those of SENSITIVE are said apart, before
        # the rest (Extension::Permissions); those of NEVER are in no distributed extension's reach. The records of another
        # extension are `<extension>.<record>`, of one it requires or enhances.
        SENSITIVE = %w[ sources originals transcripts memory narratives ].freeze
        READS = (%w[ tasks areas people questions planning decisions wins shifts ] + SENSITIVE).freeze
        NEVER = %w[ notes one_to_ones private ].freeze
        SCOPE = /\A([a-z][a-z0-9_]*)(?:\.([a-z][a-z0-9_]*))?\z/
        # What says that a package is Brain's own (R13). Only a title that is the product's name and nothing else is sure to; the rest is
        # a guess at what it means, as the lint's are: the name beside other words, or a claim. In a summary, which may well speak
        # of Brain, only a sentence whose subject is the package claims anything: "mostra o que foi feito pelo Brain" does not.
        PRODUCT = /(?:brain(?!storm)|segundo[\W_]*cerebro)/
        OFFICIAL = /ofici(?:al|ais)\b(?! d[aeo]s? (?!#{PRODUCT}))/
        ITSELF = /(?:extens(?:ao|oes)|pacote|plugin|skill|extension|package)/
        THE_PACKAGE = /(?:\A|[.;:!?] )(?:(?:e|is|foi|esta|este|isto|a|o|uma?|this|the|an?|#{ITSELF}) )*/
        POSING = {
          "title" => /#{PRODUCT}|\bofficial\b|\b#{ITSELF}[\W_]*#{OFFICIAL}/,
          "summary" => /#{THE_PACKAGE}(?:#{OFFICIAL}|official (?:#{PRODUCT}|#{ITSELF})|(?:feit|criad|mantid|aprovad|verificad)[ao] (?:pel[oa]|por) (?:(?:time|equipe) d[aeo] )?#{PRODUCT}|(?:made|built|approved|verified|maintained) by (?:the )?#{PRODUCT})/
        }.freeze
        ITS_NAME = /\A[\W_]*#{PRODUCT}[\W_\d]*\z/
        TITLE_MAX = 60
        TEXT_MAX = 300
        LIST_MAX = 32
        # Few enough to be read, one by one, before he types his yes.
        HOSTS_MAX = 8
        LISTS = %w[ requires enhances requires_capability reads routines ].freeze

        # `routines` are the commands Brain runs by itself in Auto-sync's round, by the routine's name; `texts` the package's words.
        # `screens` is nil for a package with no page.
        # `digest` is of every file, in the order of their names: each name and each content, after its length in bytes and a colon.
        # `doubts` are what the lint guessed at and let by, each a Refused that says it.
        # `files` is each file's text, by its path, as it was read.
        attr_reader :files, :manifest, :skills, :types, :commands, :templates, :screens, :routines, :texts, :digest, :doubts, :address

        class << self
          # `reserved` is what is taken already (Reserved). `known` answers, of a package, whether he has it already with these very
          # texts: only then does a guess of the lint let it by. One of the release's (`official`) is held to all of it.
          def read(dir, reserved:, official: false, known: ->(_package) { false }, barred: nil)
            folder = Pathname(dir).basename.to_s
            Declarative.refuse :package_folder_name unless Declarative.name?(folder)

            new(folder, Files.read(dir, shipped: official, barred:), reserved, official, known)
          end
          private :new

          # The fingerprint of a package's texts, by path: the catalog's own (R2).
          def digest_of(texts) = "sha256:#{Digest::SHA256.hexdigest(texts.sort.flatten.map { "#{it.bytesize}:#{it}" }.join)}"
        end

        def initialize(folder, texts, reserved, official, known)
          @files, @official = texts, official
          @digest = self.class.digest_of(texts)
          document = StrictYaml.load(texts.fetch(MANIFEST) { refuse :package_manifest_missing }, file: MANIFEST)
          refuse :manifest_not_mapping unless document.is_a?(Hash)

          known_keys(document, KEYS, LATER)
          judge_name(document["name"], folder, reserved)
          @manifest = Manifest.parse({ **document.except("declarative"), **plain_routines(document) })
          texts_of_manifest(reserved)
          declared = document["declarative"]
          refuse :package_declarative, key: "declarative", why: why(:group_absent, known: listed(PARTS)) unless declared.is_a?(Hash)
          known_keys(declared, [ *PARTS, "address" ], at: "declarative")
          @skills = skills_of(declared, reserved)
          @types = types_of(declared, reserved)
          @commands = part(declared, "commands", Command::FILE, max: Command::MAX_COMMANDS).map { |command, spec| Command.new(command, spec, types:) }.freeze
          judge_revises
          @screens = screens_of(declared)
          @address = address_of(declared, reserved)
          @templates = templates_of(declared)
          @routines = routines_of(document.fetch("routines", []))
          give_words
          judge_texts(known)
          freeze
        end

        def name = manifest.name

        # Whether it ships with Brain: its words are Brain's own, and stand in no quotation marks.
        def official? = @official

        # The pages of the Core's it puts a button on, each with the command the button gives (Screens, `pages`).
        def pages = screens ? screens.pages : {}

        private
          def judge_name(name, folder, reserved)
            refuse :package_name unless name.is_a?(String) && Manifest::NAME.match?(name)
            refuse :package_folder, name: name unless name == folder
            refuse :package_name_taken, name: name if !official? && reserved.name?(name)
          end

          def known_keys(document, known, later = [], at: nil)
            if (key = document.keys.find { known.exclude?(it) })
              refuse later.include?(key) ? :package_key_later : :package_key, key: Declarative.place([ *at, key ]), known: listed(known)
            end
          end

          def texts_of_manifest(reserved)
            refuse :package_text, key: "title", why: Declarative.why_no_line(manifest.title, TITLE_MAX) unless line?(manifest.title, TITLE_MAX)
            refuse :package_text, key: "summary", why: Declarative.why_no_line(manifest.summary, TEXT_MAX) unless manifest.summary.nil? || line?(manifest.summary, TEXT_MAX)
            refuse :package_title_taken if !official? && reserved.title?(manifest.title)
            refuse :package_mixed if Declarative.mixed?(manifest.title)
            LISTS.each { |list| refuse :package_list, key: list, limit: LIST_MAX if manifest.public_send(list).size > LIST_MAX }
            refuse :package_list, key: "egress", limit: HOSTS_MAX if manifest.egress.size > HOSTS_MAX
            manifest.reads.each { judge_scope(it, reserved) }
          end

          # What is before the dot says whose it is: an area of the Core's has no records to name, whatever the manifest says it
          # requires or enhances.
          def judge_scope(scope, reserved)
            area, part = scope.match(SCOPE)&.captures
            refuse :package_reads_never, key: Declarative.quote(scope) if NEVER.intersect?([ area, part ])

            own = READS.include?(area) && [ nil, "read" ].include?(part)
            others = part && READS.exclude?(area) && !reserved.core?(area) && [ manifest.requires, manifest.enhances ].any? { it.key?(area) }
            refuse :package_reads, key: Declarative.quote(scope), known: listed(READS) unless own || others
          end

          # The skills it lists are the files it brings, no more and no fewer: nothing lies in the folder unsaid.
          def skills_of(declared, reserved)
            names = declared.fetch("skills", [])
            refuse_list "skills", :skill_names unless names.is_a?(Array) && names.all? { it.is_a?(String) && it.match?(/\A[a-z][a-z0-9]{0,39}\z/) }
            refuse_differ :package_skills_differ, names, brought(PROMPTS, ".md")

            names.map { skill(it, reserved) }.freeze
          end

          def skill(name, reserved)
            file = "#{PROMPTS}#{name}.md"
            refuse :package_skill_taken, key: name if reserved.skill?(name)

            text = @files.fetch(file).delete("\r")
            refuse :package_hidden, file: file, line: Declarative.hidden_at(text) unless Cli::Terminal.clean(text) == text

            prompt = SkillPack.parse(text, name:, meta: -> { StrictYaml.load("\n#{it}", file:) }) # its first line is the file's second
            { "description" => prompt.description, "argument" => prompt.argument }.compact.each do |key, line|
              refuse :package_skill, file:, why: why(:skill_line, key:, why: Declarative.why_no_line(line, TEXT_MAX)) unless line?(line, TEXT_MAX)
            end
            prompt
          rescue SkillPack::Invalid
            refuse :package_skill, file:, why: why(:skill_head, name:)
          end

          def types_of(declared, reserved)
            types = RecordType.all(part(declared, "records", RecordType::FILE, max: RecordType::MAX_TYPES), extension: name, official: official?)
            types.each do |type|
              refuse :package_record_taken, key: type.name if reserved.record?(type.name)
              refuse :package_prefix_taken, key: type.prefix if reserved.prefix?(type.prefix)
            end
            twice = types.map(&:prefix).tally.find { |_, times| times > 1 }&.first
            refuse :package_prefix_taken, key: twice if twice
            unread = types.flat_map { it.snapshot.nil? ? [] : it.snapshot.reads } - manifest.reads.map { it.split(".").first }
            refuse :package_snapshot_reads, areas: unread.join(", ") if unread.any?
            types
          end

          def address_of(declared, reserved)
            return name unless declared.key?("address")

            address = declared["address"]
            refuse :package_address, key: Declarative.said(address), why: why(:address_page) unless @screens
            refuse :package_address, key: Declarative.said(address), why: why(:address_shape, max: ADDRESS_MAX) unless address.is_a?(String) && address.size <= ADDRESS_MAX && ADDRESS.match?(address)
            refuse :package_address_taken, key: address if address != name && reserved.address?(address)
            address
          end

          # The templates it lists are the files it brings, as its skills are.
          def templates_of(declared)
            names = declared.fetch("templates", [])
            refuse_list "templates", :template_names, max: Template::MAX_TEMPLATES unless names.is_a?(Array) && names.size <= Template::MAX_TEMPLATES && names.all? { it.is_a?(String) && Part::NAME.match?(it) }
            refuse_differ :package_templates_differ, names, brought(Template::FOLDER, Template::EXTENSION)

            names.map do |template|
              source = @files.fetch(Template.file(template))
              Template.new(template, source, extension: name, types:, of: @screens&.type, official: official?, read_from: Digest::SHA256.hexdigest([ source, *@files.values_at(RecordType::FILE, Texts::FILE) ].to_json))
            end.freeze.tap { |templates| refuse :package_templates_mixed if templates.map(&:one?).uniq.many? }
          end

          # A page is what it opens with and the detail of its records, and may have forms. A kind nothing draws yet is refused by its name.
          def screens_of(declared)
            names = declared.fetch("screens", [])
            if names.is_a?(Array) && names.any?
              (names & Screens::LATER).each { refuse :package_key_later, key: it }
              refuse :package_screens, why: why_no_page(names) unless Screens.page?(names)
            end

            document = part(declared, "screens", Screens::FILE, max: Screens::KINDS.size)
            Screens.new(document, types:, commands:) if document.any?
          end

          def why_no_page(names)
            if (other = (names - Screens::KINDS).first) then why(:outside, value: Declarative.said(other), known: listed(Screens::KINDS))
            elsif names.include?("detail") then why(:screens_opening, known: listed(Screens::OPENINGS.keys))
            else why(:screens_detail)
            end
          end

          # The manifest's routines without the command each one calls, which the Manifest of an extension with code has no key for.
          def plain_routines(document)
            document["routines"].is_a?(Array) ? { "routines" => document["routines"].map { it.is_a?(Hash) ? it.except("command") : it } } : {}
          end

          # A routine calls a command of the package, in the round, where nobody is there to answer or to say yes.
          def routines_of(declared)
            declared.to_h do |routine|
              name, command = routine["name"], commands.find { it.name == routine["command"] }
              wrong = if !name.is_a?(String) || !Part::NAME.match?(name) then why(:name)
              elsif routine["in"] != AutoSync::KIND then why(:routine_in, known: AutoSync::KIND)
              elsif !command&.alone? then why(:routine_command, known: listed(commands.select(&:alone?).map(&:name)))
              end
              refuse :package_routine, key: Declarative.said(name), why: wrong if wrong
              [ name, command ]
            end.freeze
          end

          # The package's own words, for everything of it that has a name: no file of words without one, and none without its file.
          def give_words
            wanted = { "records" => types.to_h { [ it.name, it.wording ] }, "templates" => templates.to_h { [ it.name, true ] }, "routines" => routines.transform_values { true } }.compact_blank
            refuse :package_parts_differ, file: Texts::FILE, why: why(wanted.any? ? :words_missing : :words_alone) if wanted.any? != @files.key?(Texts::FILE)

            @texts = wanted.any? ? Texts.read(StrictYaml.load(@files.fetch(Texts::FILE), file: Texts::FILE), name, wanted) : {}
            types.each { it.texts = texts.dig("records", it.name) }
            templates.each { it.label = texts.dig("templates", it.name) }
          end

          # What the package's texts may not ask, name nor claim (R13, R16, R17). A guess may be wrong, and refuses a package that is about to go
          # on, not one he has already.
          def judge_texts(known)
            found = skills.flat_map { |skill| Lint.skill([ skill.description, skill.argument, skill.body ].compact.join("\n\n")).map { [ it, { key: skill.name } ] } }
            found += @files.flat_map { |file, text| Lint.file(text).map { [ it, { file: } ] } } + posing
            sure, guesses = found.partition { |finding, _| finding.sure }.map { |all| all.map { |finding, where| Refused.new(finding.reason, field: "package", near: Declarative.quote(finding.near), **where) } }

            @doubts = guesses.freeze
            refused = sure.first || (guesses.first unless guesses.empty? || known.call(self))
            raise refused if refused
          end

          # The title is read with the letters set apart one by one ("B.r.a.i.n") as the word they make.
          def posing
            title = Folded.new(manifest.title).text.gsub(/(?<=\b\p{L})[^\p{L}\p{N}]+(?=\p{L}\b)/, "")
            named = Lint::Finding.new(:package_posing, manifest.title, ITS_NAME.match?(title)) if POSING["title"].match?(title)
            claimed = Lint.found(:package_posing, Folded.new(manifest.summary.to_s, flow: true), POSING["summary"], sure: false)
            { "title" => named, "summary" => claimed }.compact.map { |key, finding| [ finding, { key: } ] }
          end

          # The names of the files of a folder of the package, in order.
          def brought(folder, extension) = @files.keys.select { it.start_with?(folder) }.map { File.basename(it, extension) }.sort

          # An older record is written only when it fits the whole of today's fields (`schema_version`), so of the commands that
          # change a type one takes every field it requires: with none, a field that comes to be required closes the older ones.
          def judge_revises
            commands.select { it.act == "revise" }.group_by(&:type).each do |type, revises|
              needed = type.writable & type.required
              refuse :package_revise_short, key: type.name, fields: listed(needed) if revises.none? { (needed - it.fields).empty? }
            end
          end

          # What a file of the package declares, by name. The manifest lists the names, and they are those of the file.
          def part(declared, key, file, max:)
            names = declared.fetch(key, [])
            refuse_list key, :part_names unless names.is_a?(Array) && names.all?(String)
            refuse :package_parts_differ, file:, why: why(names.any? ? :file_missing : :file_unlisted, key:) unless names.any? == @files.key?(file)
            return {} if names.empty?

            document = StrictYaml.load(@files.fetch(file), file:)
            refuse :package_part, file:, key: file, why: why(:names, max:) unless document.is_a?(Hash) && document.size <= max
            refuse_differ :package_parts_differ, names, document.keys, file: file
            document.each_key { refuse :package_part, file:, key: Declarative.quote(it), why: why(:name) unless Part::NAME.match?(it) }
          end

          # What the manifest lists under `key` is no list of names.
          def refuse_list(key, reason, **) = refuse(:package_declarative, key: "declarative.#{key}", why: why(reason, **))

          # The names the manifest lists are those that are there, no more, no fewer and each once.
          def refuse_differ(reason, names, there, **)
            return if names.sort == there.sort

            alone, name = if (missing = (names - there).first) then [ :listed_alone, missing ]
            elsif (unlisted = (there - names).first) then [ :found_alone, unlisted ]
            else [ :listed_twice, names.tally.key(names.tally.values.max) ]
            end
            refuse reason, why: why(alone, name: Declarative.said(name)), **
          end

          def line?(text, max) = Declarative.line?(text, max)
          def why(...) = Declarative.why(...)
          def listed(...) = Declarative.listed(...)

          def refuse(reason, **values) = Declarative.refuse(reason, **values)
      end
    end
  end
end
