# `index.json`: what the catalog has, one entry per extension, made by the catalog from the entries it admitted. An entry that is not
# whole is left out and the others stay: nothing is installed by what is here alone, since the package is read and judged again.
module Extension::Catalog::Index
  FORMAT = 1
  MAX_NESTING = 8
  LINE_MAX = 300

  MANIFEST = Brain::Extensions::Manifest
  SHAPES = {
    "name" => MANIFEST::NAME, "version" => MANIFEST::VERSION, "sha" => /\A\h{40}\z/, "digest" => /\Asha256:\h{64}\z/,
    "repo" => %r{\Ahttps://github\.com/[A-Za-z0-9-]{1,39}/[A-Za-z0-9._-]{1,100}\z}, "subdir" => %r{\A(?!.*\.\.)[A-Za-z0-9._/-]{1,200}\z},
    "category" => Regexp.union(MANIFEST::CATEGORIES.map { /\A#{it}\z/ })
  }.freeze
  LINES = %w[ title summary requires_brain ].freeze

  class << self
    def parse(text)
      document = JSON.parse(text, max_nesting: MAX_NESTING)
      raise Extension::Catalog::Unreadable, "not an index of format #{FORMAT}" unless document.is_a?(Hash) && document["format"] == FORMAT && document["entries"].is_a?(Array)

      document["entries"].select { sound?(it) }.map { it.slice(*SHAPES.keys, *LINES, "asks") }.uniq { it["name"] }
    rescue JSON::ParserError
      raise Extension::Catalog::Unreadable, "not JSON"
    end

    # Whether an entry says of a package what the package says of itself, all he read before his press. A kind of thing it asks for that
    # the entry does not have is asked for by nobody he told.
    def says?(entry, package)
      said = said_by(package)

      entry.slice(*said.keys.without("asks")) == said.except("asks") && said["asks"].all? { |kind, words| Array(entry["asks"][kind]).sort == words.sort }
    end

    # What a package says of itself, in an entry's words.
    def said_by(package)
      manifest = package.manifest
      asks = { "reads" => manifest.reads, "hosts" => manifest.egress, "credential" => [ manifest.credential ].compact, "routines" => manifest.routines.map { it["name"] },
        "requires" => manifest.requires.keys, "requires_capability" => manifest.requires_capability, "skills" => package.skills.map(&:name), "pages" => package.pages.keys }

      { "name" => manifest.name, "version" => manifest.version, "title" => manifest.title,
        "summary" => manifest.summary, "category" => manifest.category || "other", "requires_brain" => manifest.requires_brain, "asks" => asks }
    end

    # Of all an entry says, which is all the store shows of it: his press has this back, and another entry is another thing to accept, whatever
    # its files are. The order the catalog writes it in says nothing.
    def fingerprint(entry)
      said = [ *SHAPES.keys, *LINES ].sort.map { [ it, entry[it] ] }
      Digest::SHA256.hexdigest(JSON.generate([ said, entry["asks"].sort.map { |kind, words| [ kind, words.sort ] } ]))
    end

    private
      def sound?(entry)
        entry.is_a?(Hash) && SHAPES.all? { |field, shape| entry[field].is_a?(String) && shape.match?(entry[field]) } && LINES.all? { line?(entry[it]) } && asks?(entry["asks"])
      end

      # What it asks for, by kind, each a list of short words.
      def asks?(asks)
        asks.is_a?(Hash) && asks.all? { |kind, words| MANIFEST::KEY.match?(kind) && words.is_a?(Array) && words.all? { line?(it) } }
      end

      def line?(text) = Brain::Extensions::Declarative.line?(text, LINE_MAX)
  end
end
