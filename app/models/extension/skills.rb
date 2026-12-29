# The skills of the extensions that are on, as Conectar writes them in an agent's folder (F-07, spec/11 §7, ADR-0030 item
# 5). Each is a text his agent will follow, so none gets there but by the owner's press on Agentes, which names each
# extension and says which is not Brain's: `token` is what he was shown, by content, and only what still matches it is
# written. A start, a load or a round never writes one, and `brain skill install` only those that ship with Brain, whose
# texts are as much Brain's own as its prompts (P4-13f, ADR-0019 item 35).
class Extension::Skills
  INDEX = "extensions/index.md"

  # What of a skill leaves Brain, to an agent or to its folder. This is the one list: an offer is made of these fields and
  # no other, so the pages show it, the fingerprint covers it and what is sent is built from it. A field that is not here
  # is sent to nobody.
  SENT = %i[ name description argument body ].freeze

  # One extension's skills: its origin (one of Extension::KINDS), and its files as they are written, each saying first
  # which extension it is of.
  Offer = Data.define(:extension, :title, :origin, :prompts) do
    def brain? = origin == "official"

    # By what the package says, never by Brain's words around it: an update that changes those, or adds a field nothing
    # sends, asks him nothing again.
    def token = "#{extension}@#{Digest::SHA256.hexdigest([ origin, prompts.map { it.to_h.slice(*SENT).compact } ].to_json)}"

    def files
      prompts.to_h { [ path(it), text(it) ] }
    end

    # The same as MCP prompts (BrainMcp::Prompts): whose each is comes first, in its text and where it is listed.
    def served
      prompts.map { it.with(description: "#{whose} #{said(it.description)}", argument: it.argument&.then { |argument| said(argument) }, body: text(it)) }
    end

    # Its lines of the index of those that are not Brain's: each file, whose it is and what it is for.
    def lines
      prompts.map { "- `#{path(it).delete_prefix("extensions/")}`: #{said(it.description)}. #{whose}" }
    end

    private
      def text(prompt) = Brain::SkillPack.said_first(whose, prompt)

      def path(prompt) = Brain::SkillPack.extension_path(extension, prompt)

      # What a package says of its skill is quoted, since it stands beside Brain's words in one line (ADR-0030 item 13).
      def said(words) = origin == "declarative" ? "“#{words}”" : words

      def whose
        brain? ? Brain::SkillPack.official(extension) : I18n.t("extensions.skills.of", extension: "`#{extension}`", origin: I18n.t(origin, scope: "extensions.skills.origins"))
      end
  end

  class << self
    # The skills of the extensions that are on, by name; a package's, only while they are the ones he accepted when he read
    # them last (Q-74).
    def offered = read.first

    # Those of the packages that are on whose text changed since, or came later: nobody gets them until he reads them.
    def unread = read.last

    # What the extensions `names` bring, on or not: what the dialog shows him before one goes on.
    def of(names)
      Brain::Extensions.registry.entries(:skill).select { names.include?(it.extension) }.group_by(&:extension).sort.map do |name, entries|
        Offer.new(extension: name, title: Brain::Extensions.registry.manifest(name).title || name, origin: origin(name), prompts: entries.map { sent(it.attributes[:prompt]) })
      end
    end

    # The fingerprint of a declarative package's skills, loaded or not.
    def token(package)
      Offer.new(extension: package.name, title: package.manifest.title, origin: "declarative", prompts: package.skills.map { sent(it) }).token
    end

    # The fingerprint of each skill's text, by name.
    def texts_of(package) = package.skills.to_h { [ it.name, Digest::SHA256.hexdigest(it.to_h.slice(*SENT).compact.to_json) ] }

    # The skills of the extensions that ship with Brain and are on, by extension: what the catalog answers `brain skill
    # install` with, by name. With `tokens`, only those he said yes to.
    def official(tokens = nil)
      offered.select { it.brain? && (tokens.nil? || tokens.include?(it.token)) }.to_h { [ it.extension, it.prompts ] }
    end

    # The files of the offers that are not Brain's and he said yes to (`tokens`), the index among them; none when there is
    # none.
    def files(tokens)
      offers = offered.reject(&:brain?).select { tokens.include?(it.token) }
      return {} if offers.empty?

      index = "# #{I18n.t("extensions.skills.title")}\n\n#{I18n.t("extensions.skills.rule")}\n\n#{offers.flat_map(&:lines).join("\n")}\n"
      offers.map(&:files).reduce({ INDEX => index }, :merge)
    end

    private
      def read
        offers = of(Brain::Extensions.slots(:skill).map(&:extension))
        accepted = Extension.accepted_skills(offers.map(&:extension))
        offers.partition { it.origin != "declarative" || accepted[it.extension] == it.token }
      end

      def sent(prompt) = prompt.class.new(**prompt.to_h.to_h { |field, value| [ field, (value if SENT.include?(field)) ] })

      def origin(name)
        if Brain::Extensions.registry.packages.key?(name) then "declarative"
        elsif Brain::NativeExtensions.loaded.include?(name) then Extension::Native::KIND
        else "official"
        end
      end
  end
end
