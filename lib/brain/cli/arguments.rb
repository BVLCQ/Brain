# frozen_string_literal: true

require_relative "failure"

module Brain
  module Cli
    # The command line, split into the CLI's own options and the rest (spec/03 §4). The rest is the command's: its words
    # (`actions open`), its positionals and its `--flags`, which the catalog's schema reads (Resolver), or a built-in
    # subcommand's (`auth login --name …`). Only the options below are taken out, wherever they stand; `--` ends them. No
    # catalog param may share one of their names (CatalogParityTest), or the CLI would take it for its own.
    #
    # A secret is never an option: `--token` and its kin are refused before anything is read or sent, and the refusal
    # names the option, never the value that came with it.
    #
    # Plain Ruby, no Rails: bin/brain loads it with the standard library alone.
    class Arguments
      FORMATS = { "--json" => :json, "--md" => :md, "--quiet" => :quiet }.freeze
      # What a catalog param may not be called: the options above and below, without their dashes.
      OWN = (%w[ --json --md --quiet --dry-run --help --version --url --token-file --quote ]).map { it.delete_prefix("--").tr("-", "_") }.freeze
      SWITCHES = %w[ --dry-run --help -h --version ].freeze
      VALUED = %w[ --url --token-file --quote ].freeze

      # Options that would put a credential on the command line, where the shell history and any `ps` see it.
      # Their names, as a param's.
      SECRETS = %w[ token access_token api_key key secret password passwd passphrase credential credentials ].freeze
      SECRET = /\A--(?:#{SECRETS.join("|").gsub("_", "[-_]")})(?:=|\z)/i

      attr_reader :format, :url, :token_file, :quote, :rest

      def self.parse(argv)
        new.tap { it.send(:parse, argv) }
      end

      def initialize
        @format = :json
        @switches = []
        @rest = []
      end

      def dry_run? = @switches.include?("--dry-run")
      def help? = @switches.include?("--help") || @switches.include?("-h")
      def version? = @switches.include?("--version")

      # `--agent` asks for the agents' help beside `--help`, and is otherwise a command's own flag, left in the rest
      # (`brain skill install --agent claude`, spec/03 §4).
      def agent? = help? && rest.include?("--agent")

      # The command's words: the positionals before its first flag (`actions open` of `actions open "Ligar" --due sex`).
      def words
        rest.take_while { !it.start_with?("-") }
      end

      private
        def parse(argv)
          tokens = argv.dup

          while (token = tokens.shift)
            if token == "--"
              @rest.push("--", *tokens)
              break
            elsif token.match?(SECRET)
              refuse_secret(token)
            elsif FORMATS.key?(token)
              @format = FORMATS[token]
            elsif SWITCHES.include?(token)
              @switches << token
            elsif (name = VALUED.find { token == it || token.start_with?("#{it}=") })
              assign(name, token.include?("=") ? token.split("=", 2).last : take_value(name, tokens))
            else
              @rest << token
            end
          end
        end

        def take_value(name, tokens)
          value = tokens.shift
          raise Failure.new("usage", "A opção #{name} precisa de um valor.") if value.nil?

          value
        end

        def assign(name, value)
          case name
          when "--url" then @url = value
          when "--token-file" then @token_file = value
          when "--quote" then @quote = value
          end
        end

        def refuse_secret(token)
          raise Failure.new("usage",
            "#{token.split("=", 2).first} não é uma opção: um segredo nunca vai na linha de comando, onde o histórico e outros " \
            "programas o veem. Nada foi enviado. O token vem da configuração da CLI, de um arquivo só seu (--token-file) ou da " \
            "entrada padrão (--token-file -).")
        end
    end
  end
end
