# `/mcp`'s door (spec/03 §5): the pace of each token (Paced), and then the transport, whose answer goes out as it made it. No more of Rails
# than that: nothing here reads the body, which the transport caps, nor writes it in the log.
class McpController < ActionController::Metal
  include AbstractController::Callbacks
  include ActionController::RateLimiting
  include Paced

  before_action :refuse_the_pace, if: -> { !bearer_token && Paced.strangers_spent? }

  def serve
    self.response = BrainMcp::Endpoint.call(request.env)
  end

  private
    def paced? = true

    # In the protocol's own shape. The body was not read, so the request's id is not known, and JSON-RPC says null for that.
    def refuse_the_pace
      error = too_many
      body = { jsonrpc: "2.0", id: nil, error: { code: Brain::McpBridge::BRAIN_ERROR, message: error.message, data: { status: error.status, **error.details } } }
      self.response = [ error.status, { "content-type" => "application/json", "retry-after" => response.headers["Retry-After"] }, [ body.to_json ] ]
    end
end
