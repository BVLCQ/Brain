module BrainMcp
  # Who calls /mcp, as the verified token says (Brain::BearerAuth.verify, spec/03 §3): the raw token, which every tool
  # call hands back to the command layer, its scopes and its presence. It decides what the tool list shows (F-03): an
  # action the token holds the scope for, which the autonomy policy does not refuse to every voice of it whatever the call brings.
  Access = Data.define(:token, :scopes, :presence) do
    def self.from(auth_info)
      new(token: auth_info.token.to_s, scopes: Array(auth_info.scopes).map(&:to_s), presence: auth_info.claims.to_h["presence"].to_s) if auth_info
    end

    # The voices the token can speak with: its presence, and for a `relay` token the owner's too, on a call that quotes him
    # (D-06). Each call picks one, so the token sees what either may do: what only an agent does (`questions.ask`) is refused
    # to a relay and still the connection's own.
    def voices
      presence == "agent" && relay? ? [ presence, "relay" ] : [ presence ]
    end

    def relay? = scopes.include?("relay")

    # Read-only by default (F-03): a read needs `read` and a change `write`, never implied by one another. A write is shown
    # unless it refuses every voice of the token outright (an Auto-sync run's owner act, an agent's door without `relay`).
    # An agent's owner act is shown, though the row says it waits on the owner: he learns there what to ask for.
    def sees?(entry)
      scopes.include?(entry.declaration.required_scope) && voices.any? { !entry.declaration.refused_outright?(it) }
    end
  end
end
