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
