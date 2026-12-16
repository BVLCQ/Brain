module Brain
  module Extensions
    # An extension's extension.yml (spec/11 §4), read strictly: a key it does not know, or a value of the wrong shape,
    # refuses the extension, so the manifest never says less than the extension does. Version ranges are only checked
    # for their syntax here; the Resolver decides whether they can be met.
    class Manifest
      NAME = /\A[a-z][a-z0-9_]{1,39}\z/
      VERSION = /\A[0-9]+\.[0-9]+\.[0-9]+\z/
      KEY = /\A[a-z][a-z0-9_]*\z/
      CAPABILITY = /\A[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+\z/
      LABEL = /[a-z0-9](?:[a-z0-9-]*[a-z0-9])?/
      HOST = /\A(?=.{1,253}\z)#{LABEL.source}(?:\.#{LABEL.source})+\z/
      # Where Configurações › Extensões files an extension (the owner's pick B of `ext-instaladas`, cards by category);
      # one that names none is filed under the last, `other`.
      CATEGORIES = %w[ memory sources portfolio calendar reports operations install other ].freeze

      # Every run of an extension's door is approved item by item on its exact payload (O-07, R7, ADR-0003).
      APPROVAL = "per_item_exact_payload"

      # The standing approvals a ruling names, by extension and door, each action with its mode (R7): J-05 and spec/06
      # door 6 approve the Drive folders' sync once, when the door is switched on. No other door may declare one, and no
      # manifest that does not come from `extensions/` (an `official` one) is granted one, whatever its name.
      STANDING_APPROVALS = { [ "opportunity_drive", "opportunity_drive" ] => { "sync" => "on_enable" } }.freeze

      FIELDS = %w[ name version requires_brain title summary category requires enhances requires_capability capabilities
        exports reads records doors routines egress outbound ].freeze

      attr_reader(*FIELDS)

      class << self
        def load(path, official = false)
          parse_yaml(File.read(path), official)
        end

        def parse_yaml(text, official = false)
          parse(YAML.safe_load(text, aliases: false), official)
        rescue Psych::Exception => error
          raise Refused.new(:manifest_unreadable, reason: error.class.name.demodulize)
        end

        # `official` is positional: callers hand the document as bare `"name" => …` pairs, which a keyword would swallow.
        def parse(document, official = false)
          new(document, official:)
        end
      end

      def initialize(document, official: false)
        raise Refused.new(:manifest_not_mapping) unless document.is_a?(Hash)

        @document = document
        # Only `true` is official: a hash a caller meant as a keyword (`official: false`) must not grant the approval.
        @official = official == true
        if (unknown = (document.keys - FIELDS).first)
          refuse(unknown.to_s)
        end

        @name = read("name") { it.is_a?(String) && NAME.match?(it) }
        @version = read("version") { it.is_a?(String) && VERSION.match?(it) }
        @requires_brain = read("requires_brain") { range?(it) }
        @title = read("title", nil) { it.nil? || it.is_a?(String) }
        @summary = read("summary", nil) { it.nil? || (it.is_a?(String) && it.present? && !it.match?(/[\r\n\u2028\u2029\u0085]/)) }
        @category = read("category", "other") { CATEGORIES.include?(it) }
        @requires = read("requires", {}) { dependencies?(it) }
        @enhances = read("enhances", {}) { dependencies?(it) }
        @requires_capability = read("requires_capability", []) { list_of?(it, CAPABILITY) }
        @capabilities = read("capabilities", []) { list_of?(it, CAPABILITY) }
        @exports = read("exports", {}) { it.is_a?(Hash) }
        @reads = read("reads", []) { it.is_a?(Array) && it.all?(String) }
        @records = read("records", []) { list_of?(it, KEY) && it.uniq.size == it.size }
        @doors = read("doors", {}) { doors?(it) }
        @routines = read("routines", []) { it.is_a?(Array) && it.all? { |routine| routine.is_a?(Hash) && KEY.match?(routine["name"].to_s) } }
        @egress = read("egress", []) { list_of?(it, HOST) }
        @outbound = read("outbound", []) { outbound_purposes?(it) }

        freeze
      end

      private
        def read(field, default = :required)
          value = @document.fetch(field) { default == :required ? nil : default }
          yield(value) ? value.freeze : refuse(field)
        end

        def refuse(field)
          raise Refused.new(:manifest_invalid, field:, extension: @document["name"].to_s.presence || "?")
        end

        def range?(value)
          value.is_a?(String) && value.present? && Gem::Requirement.new(*value.split)
        rescue Gem::Requirement::BadRequirementError
          false
        end

        def dependencies?(value)
          value.is_a?(Hash) && value.all? { |name, range| NAME.match?(name.to_s) && range?(range) }
        end

        def list_of?(value, pattern)
          value.is_a?(Array) && value.all? { it.is_a?(String) && pattern.match?(it) }
        end

        # Each door a mapping with its approval: every action it runs, each approved item by item on its exact payload,
        # or by the standing approval a ruling names for it.
        def doors?(value)
          value.is_a?(Hash) && value.all? do |door, fields|
            KEY.match?(door.to_s) && fields.is_a?(Hash) && approval?(door.to_s, fields["approval"])
          end
        end

        def approval?(door, approval)
          standing = @official ? STANDING_APPROVALS.fetch([ @document["name"], door ], {}) : {}

          approval.is_a?(Hash) && approval.any? &&
            approval.all? { |action, mode| KEY.match?(action.to_s) && [ APPROVAL, standing[action.to_s] ].compact.include?(mode) }
        end

        # The Outbound purposes the extension may call through Brain::Extensions.request, each on Outbound's closed list.
        def outbound_purposes?(value)
          value.is_a?(Array) && value.all? { it.is_a?(String) && ::Outbound.purpose?(it) } && value.uniq.size == value.size
        end
    end
  end
end
