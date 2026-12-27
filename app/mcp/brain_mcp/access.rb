module BrainMcp
  # Who calls /mcp, as the verified token says (Brain::BearerAuth.verify, spec/03 §3): the raw token, which every tool
  # call hands back to the command layer, its scopes and its presence. It decides what the tool list shows (F-03): an
  # action the token holds the scope for, whose voice the autonomy policy does not refuse whatever the call brings.
  Access = Data.define(:token, :scopes, :presence) do
    def self.from(auth_info)
      new(token: auth_info.token.to_s, scopes: Array(auth_info.scopes).map(&:to_s), presence: auth_info.claims.to_h["presence"].to_s) if auth_info
    end

    # The voice the token can speak with at best: a `relay` token relays the owner when it quotes him (D-06), so it sees
    # what a relay may do; any other speaks as its presence.
    def voice
      presence == "agent" && relay? ? "relay" : presence
    end

    def relay? = scopes.include?("relay")

    # Read-only by default (F-03): a read needs `read` and a change `write`, never implied by one another. A write is shown
    # unless its class refuses the token's voice outright (an Auto-sync run's owner act, an agent's door without `relay`).
    # An agent's owner act is shown, though the row says it waits on the owner: he learns there what to ask for.
    def sees?(entry)
      scopes.include?(entry.declaration.required_scope) && !entry.declaration.refused_outright?(voice)
    end
  end
end
