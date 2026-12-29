# frozen_string_literal: true

require "json"
require "uri"
require_relative "failure"

module Brain
  module Cli
    # `brain <area> <verb> [args] [--flags]` → one call of the catalog (spec/03 §4, F-02). The catalog Brain serves
    # (`GET /commands.json`) is the only list of commands: the CLI holds none of its own, so a command an extension adds
    # while it is on is a CLI command too, and one it takes away is not.
    #
    # - The command is the longest run of leading words that names a catalog entry (`actions open` → `actions.open`;
    #   a hyphen stands for an underscore, so `plan add-deliverable` is `plan.add_deliverable`).
    # - The positionals after it fill the path's params first (`/tarefas/:id`), then the schema's required params in
    #   order: `brain actions open "Ligar para a farinheira" --due sex`.
    # - Each `--flag` is a property of the schema, typed by it: a boolean is `--flag` or `--no-flag`, a list repeats the
    #   flag, an object is JSON. A flag the schema does not list is refused here, as Brain would.
    # - A GET carries its params in the query; any other method in a JSON body, beside the relayed `quote`.
    # - A secret param (the schema's `writeOnly`, M-05) is never a flag nor an argument, where the shell's history and
    #   any `ps` would see it: it is read from the standard input, one line (spec/03 §4). A command with more than one
    #   takes each on a line that starts with its name (`secret=…`), and refuses a line that does not.
    #
    # Plain Ruby, no Rails: bin/brain loads it with the standard library alone.
    class Resolver
      Call = Data.define(:name, :method, :path, :params, :quote, :secrets) do
        def initialize(name:, method:, path:, params:, quote:, secrets: [])
          super
        end

        def query? = method == "GET"

        # What travels: the query's params, or the body with the owner's words beside them.
        def body
          query? ? nil : (quote ? params.merge("quote" => quote) : params)
        end

        def query
          query? ? params : nil
        end

        # The params as a simulation shows them: a secret only as that, never its value (M-05).
        def shown_params
          params.to_h { |field, value| [ field, secrets.include?(field) ? "(segredo)" : value ] }
        end
      end

      PATH_PARAM = /:(\w+)/
      # The most a secret read from the standard input may be.
      SECRET_LIMIT = 10_000
      BOOLEANS = { "true" => true, "false" => false }.freeze

      attr_reader :entries

      def initialize(entries)
        @entries = entries.select { it.is_a?(Hash) && it["name"].is_a?(String) }
      end

      def resolve(tokens, quote: nil, stdin: nil)
        entry, rest = command_for(tokens)
        positionals, params = read_flags(entry, rest)
        path = fill_path(entry, positionals)
        fill_required(entry, params, positionals)
        read_secrets(entry, params, stdin)
        refuse_missing(entry, params)

        method = entry["method"].to_s.upcase
        raise Failure.new("usage", "A citação (--quote) vai só num comando que grava; #{entry["name"]} só lê.") if quote && method == "GET"

        Call.new(name: entry["name"], method:, path:, params:, quote:, secrets: secrets(entry))
      end

      # The entries whose name starts with these words (`actions` → every `actions.*`), for help.
      def matching(words)
        prefix = name_of(words)
        entries.select { prefix.empty? || it["name"] == prefix || it["name"].start_with?("#{prefix}.") }
      end

      def find(name)
        entries.find { it["name"] == name }
      end

      def path_params(entry)
        entry["path"].to_s.scan(PATH_PARAM).flatten
      end

      def name_of(words)
        words.map { it.tr("-", "_") }.join(".")
      end

      # The params the command takes as secrets, from the standard input only.
      def secrets(entry)
        (entry.dig("schema", "properties") || {}).select { |_, spec| spec["writeOnly"] == true }.keys
      end

      private
        def command_for(tokens)
          words = tokens.take_while { !it.start_with?("-") }

          words.length.downto(1) do |count|
            if (entry = find(name_of(words.first(count))))
              return [ entry, tokens.drop(count) ]
            end
          end

          raise Failure.new("usage", words.empty? ? "Falta o comando." : "Não conheço o comando #{words.first(3).join(" ")}. A lista vem com --help.")
        end

        def read_flags(entry, tokens)
          properties = entry.dig("schema", "properties") || {}
          positionals = []
          params = {}
          tokens = tokens.dup

          while (token = tokens.shift)
            if token == "--"
              positionals.concat(tokens)
              break
            elsif token.start_with?("--")
              read_flag(token, tokens, properties, params)
            else
              positionals << token
            end
          end

          [ positionals, params ]
        end

        def read_flag(token, tokens, properties, params)
          flag, inline = token.delete_prefix("--").split("=", 2)
          field = flag.tr("-", "_")
          negated = inline.nil? && !properties.key?(field) && field.start_with?("no_") && properties.dig(field.delete_prefix("no_"), "type") == "boolean"
          field = field.delete_prefix("no_") if negated
          spec = properties[field] or raise Failure.new("usage", "O parâmetro #{field} não existe neste comando, ou o Brain o calcula sozinho.")
          refuse_secret_flag(field) if spec["writeOnly"] == true

          if spec["type"] == "boolean"
            value = negated ? false : boolean(field, inline || (BOOLEANS.key?(tokens.first) ? tokens.shift : "true"))
            store(params, field, spec, value)
          else
            raw = inline || tokens.shift or raise Failure.new("usage", "O parâmetro #{field} precisa de um valor.")
            store(params, field, spec, typed(field, spec, raw))
          end
        end

        def store(params, field, spec, value)
          if spec["type"] == "array"
            (params[field] ||= []) << value
          elsif params.key?(field)
            raise Failure.new("usage", "O parâmetro #{field} foi dado mais de uma vez.")
          else
            params[field] = value
          end
        end

        def typed(field, spec, raw)
          case spec["type"]
          when "integer" then Integer(raw, 10)
          when "number" then Float(raw).tap { raise ArgumentError unless it.finite? }
          when "object" then JSON.parse(raw).tap { raise TypeError unless it.is_a?(Hash) }
          when "array" then typed(field, spec["items"] || {}, raw)
          else raw
          end
        rescue ArgumentError, TypeError, JSON::ParserError
          raise Failure.new("usage", "O parâmetro #{field} precisa ser do tipo #{spec["type"]}.")
        end

        def boolean(field, raw)
          BOOLEANS.fetch(raw) { raise Failure.new("usage", "O parâmetro #{field} precisa ser do tipo boolean.") }
        end

        # The path's params, from the first positionals, each one a single segment.
        def fill_path(entry, positionals)
          entry["path"].to_s.gsub(PATH_PARAM) do
            field = Regexp.last_match(1)
            value = positionals.shift
            raise Failure.new("usage", "Falta o parâmetro #{field}.") if value.nil? || value.empty?
            raise Failure.new("usage", "O parâmetro #{field} não pode ser . nem ..") if %w[ . .. ].include?(value)

            URI.encode_uri_component(value)
          end
        end

        def fill_required(entry, params, positionals)
          properties = entry.dig("schema", "properties") || {}

          (Array(entry.dig("schema", "required")) - secrets(entry)).each do |field|
            break if positionals.empty?
            next if params.key?(field)

            spec = properties[field] || {}
            raw = positionals.shift
            store(params, field, spec, spec["type"] == "boolean" ? boolean(field, raw) : typed(field, spec, raw))
          end

          unless positionals.empty?
            takes = (path_params(entry) + Array(entry.dig("schema", "required"))).join(", ")
            raise Failure.new("usage", "Há argumentos demais para #{entry["name"]}#{" (ele recebe: #{takes})" unless takes.empty?}; " \
              "um texto com espaços vai entre aspas, e o resto como --parametro.")
          end
        end

        def refuse_secret_flag(field)
          raise Failure.new("usage", "O parâmetro #{field} é segredo: ele vem pela entrada padrão, nunca na linha de comando.")
        end

        # The secret, one line of the standard input, without its line break; none when nothing comes in.
        def read_secrets(entry, params, stdin)
          names = secrets(entry)
          return if names.empty? || stdin.nil?

          text = stdin.read(SECRET_LIMIT + 1).to_s
          raise Failure.new("usage", "O segredo da entrada padrão passa de #{SECRET_LIMIT} caracteres.") if text.length > SECRET_LIMIT

          lines = text.split(/\r?\n/)
          if names.size > 1
            params.merge!(named_secrets(names, lines))
          elsif lines.first.to_s.strip != ""
            params[names.first] = lines.first
          end
        end

        # Which of many secrets a line is, only the line can say: guessed by its place, one key would replace another, which never
        # comes back (P5-12). A refusal never says the line, which may be the key itself.
        def named_secrets(names, lines)
          lines.each.with_index(1).with_object({}) do |(line, number), given|
            next if line.strip.empty?

            name, value = line.split("=", 2)
            field = name.strip.tr("-", "_")
            unless value && names.include?(field)
              raise Failure.new("usage", "A linha #{number} da entrada padrão não diz de qual segredo é. Este comando tem mais de um: cada linha " \
                "começa pelo nome dele, assim: #{names.map { "#{it}=…" }.join(" ou ")}. Nada foi enviado.")
            end
            raise Failure.new("usage", "O segredo #{field} veio mais de uma vez na entrada padrão. Nada foi enviado.") if given.key?(field)
            raise Failure.new("usage", "O segredo #{field} veio vazio na entrada padrão. Nada foi enviado.") if value.strip.empty?

            given[field] = value
          end
        end

        # A missing secret says where it comes from: on a terminal nothing is read, so the owner pipes it in or redirects
        # a file, and it never lands in the shell's history.
        def refuse_missing(entry, params)
          missing = Array(entry.dig("schema", "required")).find { !params.key?(it) }

          if missing && secrets(entry).include?(missing)
            raise Failure.new("usage", "Falta o segredo #{missing}: ele vem pela entrada padrão, numa linha, de um arquivo (< arquivo) " \
              "ou por um pipe; digitado no terminal ele não é lido, e na linha de comando ficaria no histórico.")
          elsif missing
            raise Failure.new("usage", "Falta o parâmetro #{missing}.")
          end
        end
    end
  end
end
