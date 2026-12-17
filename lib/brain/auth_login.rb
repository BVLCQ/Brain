# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "openssl"
require "securerandom"
require "socket"
require "uri"

module Brain
  # `brain auth login` (spec/03 §3, P4-01): the terminal gets a token by the owner's click on the "Autorizar" page.
  #
  # The terminal makes the token itself and never sends it anywhere but in the Authorization header of its own calls.
  # The address it opens in the browser carries only the token's SHA-256 digest, a one-time `state`, the ephemeral
  # loopback port it listens on and a name; none of them is a secret, so that address may sit in a command line and the
  # browser's history. When the owner clicks Autorizar, his session issues the token by its digest, and the browser comes
  # back to `http://127.0.0.1:<port>/callback?state=…`. The listener takes only that path with that state (compared in
  # constant time): any other request is answered 400 and waited past, so another local process can neither end the wait
  # nor hand the terminal a token, since what comes back never carries one. The token is then tried once against Brain,
  # and written to the CLI's config (0600, in a 0700 folder, by a rename), and never printed.
  #
  # Stdlib only, like bin/brain, which loads it without Rails.
  class AuthLogin
    CONFIRM_PATH = "/configuracoes/agentes/autorizar/confirmar"
    CALLBACK = "/callback"
    DENIED = "recusado"
    # How long one browser connection may take to send its request line, and how much of it is read.
    REQUEST_WAIT = 5
    REQUEST_LIMIT = 8192

    Outcome = Data.define(:status, :message)

    # `verify` answers the HTTP status Brain gives the token on a read (bin/brain's client; Brain's own code opens no
    # connection outside Outbound, J-07), and `open` hands the address to the browser.
    def initialize(base_url:, config_path:, verify:, name: nil, timeout: 300, open: nil, err: $stderr)
      @base_url = base_url.to_s.sub(%r{/+\z}, "")
      @config_path = config_path
      @verify = verify
      @name = name
      @timeout = timeout
      @open = open
      @err = err
    end

    # 0 when the terminal is authorized and its token saved; 4 when the owner said no or Brain refused the token; 1 when
    # the wait ran out or Brain could not be reached.
    def call
      token = SecureRandom.urlsafe_base64(32)
      digest = Digest::SHA256.hexdigest(token)
      state = SecureRandom.urlsafe_base64(32)

      server = TCPServer.new("127.0.0.1", 0)
      begin
        url = confirm_url(digest:, state:, port: server.addr[1])
        @err.puts "Código de conferência: #{match_code(digest)}"
        @err.puts "Abra este endereço no navegador, confira o código e clique em Autorizar:"
        @err.puts url
        @open&.call(url)

        case await(server, state)
        when :authorized then save(token)
        when :denied then finish(4, "Pedido recusado no navegador: nada foi salvo.")
        else finish(1, "O tempo acabou sem autorização: nada foi salvo. Rode o login de novo quando quiser.")
        end
      ensure
        server.close
      end
    end

    def match_code(digest)
      digest[0, 8].upcase.insert(4, "-")
    end

    private
      def confirm_url(digest:, state:, port:)
        query = URI.encode_www_form({ digest:, state:, callback_port: port, name: @name }.compact)
        "#{@base_url}#{CONFIRM_PATH}?#{query}"
      end

      # Waits for the browser's way back, at most the timeout in all. Each connection is read with its own short deadline,
      # so one that sends nothing cannot hold the wait.
      def await(server, state)
        deadline = now + @timeout

        loop do
          left = deadline - now
          return :timeout if left <= 0
          next unless IO.select([ server ], nil, nil, left)

          client = begin
            server.accept_nonblock
          rescue IO::WaitReadable, Errno::EINTR
            next
          end

          outcome = answer(client, state, [ deadline, now + REQUEST_WAIT ].min)
          return outcome if outcome
        end
      end

      # The judgement of one request: :authorized, :denied, or nil to keep waiting.
      def answer(client, state, deadline)
        method, target = read_request_line(client, deadline).to_s.split(" ", 3)
        path, query = target.to_s.split("?", 2)
        params = parse_query(query)

        if method == "GET" && path == CALLBACK && same?(params["state"], state)
          denied = params["error"] == DENIED
          respond client, 200, denied ? "Pedido recusado. Pode fechar esta aba." : "Pronto: o terminal recebeu a autorização. Pode fechar esta aba."
          denied ? :denied : :authorized
        else
          respond client, (path == CALLBACK ? 400 : 404), "Pedido inválido."
          nil
        end
      rescue SystemCallError, IOError
        nil
      ensure
        client.close unless client.closed?
      end

      def read_request_line(client, deadline)
        buffer = +""
        until buffer.include?("\r\n") || buffer.bytesize >= REQUEST_LIMIT
          left = deadline - now
          return nil if left <= 0 || !IO.select([ client ], nil, nil, left)

          case chunk = client.read_nonblock(REQUEST_LIMIT - buffer.bytesize, exception: false)
          when :wait_readable then next
          when nil then break
          else buffer << chunk
          end
        end
        buffer.lines.first&.chomp
      end

      def parse_query(query)
        URI.decode_www_form(query.to_s).to_h
      rescue ArgumentError
        {}
      end

      def same?(given, expected)
        given.is_a?(String) && OpenSSL.secure_compare(given, expected)
      end

      def respond(client, status, text)
        body = <<~HTML
          <!DOCTYPE html>
          <html lang="pt-BR"><meta charset="utf-8"><title>Brain</title><p>#{text}</p></html>
        HTML
        reason = { 200 => "OK", 400 => "Bad Request", 404 => "Not Found" }.fetch(status)
        client.write "HTTP/1.1 #{status} #{reason}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: #{body.bytesize}\r\n" \
          "Cache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n#{body}"
      end

      # Tries the token once against Brain before keeping it, so a token Brain does not know is never saved.
      def save(token)
        status = @verify.call(token)
        return finish(4, "O Brain não aceitou o token (HTTP #{status}): nada foi salvo.") unless status == 200

        write_config(token)
        finish(0, "Pronto: este terminal está autorizado. O token ficou na configuração da CLI, que só você lê.")
      rescue StandardError => e
        finish(1, "Não consegui falar com o Brain (#{e.class}): nada foi salvo.")
      end

      # The token and the address it belongs to, beside what the config already held: written whole to a 0600 file in
      # the config's 0700 folder, then renamed over it, so no reader ever sees half a file or a moment of wider modes.
      def write_config(token)
        folder = File.dirname(@config_path)
        FileUtils.mkdir_p(folder, mode: 0o700)
        File.chmod(0o700, folder)

        config = begin
          JSON.parse(File.read(@config_path))
        rescue Errno::ENOENT, JSON::ParserError
          {}
        end
        temporary = File.join(folder, ".#{File.basename(@config_path)}.#{Process.pid}.#{SecureRandom.hex(4)}")
        File.open(temporary, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
          file.write(JSON.pretty_generate(config.merge("url" => @base_url, "token" => token)))
          file.flush
          file.fsync
        end
        File.rename(temporary, @config_path)
      ensure
        File.unlink(temporary) if temporary && File.exist?(temporary)
      end

      def finish(code, message)
        @err.puts message
        code
      end

      def now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
  end
end
