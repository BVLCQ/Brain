module Brain
  module Extensions
    module Declarative
      class Template
        # The text a template rendered, read by its lines into the parts of a document: `## ` opens a section, `- ` is an item,
        # `| … |` a row, whose first one names the columns, and any other line is a paragraph's. A line break or a mark that came
        # in a value is part of its text, since the values take their place once the lines were read.
        class Lines
          HEADING = /\A\#{1,6}\s+(.+)\z/
          ITEM = /\A-(?:\s+(.*))?\z/
          # The second line of a table in Markdown, which says nothing.
          RULE = /\A[|\s:-]+\z/

          def initialize(text, values, limits)
            @text, @values, @limits = text, values, limits
          end

          # What comes before the first heading goes under `first`.
          def sections(first)
            @found = [ [ first, [] ] ]
            @text.each_line { read(it.strip) }
            @found.reject { |_, blocks| blocks.empty? }.map { |heading, blocks| Exports.section(heading, *blocks.map { block(*it) }) }
          end

          private
            def read(line)
              case line
              when "" then @apart = true
              when HEADING then fill($1).presence&.then { @found << [ it, [] ] }
              when ITEM then fill($1.to_s).presence&.then { add(:list, it) }
              when /\A\|/ then add(:table, cells(line)) unless RULE.match?(line)
              else fill(line).presence&.then { paragraph(it) }
              end
              @apart = false unless line.empty?
            end

            def paragraph(text)
              @limits.part(text.count("\n"))
              add(:paragraph, text, apart: @apart)
            end

            # The loop of a template leaves empty lines between items and between rows: only a paragraph ends at one.
            def add(kind, part, apart: false)
              blocks = @found.last.last
              blocks << [ kind, [] ] if blocks.last&.first != kind || apart
              blocks.last.last << part
            end

            def cells(line) = line.delete_prefix("|").delete_suffix("|").split("|", -1).map { fill(it.strip) }

            def block(kind, parts)
              case kind
              when :list then Exports.list(parts)
              when :paragraph then Exports.paragraph(parts.join("\n"))
              else
                table(*parts)
              end
            end

            # As wide as its first row. The cells a row does not have count before they are filled in.
            def table(columns, *rows)
              @limits.columns(columns.size)
              @limits.part(rows.sum { |cells| [ columns.size - cells.size, 0 ].max })
              Exports.table(columns, rows.map { |cells| Array.new(columns.size) { |place| cells[place].to_s } })
            end

            def fill(text)
              @limits.part
              @values.fill(text).strip
            end
        end
      end
    end
  end
end
