# Testar agora (spec/07 §6 step 5, ADR-0016 item 11): Brain starts the server an agent's registration names, exactly as
# the agent would (the same program and arguments, the agent's config folder, the token file), and calls a read tool
# through it: `brain_overview` (P4-04), Brain 2's panorama, which every token that reads may call.
#
# What it sends is fixed: `initialize`, its notification, and the one call, as JSON-RPC lines on stdin. What comes back
# is judged by the call's answer alone, and a refusal says which way it failed, never what the server printed.
module Harness::Probe
  TOOL = "brain_overview"
  CALL_ID = 2

  INPUT = [
    { jsonrpc: "2.0", id: 1, method: "initialize",
      params: { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "brain-testar-agora", version: "1" } } },
    { jsonrpc: "2.0", method: "notifications/initialized" },
    { jsonrpc: "2.0", id: CALL_ID, method: "tools/call", params: { name: TOOL, arguments: {} } }
  ].map { "#{JSON.generate(it)}\n" }.join.freeze

  extend self

  # Nothing, when the call answered; else a refusal: :probe_silent (no answer in time, or the server stopped before it),
  # :probe_unauthorized (Brain refused the token) or :probe_failed (an answer that is an error).
  def judge(result)
    answer = answer_in(result.out)

    if answer.nil?
      raise Harness::Refused.new(:probe_silent)
    elsif answer.dig("error", "data", "status") == 401
      raise Harness::Refused.new(:probe_unauthorized)
    elsif answer["error"] || answer.dig("result", "isError") || !overview?(answer)
      raise Harness::Refused.new(:probe_failed)
    end
  end

  private
    def answer_in(out)
      out.to_s.each_line.filter_map { parse(it) }.find { it.is_a?(Hash) && it["id"] == CALL_ID }
    end

    def parse(line)
      JSON.parse(line)
    rescue JSON::ParserError
      nil
    end

    # Brain 2's overview answers bare: today and the counts. A refusal would be an envelope, and an error.
    def overview?(answer)
      text = answer.dig("result", "content", 0, "text")
      text.is_a?(String) && parse(text).then { it.is_a?(Hash) && it.key?("today") && it.key?("counts") }
    end
end
