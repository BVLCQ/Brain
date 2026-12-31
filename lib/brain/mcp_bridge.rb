# frozen_string_literal: true

require "ipaddr"
require "json"
require "uri"
require_relative "safe_json"

module Brain
  # `brain mcp` (spec/03 §4 and §5): a stdio MCP bridge for agents that do not speak HTTP. It reads one JSON-RPC message
  # per line on stdin, POSTs each to Brain's /mcp with the terminal's token, and writes every answer as one line on
  # stdout, so the agent meets the same server, the same tools and the same refusals as over HTTP.
  #
  # The token is the one the CLI resolved and checked (bin/brain, P4-02: its config's file mode and owner, its
  # `--token-file`, its address rule); the bridge never reads the config itself, so no check is skipped or done twice.
  # It is sent only in the Authorization header, by plain http only to this computer, and never written anywhere.
  #
  # Every line it writes is JSON with no raw control character (Brain::SafeJson), so agent text cannot drive a
  # terminal. A request Brain does not answer with a result (a refused token, a connection that failed, an answer too
  # large) gets a JSON-RPC error with its own id, so the agent never waits for an answer that will not come.
  #
  # Stdlib only, like bin/brain, which loads it without Rails. It opens no connection itself (Brain's own code opens
  # none outside Outbound, J-07): `post` does, bin/brain's client, as AuthLogin's `verify` is. It starts no process.
  class McpBridge
    # A message longer than this is refused unread, like the server's own cap on a request (Declaration::BODY_MAX).
    LINE_LIMIT = 64 * 1024 * 1024
    # The most of an answer `post` reads before it gives up (TooLarge), counted as it arrives.
    RESPONSE_LIMIT = 16 * 1024 * 1024
    TOKEN = /\A[\x21-\x7e]{1,4096}\z/
    PROTOCOL_VERSION = /\A[0-9A-Za-z.-]{1,32}\z/

    # JSON-RPC's codes, and the one this bridge uses for Brain's refusals and failures (a server error).
    PARSE_ERROR = -32_700
    INVALID_REQUEST = -32_600
    BRAIN_ERROR = -32_000

    class TooLarge < StandardError; end

    # `post` takes the message's text and the request's headers, POSTs them to /mcp, and answers
    # `[status, content_type, body]`; it raises TooLarge past RESPONSE_LIMIT, and any other error when Brain cannot be
    # reached.
    def initialize(base_url:, token:, post:, input: $stdin, output: $stdout, err: $stderr)
      @base_url = base_url.to_s
      @given_token = token.to_s
      @post = post
      @input, @output, @err = input, output, err
      @protocol_version = nil
    end

    # 0 when stdin ends; 1 when the bridge cannot start (no usable token, an address the token may not travel to).
    def run
      unless TOKEN.match?(@given_token)
        refuse_start("este terminal não tem um token do Brain válido. Nada foi enviado.")
        return 1
      end
      token = @given_token
      unless address_allowed?(@base_url)
        refuse_start("o token só viaja por http até este computador, e por https para outro endereço; recusei #{origin(@base_url)}.")
        return 1
      end
      @headers = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream" }
      @token = token

      @output.sync = true if @output.respond_to?(:sync=)
      while (line = @input.gets("\n", LINE_LIMIT))
        # JSON-RPC on stdio is UTF-8 whatever the terminal's locale says (an agent may start the bridge with none).
        line = line.dup.force_encoding(Encoding::UTF_8)
        if line.bytesize >= LINE_LIMIT && !line.end_with?("\n")
          skip_rest_of_line
          write error_for(nil, PARSE_ERROR, "Mensagem grande demais para o Brain.")
        elsif !line.valid_encoding?
          write error_for(nil, PARSE_ERROR, "A linha não é UTF-8.")
        elsif !line.strip.empty?
          relay line.strip
        end
      end
      0
    end

    private
      def relay(line)
        ids = []
        message = parse_message(line) or return write(error_for(nil, PARSE_ERROR, "A linha não é um JSON válido."))
        ids = request_ids(message)
        status, content_type, body = @post.call(line, headers)

        if status.between?(200, 299)
          answered = answers(content_type, body.to_s).each do |answer|
            remember_protocol(message, answer)
            write answer
          end
          unanswered(ids, answered).each { write error_for(it, BRAIN_ERROR, "O Brain não respondeu a este pedido (#{status}).", status:) }
        else
          refused(ids, status, content_type, body.to_s)
        end
      rescue TooLarge
        ids.each { write error_for(it, BRAIN_ERROR, "A resposta do Brain passou do limite de #{RESPONSE_LIMIT / 1024 / 1024} MB.") }
      rescue StandardError => e
        ids.each { write error_for(it, BRAIN_ERROR, "Não consegui falar com o Brain (#{scrub(e.class.name)}: #{scrub(e.message)}).") }
      end

      def headers
        @protocol_version ? @headers.merge("MCP-Protocol-Version" => @protocol_version) : @headers
      end

      def parse_message(line)
        message = JSON.parse(line)
        message if message.is_a?(Hash) || message.is_a?(Array)
      rescue JSON::ParserError
        nil
      end

      # The requests in a message that wait for an answer: those with a method and an id (a notification has no id, and a
      # response to the server is no request).
      def request_ids(message)
        Array(message.is_a?(Array) ? message : [ message ]).filter_map do |item|
          item["id"] if item.is_a?(Hash) && item.key?("method") && item.key?("id")
        end
      end

      # The messages in an answer: one JSON object, or the data of each event of an SSE stream.
      def answers(content_type, body)
        texts = content_type.to_s.include?("text/event-stream") ? sse_data(body) : [ body ]
        texts.reject { it.strip.empty? }.filter_map { parse_message(it) }
      end

      def sse_data(body)
        body.split(/\r?\n\r?\n/).filter_map do |event|
          data = event.lines.filter_map { |line| line.chomp.delete_prefix("data:").delete_prefix(" ") if line.start_with?("data:") }
          data.join("\n") unless data.empty?
        end
      end

      # The requests an answer left without one (a body that was not JSON-RPC), so none waits forever.
      def unanswered(ids, answers)
        ids - answers.flat_map { |answer| Array(answer.is_a?(Array) ? answer : [ answer ]) }.filter_map { it["id"] if it.is_a?(Hash) }
      end

      # After initialize, every request names the protocol version the server chose (Streamable HTTP).
      def remember_protocol(message, answer)
        version = answer.is_a?(Hash) && answer.dig("result", "protocolVersion")
        if message.is_a?(Hash) && message["method"] == "initialize" && version.is_a?(String) && PROTOCOL_VERSION.match?(version)
          @protocol_version = version
        end
      end

      # Brain said no to the request itself (a token revoked or expired, a name that is not this machine's): each request
      # gets an error with its id, with what Brain said when it said something.
      def refused(ids, status, content_type, body)
        said = answers(content_type, body).filter_map { |answer| said_in(answer) }.first
        message = case status
        when 401 then "O Brain recusou o token deste terminal (401): ele foi revogado, expirou ou não existe. Autorize o terminal de novo."
        when 403 then "O Brain recusou o pedido (403)."
        else "O Brain respondeu #{status}."
        end
        message = "#{message} #{scrub(said)}" if said.is_a?(String)

        ids.each { write error_for(it, BRAIN_ERROR, message, status:) }
      end

      # A JSON-RPC error's message, or an OAuth challenge's description.
      def said_in(answer)
        return unless answer.is_a?(Hash)

        error = answer["error"]
        error.is_a?(Hash) ? error["message"] : answer["error_description"]
      end

      def error_for(id, code, message, status: nil)
        error = { "code" => code, "message" => message }
        error["data"] = { "status" => status } if status
        { "jsonrpc" => "2.0", "id" => id, "error" => error }
      end

      def write(message)
        @output.write("#{SafeJson.generate(message)}\n")
        @output.flush if @output.respond_to?(:flush)
      end

      def skip_rest_of_line
        while (rest = @input.gets("\n", LINE_LIMIT))
          break if rest.end_with?("\n")
        end
      end

      # The CLI's own address rule (Brain::Cli::Address), held again here because the bridge is where the token leaves:
      # plain http only to this computer, https anywhere, never with a user or a password.
      def address_allowed?(url)
        uri = URI.parse(url)
        return false unless %w[ http https ].include?(uri.scheme) && uri.host && !uri.host.empty? && uri.userinfo.nil?

        uri.scheme == "https" || loopback?(uri.host.delete_prefix("[").delete_suffix("]"))
      rescue URI::InvalidURIError
        false
      end

      def loopback?(host)
        host.casecmp?("localhost") || IPAddr.new(host).loopback?
      rescue IPAddr::Error
        false
      end

      def refuse_start(message)
        @err.puts("brain mcp: #{message}")
        nil
      end

      # Text from elsewhere (an error, an address), with no control character and never the token.
      def scrub(text)
        text = text.to_s.encode("UTF-8", invalid: :replace, undef: :replace)
        text = text.gsub(@token, "[token]") if @token
        text.gsub(/[\u0000-\u001f\u007f-\u009f  ]/, "")[0, 500]
      end

      # What a refusal names of an address: the scheme, the host and the port, never a user, a password, a path or a query
      # that may hold a secret; an address that does not parse is named by none of its text.
      def origin(url)
        uri = URI.parse(url)
        uri.host && uri.scheme ? scrub("#{uri.scheme}://#{uri.host}#{":#{uri.port}" if uri.port}") : "um endereço que não se lê"
      rescue URI::InvalidURIError
        "um endereço que não se lê"
      end
  end
end
