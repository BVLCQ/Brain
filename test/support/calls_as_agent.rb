require_relative "mcp_calls"

# A command's JSON face, called with a token Brain issued by each voice that is not the owner's own (P3-16b).
module CallsAsAgent
  include McpCalls

  VOICES = %i[ agent relay unattended ].freeze
  SOURCED = { prov: "observado", source: "SRC-0001" }.freeze

  private
    def call(voice, path, method: :post, **params)
      reset!
      params = params.merge(quote: "pode ligar") if voice == :relay
      public_send(method, "#{path}.json", params: params.to_json, headers: bearer(voice).merge("Content-Type" => "application/json"))
    end

    def bearer(voice)
      { "Authorization" => "Bearer #{(@tokens ||= {})[voice] ||= mcp_token(voice == :agent ? :write : voice)}" }
    end

    def sign_in_as_owner = get(dev_session_path)
end
