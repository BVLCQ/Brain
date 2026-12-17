# frozen_string_literal: true

require "json"
require_relative "failure"

module Brain
  module Cli
    # Where the CLI's token comes from, never the command line (spec/03 §4): a file only its owner reads (`--token-file`),
    # stdin (`--token-file -`), the `BRAIN_TOKEN` variable, or the CLI's config (`~/.config/brain/cli.json`, which
    # `brain auth login` writes 0600 with the address the token belongs to). A file anyone else may read is refused,
    # config included, as ssh refuses a private key others can read: the token in it may have been seen, and is not used.
    #
    # The config's token goes only to the address it was saved with, so pointing the CLI at another Brain (`--url`,
    # `BRAIN_URL`) never hands that Brain this one's token.
    #
    # Plain Ruby, no Rails: bin/brain loads it with the standard library alone.
    class Credentials
      # A token is one line of URL-safe characters; a file much longer than one is not a token file.
      FILE_LIMIT = 4096
      TOKEN = /\A[\x21-\x7E]+\z/
      # How a private file is opened: never through a link, never waiting on a pipe (where the platform has the flags).
      OPEN_FLAGS = %i[ NOFOLLOW NONBLOCK ].sum { File.const_defined?(it) ? File.const_get(it) : 0 }

      Settings = Data.define(:url, :token)

      def initialize(config_path:, env: ENV, stdin: $stdin, uid: Process.uid)
        @config_path = config_path
        @env = env
        @stdin = stdin
        @uid = uid
      end

      # The address to call and the token to call it with (nil when there is none, and Brain answers who to be).
      # `fallback_url` is the installed Brain's address, read only when nothing else names one.
      def settings(url: nil, token_file: nil, fallback_url: nil)
        url = present(url) || present(@env["BRAIN_URL"]) || config_url || present(fallback_url&.call)
        token = token_file ? read_token_file(token_file) : present(@env["BRAIN_TOKEN"]) || config_token_for(url)

        Settings.new(url:, token: token && checked(token.strip))
      end

      # The config, as long as only its owner may read it.
      def config
        @config ||= read_config
      end

      private
        def config_url
          present(config["url"])
        end

        def config_token_for(url)
          present(config["token"]) if same_address?(config["url"], url)
        end

        def same_address?(saved, wanted)
          saved.is_a?(String) && wanted.is_a?(String) && saved.sub(%r{/+\z}, "") == wanted.sub(%r{/+\z}, "")
        end

        def read_config
          parsed = JSON.parse(read_private(@config_path, FILE_LIMIT * 4, "O arquivo de configuração da CLI (#{@config_path})").to_s)
          raise Failure.new("usage", "A configuração da CLI (#{@config_path}) não é um objeto JSON: autorize este terminal de novo.") unless parsed.is_a?(Hash)

          parsed
        rescue Errno::ENOENT
          {}
        rescue JSON::ParserError
          raise Failure.new("usage", "A configuração da CLI (#{@config_path}) não é um JSON válido: autorize este terminal de novo.")
        rescue SystemCallError => e
          raise Failure.new("insecure_credentials", "Não consegui ler a configuração da CLI (#{@config_path}): #{e.class.name.split("::").last}.")
        end

        def read_token_file(path)
          path == "-" ? read_stdin : read_private_file(path)
        end

        # One line of printable ASCII, from whatever source: a newline or a control character in it would end up in the
        # Authorization header, and the error Ruby raises then would print the token.
        def checked(token)
          raise Failure.new("usage", "O token lido não é um token: uma linha só, sem espaços.") unless token.match?(TOKEN)

          token
        end

        def read_stdin
          @stdin.read(FILE_LIMIT + 1).tap do |text|
            raise Failure.new("usage", "O token lido da entrada padrão é longo demais.") if text.to_s.bytesize > FILE_LIMIT
          end
        end

        def read_private_file(path)
          text = read_private(path, FILE_LIMIT + 1, "O arquivo do token (#{path})")
          raise Failure.new("usage", "O arquivo do token (#{path}) é longo demais para ser um token.") if text.to_s.bytesize > FILE_LIMIT

          text
        rescue Errno::ENOENT
          raise Failure.new("usage", "O arquivo do token (#{path}) não existe.")
        rescue Errno::EACCES, Errno::EISDIR
          raise Failure.new("usage", "Não consegui ler o arquivo do token (#{path}).")
        end

        # Up to `limit` bytes of a private file. It is opened without following a link (NOFOLLOW: a link is refused by
        # the open itself) and without waiting on a pipe (NONBLOCK), and the checks read the open handle's own stat, so
        # nobody can swap the file between the check and the read.
        def read_private(path, limit, what)
          File.open(path, File::RDONLY | OPEN_FLAGS) do |file|
            refuse_unless_private(file.stat, what)
            file.read(limit).to_s
          end
        rescue Errno::ELOOP
          refuse_link(what)
        end

        def refuse_link(what)
          raise Failure.new("insecure_credentials", "#{what} precisa ser um arquivo comum, não um link: o token não foi usado.")
        end

        # A regular file, the user's own, that no group and nobody else may read or write.
        def refuse_unless_private(stat, what)
          if !stat.file?
            refuse_link(what)
          elsif stat.uid != @uid
            raise Failure.new("insecure_credentials", "#{what} é de outro usuário: o token não foi usado.")
          elsif stat.mode & 0o077 != 0
            raise Failure.new("insecure_credentials",
              "#{what} está aberto a outros usuários (permissões #{format("%04o", stat.mode & 0o7777)}): o token não foi usado. " \
              "Deixe o arquivo só seu (0600) e, se outra pessoa pode ter lido o token, revogue-o em Configurações › Agentes.")
          end
        end

        def present(value)
          value.is_a?(String) && !value.strip.empty? ? value : nil
        end
    end
  end
end
