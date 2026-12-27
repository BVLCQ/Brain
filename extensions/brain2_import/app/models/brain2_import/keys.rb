module Brain2Import
  # The keys of a Brain 2 (`config/.env`, spec/09 §1, P9-02), read when the owner asks for them on the import's page and never
  # by the import. Only names leave it, and only the ones it knows: a line that does not parse, and any other name, which may be a
  # value (a key pasted alone, whose end is a `=`), are counted. The values leave by `values_of` alone.
  class Keys
    LINE = /\A(?:export\s+)?([^\s=]+)\s*=(.*)\z/
    # The name a line that does not parse was for.
    BROKEN = /\A(?:export\s+)?([A-Z][A-Z0-9_]*)/
    # Words in capitals joined by `_`, with no more than two digits at the end of each, whose last one says what it is.
    NAME = /\A(?=.{3,80}\z)(?:[A-Z]{1,20}\d{0,2}_)+(?:KEY|TOKEN|SECRET|ID|URL|PROVIDER)\z/
    # The memory's variables that end otherwise.
    SETTING = /\AHINDSIGHT_API_(?:(?:(?:RETAIN|REFLECT|CONSOLIDATION|MENTAL_MODEL_REFRESH)_)?LLM_(?:MODEL|MAX_CONCURRENT)|(?:EMBEDDINGS|RERANKER)_(?:OPENAI|COHERE|LITELLM_SDK|ZEROENTROPY|OPENROUTER)_(?:MODEL|DIMENSIONS|API_BASE)|RERANKER_MAX_CANDIDATES)\z/
    MAX_VALUE_BYTES = 4_000

    LLM = "HINDSIGHT_API_LLM_API_KEY"
    # Each part of the memory, and the name its key had there for each provider (Brain 2's providers.py, Hindsight's variables).
    SLOTS = {
      "llm" => Hash.new(LLM),
      "embeddings" => Hash.new("HINDSIGHT_API_EMBEDDINGS_OPENAI_API_KEY").merge("cohere" => "HINDSIGHT_API_EMBEDDINGS_COHERE_API_KEY"),
      "reranker" => { "fireworks" => "HINDSIGHT_API_RERANKER_LITELLM_SDK_API_KEY", "cohere" => "HINDSIGHT_API_RERANKER_COHERE_API_KEY",
        "custom" => "HINDSIGHT_API_RERANKER_COHERE_API_KEY", "zeroentropy" => "HINDSIGHT_API_RERANKER_ZEROENTROPY_API_KEY",
        "openrouter" => "HINDSIGHT_API_RERANKER_OPENROUTER_API_KEY" }
    }.freeze
    KEYLESS = [ nil, "local", "off" ].freeze
    # How Brain 2 named to Hindsight a provider that speaks as another; one not here goes by its own name.
    WIRES = {
      "llm" => { "fireworks" => "openai", "zai" => "openai", "custom" => "openai" },
      "embeddings" => { "fireworks" => "openai", "openai" => "openai", "custom" => "openai" },
      "reranker" => { "fireworks" => "litellm-sdk", "custom" => "cohere" }
    }.freeze

    # What the others are, by name; the first that matches.
    OTHERS = {
      "google" => /\AGOOGLE_/,
      "idle" => /\AHINDSIGHT_API_(?:LLM|EMBEDDINGS|RERANKER)_(?:[A-Z]+_)*API_KEY\z/,
      "settings" => /\AHINDSIGHT_API_.*(?:PROVIDER|BASE_URL)\z|#{SETTING}/,
      "gone" => /\A(?:HINDSIGHT_API_(?:TOKEN|(?:RETAIN|REFLECT|CONSOLIDATION|MENTAL_MODEL_REFRESH)_LLM_API_KEY)|GITHUB_TOKEN)\z/
    }.freeze
    KNOWN = Regexp.union(OTHERS.values)

    attr_reader :hidden, :unread

    def self.of(folder)
      new(folder.keys || raise(Brain::Extensions::Refused.new(:import_keys_missing, field: "folder")))
    end

    def initialize(bytes)
      @values, @broken, @hidden, @unread = {}, Set.new, 0, 0
      bytes.delete_prefix("\xEF\xBB\xBF".b).split(/\r?\n/).each { take(it.force_encoding(Encoding::UTF_8)) }
    end

    # The names, sorted by what they are: `usable`, each with the part of the memory and the provider it was for, and the others.
    # `hosts` are each provider's own, by part and name, as the Core has them.
    def sorted(memory, hosts:)
      usable = SLOTS.filter_map do |slot, names|
        provider, model, base_url = memory.values_at("#{slot}_provider", "#{slot}_model", "#{slot}_base_url")
        name = names[provider] unless provider.in?(KEYLESS)
        own = provider == "custom" ? [ host_of(base_url) ] : Array(hosts.dig(slot, provider))
        { "name" => name, "slot" => slot, "provider" => provider, "model" => model, "base_url" => base_url,
          "agrees" => agrees?(slot, provider, own), "said" => said?(slot, provider) } if @values.key?(name)
      end

      { "usable" => usable, "others" => (@values.keys - usable.pluck("name")).group_by { kind_of(it, memory) } }
    end

    def values_of(names) = @values.slice(*names)

    # What an error page, a console or a log would print of it.
    def inspect = "#<#{self.class.name}>"

    private
      def take(line)
        return lose(line.scrub) unless line.valid_encoding?
        return if line.strip.empty? || line.strip.start_with?("#")

        name, value = LINE.match(line.strip)&.captures
        value = value_in(value.strip) if name
        if value.nil? || value.bytesize > MAX_VALUE_BYTES then lose(line)
        elsif !KNOWN.match?(name) || !(NAME.match?(name) || SETTING.match?(name)) then @hidden += 1
        else
          @broken.delete(name)
          value.blank? ? @values.delete(name) : @values[name] = value
        end
      end

      # The last line of a name rules, so one that does not read leaves the name with no value: never with the one before.
      def lose(line)
        @unread += 1
        name = line.strip[BROKEN, 1] or return
        @values.delete(name)
        @broken << name
      end

      # Whether what this file says of the part's provider, by name or by address, is the provider of brain.toml: the key was made for
      # the one that this file's lines reach. A name two providers share says whose it is only with the address. What it says never leaves.
      def agrees?(slot, provider, hosts)
        wire, named, address = lines_of(slot, provider)
        return false if @broken.any? { it == named || address.match?(it) }

        said, reached = @values[named]&.strip&.downcase, @values.select { |name, _| address.match?(name) }.values.map { host_of(it) }
        return false if said && said != provider && (said != wire || reached.empty?)

        reached.all? { it && it.in?(hosts) }
      end

      # Whether this file says anything of whose the part's key is; when it does not, brain.toml alone does.
      def said?(slot, provider)
        _, named, address = lines_of(slot, provider)
        @values.any? { |name, _| name == named || address.match?(name) }
      end

      # What Hindsight calls the provider, and the names of the lines that say it and its address.
      def lines_of(slot, provider)
        wire, prefix = WIRES[slot].fetch(provider, provider), "HINDSIGHT_API_#{slot.upcase}_"
        [ wire, "#{prefix}PROVIDER", /\A#{prefix}(?:#{Regexp.escape(wire.upcase.tr("-", "_"))}_)?(?:BASE_URL|API_BASE)\z/ ]
      end

      def host_of(url)
        URI.parse(url.to_s.strip).host&.downcase
      rescue URI::Error
        nil
      end

      # A key of a part whose provider brain.toml does not say is not one Brain 2 left unused.
      def kind_of(name, memory)
        kind = OTHERS.find { |_, pattern| pattern.match?(name) }&.first
        kind == "idle" && !memory.key?("#{name[/\AHINDSIGHT_API_([A-Z]+)_/, 1].downcase}_provider") ? "unnamed" : kind
      end

      # As Docker's env file reads it: a quoted value ends where its quote does, and another one at a comment. nil when the quote never ends.
      def value_in(text)
        if (quote = text[/\A["']/]) then text[/\A#{quote}([^#{quote}]*)#{quote}\s*(?:#.*)?\z/, 1]
        else text.sub(/(?:\A|\s+)#.*\z/, "")
        end
      end
  end
end
