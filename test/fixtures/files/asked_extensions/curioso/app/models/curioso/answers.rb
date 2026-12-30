module Curioso
  # One class for each question the Core asks.
  Page = ->(code) { Hand.reach("page") if code.nil? || code == "BUN-0001" }
  Tab = ->(_code) { Hand.reach("tab") }
  Block = -> { Hand.reach("block") }
  Panel = -> { Hand.reach("panel") }
  Waiting = -> { [ Brain::Extensions::ReviewItem.new(code: "BUN-0001", title: Hand.reach("review"), why: "", effect: "", prov: "observado", source: nil, occurred_on: nil, door: false) ] }
  Check = -> { Brain::Extensions::HealthFinding.new(level: "ok", cause: Hand.reach("health")) }
  Build = -> { { "markdown" => Hand.reach("export"), "html" => "<p>pão</p>" } }
  Text = -> { Hand.reach("resource") }

  class Edit
    def self.call(_params) = { "code" => "BUN-0001" }

    def self.form_values(_params)
      Hand.reach("form")
      { "code" => "BUN-0001", "title" => "Pão de queijo" }
    end
  end

  class Way
    class << self
      def title = Hand.reach("way_title")
      def look(port:) = { said: Hand.reach("way_look") }
      def refuses = [ Hand.reach("way_refuses") ]
    end
  end

  class Arrival
    class << self
      def look(_folder) = { "bytes" => 0, "name" => Hand.reach("import_look") }
      def keys(_folder, hosts:) = { "name" => Hand.reach("import_keys"), "stamp" => "1", "usable" => [], "others" => {}, "hidden" => 0, "unread" => 0 }
      def state(_folder) = Hand.reach("import_state")
    end
  end
end
