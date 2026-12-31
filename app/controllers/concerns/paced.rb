# How often one token may call (spec/01 §8): a loop gone wrong, an agent's or a script's, would hold all of Puma's threads and leave the
# owner's own pages waiting. It is no lock against guessing, which 40 random characters are already.
#
# - Counted by the token's digest, across the doors that share the count (the commands' JSON face and /mcp), so one agent never spends
#   another's. The strangers share one count: a key for each token would let whoever makes them up fill the store.
# - The owner's session is never counted, and what a tool call runs inside was counted at /mcp.
# - The counts are in the memory of the one process that answers: a refusal writes nothing, no disk is asked, and a restart forgets them.
# - `Retry-After` is the whole window, which is the most there can be left of it: who waits that long is always answered.
module Paced
  extend ActiveSupport::Concern

  WINDOW = 1.minute
  # Twenty a second for a whole minute, all of which may come at once. An agent's burst is a turn's parallel calls, or a script's loop.
  CALLS = 1_200
  # A prompt of the owner's each. The recall may wait a second for the memory, so this many hold one thread of the three.
  PROMPTS = 60
  # Calls with no token, or with one that was revoked, has expired or never was, by whoever has not the owner's session either.
  STRANGERS = 60

  STORE = ActiveSupport::Cache::MemoryStore.new(size: 1.megabyte)

  included do
    # Before everything else, the check of a form's token too, so a refusal costs one look at the token and no more.
    rate_limit to: CALLS, within: WINDOW, scope: "token", by: :bearer_digest, with: :refuse_the_pace, store: STORE, prepend: true, if: -> { paced? && bearer_token }
  end

  # One more call of a stranger's, and whether they made too many: asked once for each, before anything of it is read (JsonGuard, McpController).
  def self.strangers_spent? = STORE.increment("strangers", 1, expires_in: WINDOW) > STRANGERS

  private
    # The credential of the request's bearer token, when it is a live one Brain issued. Looked up once for the whole request, by the guard
    # when it came through it (JsonGuard).
    def bearer_token
      return @bearer_token if defined?(@bearer_token)

      @bearer_token = request.env.fetch(JsonGuard::CREDENTIAL) { Brain::BearerAuth.authenticate(Brain::BearerAuth.extract_bearer(request.authorization)) }
    end

    def bearer_digest
      AccessToken.digest(Brain::BearerAuth.extract_bearer(request.authorization))
    end

    def too_many
      response.headers["Retry-After"] = WINDOW.to_i.to_s
      Brain::Error::TooManyRequests.new(retry_after: WINDOW.to_i)
    end
end
