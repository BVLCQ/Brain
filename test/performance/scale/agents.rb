# What an agent calls the most, by a token over the JSON face, the MCP read tools, and the recall hook with no memory server.
# Each call is a token's of its own, so none of them meets the pace a token has to keep (Paced).
def token = Current.set(presence: "owner") { AccessToken.issue(name: "Medida", scopes: %w[ read write relay ]).token }

session = ActionDispatch::Integration::Session.new(Rails.application)
session.host! "127.0.0.1"
answered = -> {
  raise "answered #{session.response.status}: #{session.response.body.truncate(200)}" unless session.response.successful?
  session.response.body.bytesize
}

[ "/commands", "/planejamento", "/revisao/fila", "/documentos/caixa", "/pessoas/nomes/resolucao?who=marina-demo",
  "/memoria/recordar?question=forno", "/memoria/dossie?ref=marina-demo",
  "/memoria/dossie?ref=PROJ-1", "/configuracoes/saude", "/fontes/leitura" ].each do |path|
  READINGS.take("GET #{path} (JSON)", before: -> { token }) do |bearer|
    session.get path, headers: { "Authorization" => "Bearer #{bearer}", "Accept" => "application/json" }
    answered.call
  end
end

arguments = { "brain_search" => { query: "conferir" }, "brain_project" => { id: "PROJ-1" }, "brain_person" => { name: "marina-demo" }, "brain_actions" => {},
  "process" => { id: "PROC-0001" }, "opportunity" => { id: "OPP-0001" }, "brain_read" => { path: "SRC-0001" }, "brain_query" => { entity: "actions", open: true } }
calls = BrainMcp::ReadTools.names.map { [ it, arguments.fetch(it, {}) ] } + [ [ "brain_actions", { include_closed: true } ], [ "brain_query", { sql: "SELECT COUNT(*) FROM tasks" } ] ]
calls.each do |tool, given|
  READINGS.take("MCP #{tool} #{given.to_json if given.any?}", before: -> { token }) do |bearer|
    session.post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: tool, arguments: given } }.to_json,
      headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "Authorization" => "Bearer #{bearer}" }
    raise session.response.body.truncate(300) if session.response.parsed_body.dig("result", "isError") || session.response.parsed_body["error"]
    answered.call
  end
end

{ "/hooks/recall, found" => "o que ficou decidido sobre o forno?", "/hooks/recall, a long prompt" => "conferir organizar encomendar testar separar " * 30 }.each do |name, prompt|
  READINGS.take(name, before: -> { token }) do |bearer|
    session.post "/hooks/recall", params: { prompt: }.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer #{bearer}" }
    answered.call
  end
end
