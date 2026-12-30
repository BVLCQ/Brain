# frozen_string_literal: true

require "json"
require_relative "terminal"
require_relative "resolver"

module Brain
  module Cli
    # The CLI's help, from the catalog (spec/03 §4): `--help` lists the commands of an area with their summaries, and
    # `--help --agent` is the compact description an agent reads, one block per command, with every flag, its type or
    # choices, who may call it and a working example. Every text that came from Brain is cleaned for the terminal.
    #
    # Plain Ruby, no Rails: bin/brain loads it with the standard library alone.
    module Help
      # What a shell prints back as it is: anything else goes between single quotes.
      BARE = %r{\A[\w@%+=:,./-]+\z}

      # The built-in subcommands and the CLI's own options, which no catalog lists.
      USAGE = <<~TEXT
        Uso: brain [opções] <área> <verbo> [argumentos] [--parametro valor …]

        Os comandos vêm do catálogo do Brain: a lista de uma área sai com brain <área> --help, e a descrição para agentes
        com --help --agent.

        Subcomandos próprios:
          commands             o catálogo inteiro (--json, o padrão, ou --md)
          health               as verificações de Saúde
          auth login           autoriza este terminal pelo navegador (--name NOME, --no-browser)
          open                 abre o Brain, como o ícone do app
          start                liga o serviço do Brain e não abre nada (o que a janela instalada chama)
          icon install         instala o ícone do app
          mcp                  ponte MCP por stdio, para agentes que não falam HTTP
          extensions new NOME        cria a pasta de uma extensão nova (--in PASTA, ou --draft)
          extensions validate PASTA  confere um pacote com as regras do Brain e do catálogo; de uma nativa, roda o código para ver se carrega: só a sua, ou em que você confia
          extensions preview PASTA   abre o pacote num Brain descartável, com a padaria demo, até o comando terminar
                                     com --draft, a pasta é um rascunho do Brain, dito pelo nome, que o dono acompanha na página
          skill install        instala a skill do Brain num agente (--agent claude|codex|cursor|hermes, --force)

        Opções:
          --json               o envelope JSON (o padrão)
          --md                 uma leitura para pessoas, sem sequências de controle do terminal
          --quiet              só o campo data
          --dry-run            mostra a chamada que faria, sem enviá-la
          --quote TEXTO        as palavras do dono, para um token que o retransmite (relay)
          --url URL            o endereço do Brain (http só neste computador)
          --token-file ARQ     o token, de um arquivo só seu (0600), ou da entrada padrão com -
          --help [--agent]     esta ajuda, ou a de uma área
          --version            a versão

        O token nunca vai na linha de comando: vem da configuração da CLI, de BRAIN_TOKEN ou de --token-file.
      TEXT

      # What an agent relaying the owner sends through each gate (spec/03 §1, P3-04): his literal yes as the quote, and the
      # reason the structural and reason gates also require. A gate this CLI does not know yet gets the quote alone.
      YES = "--quote com o sim literal do dono (ok ou aprovo)"
      RELAY = {
        "confirm" => YES,
        "exact_payload" => "#{YES}, para exatamente estes parâmetros",
        "structural" => "#{YES} e --reason com o motivo",
        "reason" => "#{YES} e --reason com o motivo",
        "typed_consent" => "--quote com o ok que o dono digitou"
      }.freeze

      module_function

      def human(entries, resolver)
        entries.map do |entry|
          "  #{synopsis(entry, resolver)}\n      #{Terminal.clean(entry["summary"])}"
        end.join("\n")
      end

      def agent(entries, resolver)
        entries.map { agent_block(it, resolver) }.join("\n\n")
      end

      def agent_block(entry, resolver)
        presence = (entry["presence"] || {}).map { |voice, verdict| "#{clean_word(voice)}: #{clean_word(verdict)}" }.join(", ")
        lines = [
          "#{clean_word(entry["name"])} — #{Terminal.clean(entry["summary"])}",
          "  uso: #{synopsis(entry, resolver)}",
          "  #{clean_word(entry["method"])} #{Terminal.clean(entry["path"])} · tipo #{clean_word(entry["kind"])} · aprovação #{clean_word(entry["gate"])} · " \
            "escopo #{clean_word(entry["requires"])} · presença #{presence}"
        ]
        flags = flags(entry)
        lines << "  retransmitindo o dono: #{RELAY.fetch(entry["gate"], YES)}" if entry["gate"].is_a?(String) && entry["gate"] != "none"
        lines << "  parâmetros: #{flags.join(" ")}" unless flags.empty?
        lines << "  exemplo: #{example(entry, resolver)}" if entry["example"].is_a?(Hash)
        lines << "  desfaz com: #{clean_word(entry["inverse"])}" if entry["inverse"]
        lines << "  irreversível: #{Terminal.clean(entry["irreversible"])}" if entry["irreversible"]
        lines.join("\n")
      end

      def synopsis(entry, resolver)
        required = Array(entry.dig("schema", "required"))
        args = resolver.path_params(entry) + required
        ([ "brain", *words(entry) ] + args.map { "<#{clean_word(it)}>" } + (optional?(entry, required) ? [ "[--parametro valor …]" ] : [])).join(" ")
      end

      def optional?(entry, required)
        ((entry.dig("schema", "properties") || {}).keys - required).any?
      end

      def flags(entry)
        required = Array(entry.dig("schema", "required"))

        (entry.dig("schema", "properties") || {}).map do |field, spec|
          flag = "--#{clean_word(field).tr("_", "-")} #{shape(spec)}"
          required.include?(field) ? flag : "[#{flag}]"
        end
      end

      def shape(spec)
        spec = {} unless spec.is_a?(Hash)

        if spec["enum"].is_a?(Array)
          spec["enum"].map { clean_word(it) }.join("|")
        elsif spec["type"] == "array"
          "#{shape(spec["items"])}…"
        elsif spec["type"] == "boolean"
          "(ou --no-…)"
        else
          clean_word(spec["type"] || "string").upcase
        end
      end

      # A call that works: the path's params as placeholders, the required text params in order, the rest as flags.
      def example(entry, resolver)
        placeholders = resolver.path_params(entry).map { "<#{clean_word(it)}>" }
        argv = example_argv(entry, placeholders)
        ([ "brain" ] + argv.map { placeholders.include?(it) ? it : quote(it) }).join(" ")
      end

      # The example as the words a shell hands the CLI, after `brain` (the catalog parity test resolves them back).
      # A secret is never on the line (it comes through the standard input), so the example leaves it out.
      def example_argv(entry, path_values)
        given = entry["example"].except(*Resolver.new([]).secrets(entry))
        positional = Array(entry.dig("schema", "required")).take_while { given[it].is_a?(String) }.map { given.delete(it) }
        flags = given.flat_map do |field, value|
          flag = "--#{field.tr("_", "-")}"
          case value
          when true then [ flag ]
          when false then [ "--no-#{field.tr("_", "-")}" ]
          when Array then value.flat_map { [ flag, it.is_a?(Hash) ? JSON.generate(it) : it.to_s ] }
          when Hash then [ flag, JSON.generate(value) ]
          else [ flag, value.to_s ]
          end
        end
        entry["name"].tr("_", "-").split(".") + path_values + positional + flags
      end

      # The command's words as one types them: a hyphen for each underscore (`plan add-deliverable`), as spec/03 §4 writes
      # them and the resolver reads them back.
      def words(entry)
        clean_word(entry["name"]).tr("_", "-").split(".")
      end

      def quote(value)
        text = Terminal.clean(value.to_s).tr("\n\t", "  ")
        text.match?(BARE) ? text : "'#{text.gsub("'", %q('\\\\''))}'"
      end

      def clean_word(value)
        Terminal.clean(value.to_s).tr("\n\t", "  ")
      end
    end
  end
end
