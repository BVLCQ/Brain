# frozen_string_literal: true

require "json"
require_relative "terminal"

module Brain
  module Cli
    # `--md`: the envelope as a person reads it (spec/03 §4, F-02). The summary, then the data (a list of records as one
    # line each, a record, alone or under its one key, as its fields), the warnings and the next steps. Every key and every value came from Brain and
    # may hold an agent's text, so each one is cleaned for the terminal before it is printed.
    #
    # Plain Ruby, no Rails: bin/brain loads it with the standard library alone.
    module Markdown
      # The fields that name a record in a list line, in the order they are tried.
      LABEL = %w[ code name check slug id ].freeze
      TITLE = %w[ title summary label ].freeze
      DETAIL = %w[ note cause status message ].freeze

      module_function

      def success(payload)
        lines = []
        lines << text(payload["summary"]) unless blank?(payload["summary"])
        lines.concat(data_lines(payload["data"]))
        Array(payload["warnings"]).each { lines << "Aviso: #{inline(it)}" }
        Array(payload["breadcrumbs"]).each do |crumb|
          lines << "Próximo: #{inline(crumb.is_a?(Hash) ? (crumb["hint"] || crumb["command"]) : crumb)}"
        end
        lines.join("\n")
      end

      def failure(error)
        error = {} unless error.is_a?(Hash)
        lines = [ "Erro (#{inline(error["code"])}): #{text(error["message"])}" ]
        lines << "Campo: #{inline(error["field"])}" unless blank?(error["field"])
        Array(error["candidates"]).each { lines << "- #{record_line(it)}" }
        lines << "Aprovar em: #{inline(error["review_url"])}" unless blank?(error["review_url"])
        # What a relay has to show the owner before his yes. Each line of it is set in, so none passes for one of Brain's.
        shown = Array(error["shows"])
        lines.push("Mostrar ao dono:", *shown.map { "  #{inline(it)}" }) if shown.any?
        lines << "Digest: #{inline(error["digest"])}" unless blank?(error["digest"])
        lines.join("\n")
      end

      def data_lines(data)
        case data
        when Hash
          list = data.find { |_key, value| value.is_a?(Array) && value.any? && value.all? { it.is_a?(Hash) } }
          if list
            list.last.map { "- #{record_line(it)}" }
          elsif data.size == 1 && data.values.first.is_a?(Hash)
            data_lines(data.values.first)
          else
            data.filter_map { |key, value| "- #{inline(key)}: #{scalar(value)}" unless value.nil? }
          end
        when Array then data.map { "- #{record_line(it)}" }
        when nil then []
        else [ scalar(data) ]
        end
      end

      def record_line(record)
        return scalar(record) unless record.is_a?(Hash)

        label = LABEL.map { record[it] }.find { !blank?(it) }
        title = TITLE.map { record[it] }.find { !blank?(it) }
        detail = DETAIL.map { record[it] }.find { !blank?(it) }
        line = [ ("**#{inline(label)}**" if label), (inline(title) if title) ].compact.join(" ")
        line = record.map { |key, value| "#{inline(key)}: #{scalar(value)}" }.join(" · ") if line.empty?
        detail ? "#{line} — #{inline(detail)}" : line
      end

      def scalar(value)
        case value
        when Hash, Array then inline(JSON.generate(value))
        else inline(value)
        end
      end

      # A summary keeps its newlines; a field's value is folded onto its line, so no text can pass for a line of its own.
      def text(value)
        Terminal.clean(value.to_s)
      end

      def inline(value)
        text(value).tr("\n", " ")
      end

      def blank?(value)
        value.nil? || value.to_s.strip.empty?
      end
    end
  end
end
