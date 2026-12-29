module Brain
  # The command layer's vocabulary (spec/03 §1, ADR-0002). A command is a REST action declared next to its controller
  # action (`Commandable`) and listed by `Commands::Catalog`, which `GET /commands.json` serves to the CLI, the MCP server
  # and the agent skill. The names below are the same ones an extension's command declares (Extensions::Points#command),
  # so the catalog of P3-02 holds both.
  module Commands
    # `read` changes nothing; the rest are ADR-0003's classes, which Autonomy::Policy judges by who speaks.
    KINDS = ([ "read" ] + Autonomy::Policy::TABLE.keys).freeze

    # How the owner's yes is gathered (spec/03 §1); P3-04 draws each one in the UI.
    GATES = %w[ none confirm exact_payload structural reason typed_consent ].freeze

    # The voices the catalog states a verdict for, in the order spec/03 §7 reads them; the owner at his phone is the last (ADR-0035 item 9).
    VOICES = %w[ owner relay agent unattended phone ].freeze
  end
end
