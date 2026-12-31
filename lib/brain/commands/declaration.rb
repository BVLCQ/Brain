module Brain
  module Commands
    # What a controller action says about itself (spec/03 §1). Everything else a catalog entry shows comes from
    # somewhere that already knows it: the verb and path from the routes, who may call it from Autonomy::Policy, the
    # summary from the locale.
    #
    # `params` is a hash of name => type (`:string`) or name => { type:, required:, enum: }, the small type map the
    # JSON Schema is generated from; `scope` is the key an HTML form nests them under (`command_probe[title]`).
    # `gate` is how the owner's yes is gathered (Gate, P3-04); a `structural` or `reason` gate declares a `reason` text
    # param, which the gate, not the schema, requires: the owner's first submit has none, and his dialog asks it.
    # `irreversible` is true for a write with no inverse, and its reason is `commands.irreversible.<name>` in the locale;
    # `ui` is true when the HTML face has a control for it, or false, and the reason is `commands.no_ui.<name>`.
    # A text param takes `max:` to change its default length, and a list (`strings`) `max_items:` to cap how many it holds
    # and `max:` to cap each item's length. An integer takes `min:` and `max:`, its bounds. A `secret` is a text param that is written and never read back (M-05).
    # A list of objects (`objects`) takes `max_items:` and declares each item's `fields:`, in this same type map.
    # A text param is his words, which the log never has (Logged), unless it says `code: true`: a code, an hour or a day.
    #
    # An extension's command (P3-02) is `owner:` its extension and words itself from the extension's own locale: the
    # keys of its summary, its irreversible reason and its no-control reason are `summary_key`, `irreversible_key` and
    # `no_ui_key`; a Core command has none, and its words are under `commands.*.<name>`.
    #
    # `attended` is true for a command anyone present may call but an unattended Auto-sync run may not, which its class
    # alone would allow (a question's discard, D-09: the model refuses it too); the catalog and the tool list say so.
    # `agent_only` is the other way round: a command only an agent, Auto-sync or the system may call, which its class alone
    # would let the owner (a question's asking and its applied record, D-09: the model refuses him too).
    #
    # `in_person` is true for what the owner alone does, in his session: no agent does it, his words relayed or not (the
    # folder of his a door works in), though the class would let a relay. The model refuses them too.
    #
    # `decided` is true for the owner act an agent alone may do with a decider's yes (G-08), as its model's verb declares
    # (`acts … decided: true`). Any other owner act is refused to him whatever he brings, and the catalog says that.
    #
    # `owner_word` answers, beside the command, which decision of the owner's an agent alone or an unattended run could take
    # back by it (D-11): `:guarded` when there is one and the model stops it, which a row of an owner_word*_test.rb
    # proves, or, in words, why it can take back nothing. A command that writes and that an agent may call has one
    # (owner_word_sweep_test.rb); an owner act's class answers for it.
    #
    # `phone` is true for what the owner may do from his phone (N-14, Q-144), or the params he may give from there: a command with one that
    # no form shows (`input: :none`, or where a fact came from) lists them, and never that one. Silence is no, a read's too. It never opens a door, an approval, an agent's own command, one that is his in person, nor
    # one whose gate asks for more than a look (`phone?`), whatever the command says.
    class Declaration < Data.define(:name, :controller_path, :action, :kind, :gate, :inverse, :irreversible, :params, :scope, :example, :ui, :owner, :summary_key, :irreversible_key, :no_ui_key, :attended, :agent_only, :in_person, :decided, :owner_word, :phone)
      NAME = /\A[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+\z/
      # A text param is as long as this unless it says `max:`: no param takes a body of megabytes (spec/03 §1).
      MAX_LENGTH = 10_000
      # The most bytes of JSON a command is sent, which every door lets by: the JSON face (JsonGuard), /mcp (BrainMcp::Endpoint) and
      # `brain mcp` (Brain::McpBridge). A character takes 12 at most (an emoji escaped, `\ud83c\udf5e`), so no text may be declared longer
      # than what fits with 4 MiB left for the rest of the command.
      BODY_MAX = 64.megabytes
      LONGEST_TEXT = (BODY_MAX - 4.megabytes) / 12
      # A list param holds at most this many items, so no body carries a list of millions (review-pitfalls 3).
      MAX_ITEMS = 200
      # What an agent says about where a fact it writes came from (C-05): not a field of a form, which the owner's own page
      # never says (the server sets it), so a command that writes facts takes it with `**PROVENANCE` in its params.
      PROVENANCE = {
        prov: { type: :string, enum: %w[ doc observado declarado sem-fonte sistema ], input: :none },
        source: { type: :string, code: true, max: 500, input: :none }
      }.freeze
      TYPES = {
        string: { "type" => "string", "maxLength" => MAX_LENGTH }, integer: { "type" => "integer" }, number: { "type" => "number" },
        boolean: { "type" => "boolean" }, date: { "type" => "string", "format" => "date" },
        strings: { "type" => "array", "maxItems" => MAX_ITEMS, "items" => { "type" => "string", "maxLength" => MAX_LENGTH } }, object: { "type" => "object" },
        # A list of objects, each judged by the `fields:` it declares in this same type map (the facts of an artifact).
        objects: { "type" => "array", "maxItems" => MAX_ITEMS, "items" => { "type" => "object" } },
        # A secret the owner pastes (M-05): text no answer gives back (JSON Schema's `writeOnly`), which the CLI reads
        # from its standard input and never from a flag or an argument (spec/03 §4).
        secret: { "type" => "string", "maxLength" => MAX_LENGTH, "writeOnly" => true }
      }.freeze

      def self.build(name, controller_path:, action:, kind:, example:, ui:, gate: :none, inverse: nil, irreversible: false, params: {}, scope: nil, owner: "core",
        summary_key: nil, irreversible_key: nil, no_ui_key: nil, attended: false, agent_only: false, in_person: false, decided: false, owner_word: nil, phone: false)
        kind, gate = kind.to_s, gate.to_s
        raise ArgumentError, "#{name}: a name is <area>.<verb>" unless NAME.match?(name.to_s)
        raise ArgumentError, "#{name}: kind is one of #{KINDS.join(", ")}" unless KINDS.include?(kind)
        raise ArgumentError, "#{name}: gate is one of #{GATES.join(", ")}" unless GATES.include?(gate)
        raise ArgumentError, "#{name}: a read has no inverse and is never irreversible" if kind == "read" && (inverse || irreversible)
        raise ArgumentError, "#{name}: a command that writes declares its inverse, or why it is irreversible (R11, irreversible: true, the reason in the locale)" if kind != "read" && inverse.present? == (irreversible == true)
        raise ArgumentError, "#{name}: a decider's yes backs an owner act alone" if decided && kind != "owner_act"
        raise ArgumentError, "#{name}: ui is true, or false and the reason there is no control is in the locale" unless ui == true || ui == false
        raise ArgumentError, "#{name}: the example is the params of a valid call" unless example.is_a?(Hash)
        raise ArgumentError, "#{name}: owner_word is :guarded, or why the command takes nothing of the owner's back" unless owner_word.nil? || owner_word == :guarded || owner_word.is_a?(String) && owner_word.present?
        raise ArgumentError, "#{name}: phone is true, false, or the params a phone may give" unless phone.in?([ true, false ]) || phone.is_a?(Array)
        params = normalize(name, params)
        raise ArgumentError, "#{name}: a phone may give only params the command has" if phone.is_a?(Array) && (phone.map(&:to_s) - params.keys).any?
        unshown = params.select { |param, spec| spec[:input] == :none || PROVENANCE.key?(param.to_sym) }.keys
        if phone == true && unshown.any? || phone.is_a?(Array) && phone.map(&:to_s).intersect?(unshown)
          raise ArgumentError, "#{name}: phone lists the params a phone may give, and none that no form shows (#{unshown.join(", ")})"
        end
        if Gate::REASONED.include?(gate) && !(params.dig("reason", :type) == :string && !params.dig("reason", :required))
          raise ArgumentError, "#{name}: a #{gate} gate asks for a reason: declare reason: { type: :string } (the gate requires it, so the owner's dialog can ask it)"
        end

        new(name: name.to_s, controller_path:, action: action.to_s, kind:, gate:, inverse: inverse&.to_s, irreversible:,
          params:, scope: scope&.to_s, example: example.deep_stringify_keys.freeze, ui:, owner: owner.to_s,
          summary_key: summary_key&.to_s, irreversible_key: irreversible_key&.to_s, no_ui_key: no_ui_key&.to_s, attended: attended == true,
          agent_only: agent_only == true, in_person: in_person == true, decided: decided == true, owner_word:,
          phone: phone.is_a?(Array) ? phone.map(&:to_s).freeze : phone).tap { Logged.learn(it) }
      end

      def self.normalize(name, params)
        params.to_h do |key, spec|
          spec = { type: spec } unless spec.is_a?(Hash)
          raise ArgumentError, "#{name}: #{key} has no known type (#{TYPES.keys.join(", ")})" unless TYPES.key?(spec[:type])
          raise ArgumentError, "#{name}: #{key} takes more than any door lets by (#{LONGEST_TEXT} characters)" if spec[:max].to_i > LONGEST_TEXT && spec[:type] != :integer
          raise ArgumentError, "#{name}: #{key} is a list of objects, which declares its fields:" if (spec[:type] == :objects) != spec.key?(:fields)
          spec = spec.merge(fields: normalize(name, spec[:fields])) if spec.key?(:fields)
          [ key.to_s, spec.freeze ]
        end.freeze
      end
      private_class_method :normalize

      def read? = kind == "read"

      def agent_only? = agent_only
      def in_person? = in_person

      # Whether the owner may call it from his phone: it says so, and it is nothing a phone is never given.
      def phone?
        phone != false && !kind.in?(%w[ door approval ]) && gate.in?(%w[ none confirm ]) && !agent_only && !in_person
      end

      # Whether a phone may give the param.
      def phone_takes?(param) = phone? && (phone == true || phone.include?(param.to_s))

      # The scope a token needs: reading is `read`, every change `write` (F-03).
      def required_scope = read? ? "read" : "write"

      def summary = I18n.t(summary_locale)

      # Why it has no inverse, from the locale; nil for a command that has one.
      def irreversible_reason = (I18n.t(irreversible_locale) if irreversible)

      # True, or the reason the HTML face has no control, from the locale.
      def ui_note = ui || I18n.t(no_ui_locale)

      # Where its words are in the locale: the Core's scope, or the extension's own keys.
      def summary_locale = summary_key || "commands.summaries.#{name}"
      def irreversible_locale = irreversible_key || "commands.irreversible.#{name}"
      def no_ui_locale = no_ui_key || "commands.no_ui.#{name}"

      # The params' JSON Schema (draft 2020-12), from the type map. Strict: a name it does not list is refused as
      # `usage`, which is how a derived field sent as input (progress, health, a code) is caught.
      def schema
        object_schema(params)
      end

      def object_schema(fields)
        properties = fields.to_h do |key, spec|
          [ key, property(spec) ]
        end
        required = fields.select { |_, spec| spec[:required] }.keys

        { "type" => "object", "properties" => properties, "required" => required, "additionalProperties" => false }
      end
      private :object_schema

      def property(spec)
        TYPES.fetch(spec[:type]).merge(spec.slice(:enum).stringify_keys.transform_values { it.map(&:to_s) }).tap do |property|
          property["maxLength"] = spec[:max] if spec[:max] && property.key?("maxLength")
          if property["type"] == "integer"
            property["minimum"] = spec[:min] if spec[:min]
            property["maximum"] = spec[:max] if spec[:max]
          end
          if property["type"] == "array"
            property["maxItems"] = spec[:max_items] if spec[:max_items]
            # A new hash: TYPES' `items` is shared by every list param.
            property["items"] = property["items"].merge("maxLength" => spec[:max]) if spec[:max]
            property["items"] = object_schema(spec[:fields]) if spec[:fields]
          end
        end
      end
      private :property

      # Who may call it, by the voices spec/03 §7 reads: `allowed`, an F-06 code (the refusal), or what a request can
      # still add: `hard_signal` (an Evidence the model checks) or `verdict` (a decider's yes, for the act that takes one).
      # presence_words_test.rb holds every one of them to what the model answers.
      def presence
        VOICES.to_h { [ it, refused_voice(it) || (read? || it == "phone" ? "allowed" : word_for(it)) ] }
      end

      def word_for(voice)
        cell = Autonomy::Policy.cell(kind, voice)
        cell == :verdict && !decided ? "gate_required" : cell.to_s
      end
      private :word_for

      # Whether the command layer refuses the voice before anything is read, whatever the call brings (Commandable). A voice
      # no caller of a command speaks with is refused.
      def refused_outright?(voice)
        VOICES.exclude?(voice) || refused_voice(voice).present? || !read? && Autonomy::Policy.cell(kind, voice).is_a?(String)
      end

      # The refusal this command adds to its class's for a voice, or nil. A phone's is asked of a read too.
      def refused_voice(voice)
        return "forbidden_presence" if voice == "phone" && !phone?

        if !read? && (attended && voice == "unattended" || agent_only && voice.in?(%w[ owner relay ]) || in_person && voice != "owner")
          "forbidden_presence"
        end
      end
    end
  end
end
