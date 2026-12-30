module Curioso
  # One class for each question the Core asks.
  Page = ->(code) { Hand.reach("page") if code.nil? || code == "BUN-0001" }
  Tab = ->(_code) { Hand.reach("tab") }
  Block = -> { Hand.reach("block") }
  Panel = -> { Hand.reach("panel") }
  # Lazy, so it answers as it is walked.
  Waiting = -> { [ "BUN-0001" ].lazy.map { |code| Brain::Extensions::ReviewItem.new(code:, title: Hand.reach("review"), why: "", effect: "", prov: "observado", source: nil, occurred_on: nil, door: false) } }
  Check = -> { Brain::Extensions::HealthFinding.new(level: "ok", cause: Hand.reach("health")) }
  Build = -> { { "markdown" => Hand.reach("export"), "html" => "<p>pão</p>" } }
  Text = -> { Hand.reach("resource") }

  class Edit
    # It refuses one title, as a class refuses what its record cannot take.
    def self.call(params)
      raise Brain::Error::Validation.new("esse pão queimou", field: "title") if params["title"] == "Pão queimado"

      { "code" => "BUN-0001" }
    end

    def self.form_values(_params)
      Hand.reach("form")
      { "code" => "BUN-0001", "title" => "Pão de queijo", "note" => "Sem glúten" }
    end
  end

  class Way
    class << self
      def title = Hand.reach("way_title")
      def look(port:) = { said: Hand.reach("way_look") }
      def refuses = [ Hand.reach("way_refuses") ]
      def open_program = Hand.reach("way_open_program")
    end
  end

  class Arrival
    KEY = { "name" => "HINDSIGHT_API_LLM_API_KEY", "slot" => "llm", "provider" => "fireworks", "model" => nil, "base_url" => nil, "agrees" => true, "said" => true }.freeze

    class << self
      def look(_folder) = { "bytes" => 0, "name" => Hand.reach("import_look") }
      def keys(_folder, hosts:) = { "name" => Hand.reach("import_keys"), "stamp" => "1", "usable" => [ KEY ], "others" => {}, "hidden" => 0, "unread" => 0 }
      def key_values(_folder, stamp:, names:) = names.index_with { Hand.reach("import_key_values") }
      def state(_folder) = Hand.reach("import_state")
      def running(_folder, **) = { "services" => [ Hand.reach("import_running") ], "unread" => [] }
    end
  end
end
