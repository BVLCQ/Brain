module Brain
  module Extensions
    module Declarative
      class Template
        # What a template may say, judged on the tree Liquid read, before any record is there (ADR-0030 item 18): these tags and
        # filters and no other, over names that are there, each with its kind, so a sound template fails later only on its size.
        # A refusal gives the file, the line and what is wrong on it.
        #
        # It names `today`, and `records.<type>`, the records of one of the package's types: each has its `code`, its fields, its
        # `state` and what Brain computes. With `record` it names the one he has open, of the type of the package's page, and is of that one
        # alone (`one?`); the record of a loop may have that name too, as any other. No template says a person: their field is a slug. A kind is a symbol, or one with what it is of: `[ :records, type ]`, `[ :names, options ]`.
        class Grammar
          # Each question of an `if` with its own line: Liquid keeps the first one's.
          module Lined
            def lines = @lines ||= []

            private
              def push_block(tag, markup)
                lines << parse_context.line_number
                super
              rescue Liquid::SyntaxError => error
                error.line_number = lines.last
                raise
              end
          end

          class If < Liquid::If
            include Lined
          end

          class Unless < Liquid::Unless
            include Lined
          end

          # What it keeps is a value to work with, not one on its way to the text.
          class Assign < Liquid::Assign
            def render_to_output_buffer(context, output)
              placing, context.global_filter = context.global_filter, nil
              super
            ensure
              context.global_filter = placing
            end
          end

          TAGS = { "if" => If, "unless" => Unless, "for" => Liquid::For, "assign" => Assign, "comment" => Liquid::Comment }.freeze
          ENVIRONMENT = Liquid::Environment.build(tags: TAGS.dup, error_mode: :strict2) do |environment|
            environment.strainer_template = Class.new(Liquid::StrainerTemplate).tap { it.add_filter(Filters) }
          end

          # What goes inside a tag's own, and is none by itself.
          PARTS = %w[ elsif else endif endunless endfor endcomment ].freeze
          FILTERS = Filters.public_instance_methods(false).map(&:to_s).sort.freeze

          MAX_DEPTH = 10
          NUMBERS = %i[ number money ].freeze
          TEXTS = %i[ text code link ].freeze
          SCALARS = [ *NUMBERS, *TEXTS, :date, :boolean ].freeze
          ORDERS = %w[ < > <= >= ].freeze

          # `reads` are the types whose records it names.
          attr_reader :root, :reads

          def initialize(source, file:, types:, of: nil)
            @source, @file, @types, @reads, @line = source.delete("\r"), file, types, [], 1
            Declarative.refuse :package_hidden, file: file, line: Declarative.hidden_at(@source) unless Cli::Terminal.clean(@source) == @source
            refuse_the_hidden_tag

            @root = parse
            @opened, @one = ([ :record, of ] if of), false
            @names = { "records" => :all, "today" => :date, "record" => @opened }.compact
            nodes(@root.nodelist, @names, 0)
            @reads.uniq!
            freeze
          end

          def one? = @one

          private
            def parse
              Liquid::Template.parse(@source, environment: ENVIRONMENT, line_numbers: true).root
            rescue Liquid::Error, SystemStackError => error
              @line = error.try(:line_number) || 1
              refuse(*unread(error.message))
            end

            # What Liquid could not read: a tag that is none here, one that never ends, or what stands on the line.
            def unread(message)
              tag = message[/Unknown tag '([^']*)'/, 1] || message[/'([^']*)' is not a valid delimiter/, 1] || message[/Unexpected outer '([^']*)' tag/, 1]
              open = message[/'([^']*)' tag was never closed/, 1]

              if message.include?("too deep") then [ the_line, :template_deep, { max: MAX_DEPTH } ]
              elsif tag && (TAGS.keys + PARTS).exclude?(tag) then [ tag, :template_tag, { known: TAGS.keys.join(", ") } ]
              elsif tag then [ tag, :template_tag_alone ]
              elsif open then [ open, :template_open, { tag: open } ]
              else [ the_line, :template_syntax ]
              end
            end

            def the_line = @source.lines[@line - 1].to_s

            # Liquid opens `{% liquid %}` by itself, whatever the tags are.
            def refuse_the_hidden_tag
              if (at = @source =~ /\{%-?\s*liquid\b/)
                @line = @source[..at].count("\n") + 1
                refuse "liquid", :template_tag, known: TAGS.keys.join(", ")
              end
            end

            def nodes(list, names, depth)
              refuse the_line, :template_deep, max: MAX_DEPTH if depth > MAX_DEPTH

              list.each do |node|
                next if node.is_a?(String)

                @line = node.line_number
                case node
                when Liquid::Variable then refuse node.raw, :template_printed unless printed?(answer(node, names))
                when Liquid::If then questions(node, names, depth)
                when Liquid::For then loop_over(node, names, depth)
                when Liquid::Assign then assign(node, names, depth)
                end
              end
            end

            def questions(node, names, depth)
              node.blocks.zip(node.lines) do |block, line|
                @line = line
                condition(block, names)
                nodes(block.attachment.nodelist, names, depth + 1)
              end
            end

            def condition(asked, names)
              until asked.nil? || asked.else?
                left = kind(asked.left, names)
                if asked.operator.nil?
                  refuse said(asked.left), :template_printed unless printed?(left)
                else
                  refuse "#{said(asked.left)} #{asked.operator} #{said(asked.right)}", :template_compared unless compared?(left, asked.operator, kind(asked.right, names))
                end
                asked = asked.child_condition
              end
            end

            def loop_over(node, names, depth)
              records = kind(node.collection_name, names)
              refuse said(node.collection_name), :template_loop, known: collections unless records in [ :records, type ]
              refuse "offset", :template_offset if node.from
              refuse "limit", :template_limit unless node.limit.nil? || (node.limit.is_a?(Integer) && node.limit.positive?)
              refuse node.variable_name, :template_name unless free?(node.variable_name, names)

              *read, otherwise = node.nodelist if node.nodelist.many?
              nodes((read || node.nodelist).first.nodelist, names.merge(node.variable_name => [ :record, type ]), depth + 1)
              nodes(otherwise.nodelist, names, depth + 1) if otherwise
            end

            # Once each name, and never inside a loop or a question: what a template keeps does not grow, and is there or is not.
            def assign(node, names, depth)
              refuse node.to, :template_assign unless depth.zero?
              refuse node.to, :template_name unless free?(node.to, names)
              names[node.to] = answer(node.from, names)
            end

            def free?(name, names) = Part::NAME.match?(name) && (!names.key?(name) || names[name].equal?(@opened)) && %w[ forloop self ].exclude?(name)

            # What a value with its filters is.
            def answer(variable, names)
              refuse variable.raw, :template_blank if variable.name.nil?

              variable.filters.reduce(kind(variable.name, names)) do |given, (filter, taken, named)|
                refuse [ filter, *taken.map { said(it) } ].join(" "), :template_filter, known: FILTERS.join(", ") if FILTERS.exclude?(filter)
                refuse filter, :template_filter_takes, usage: Declarative.why("filter_usage.#{filter}") if named
                filtered(given, filter, taken, names)
              end
            end

            def filtered(given, filter, taken, names)
              fields = given.is_a?(Array) && given.first == :records ? fields_of(given.last) : {}
              field = fields[taken.first] if taken.first.is_a?(String)

              result = case [ filter, taken.size ]
              when [ "size", 0 ] then :number if fields.any?
              when [ "sum", 1 ] then field if NUMBERS.include?(field)
              when [ "sort", 1 ] then given if field && field != :boolean
              when [ "where", 1 ] then given if field == :boolean
              when [ "where", 2 ] then given if field && compared?(field, "==", kind(taken.last, names))
              when [ "default", 1 ] then other(given, kind(taken.first, names))
              end
              result || refuse([ filter, *taken.map { said(it) } ].join(" "), :template_filter_takes, usage: Declarative.why("filter_usage.#{filter}"))
            end

            # A text may stand for any value that is not there.
            def other(given, value)
              if given == value
                given
              elsif printed?(given) && literal?(value)
                :text
              end
            end

            def printed?(kind) = SCALARS.include?(kind) || (kind.is_a?(Array) && %i[ names literal ].include?(kind.first))
            def literal?(kind) = kind.is_a?(Array) && kind.first == :literal

            # Two of one kind, a name only with one that is there, and anything with `nil`. An order is of numbers or of dates.
            def compared?(left, operator, right)
              return [ left, right ].all? { NUMBERS.include?(it) } || [ left, right ].all?(:date) if ORDERS.include?(operator)
              return false unless %w[ == != ].include?(operator)

              left, right = right, left if left == :nil || literal?(left)
              case right
              when :nil then printed?(left)
              when ->(kind) { literal?(kind) } then TEXTS.include?(left) || (left.is_a?(Array) && left.first == :names && left.last.include?(right.last))
              else printed?(left) && (left == right || [ NUMBERS, TEXTS ].any? { |alike| ([ left, right ] - alike).empty? })
              end
            end

            def kind(expression, names)
              case expression
              when nil then :nil
              when true, false then :boolean
              when Integer then :number
              when String then [ :literal, expression ]
              when Liquid::VariableLookup then looked_up([ expression.name, *expression.lookups ], names) || unknown(expression, names)
              else refuse said(expression), :template_value
              end
            end

            def looked_up(path, names)
              case [ names[path.first], *path.drop(1) ]
              in [ :all, String => name ] then @types.find { it.name == name }&.then { @reads << it; [ :records, it ] }
              in [ [ :record, type ] => record, String => field ] then fields_of(type)[field].tap { @one ||= record.equal?(@opened) }
              in [ found ] then found unless found == :all
              else nil
              end
            end

            # A name that is not there, with those that are at that place.
            def unknown(expression, names)
              known = case names[expression.name]
              in :all then collections
              in [ :record, type ] then Declarative.listed(fields_of(type).keys)
              else Declarative.listed(names.keys)
              end
              refuse said(expression), :template_unknown, known:
            end

            def collections = Declarative.listed(@types.map { "records.#{it.name}" })

            def fields_of(type)
              { "code" => :code, **type.fields.transform_values { kind_of(it) }, **(type.moves ? { "state" => [ :names, type.moves.states ] } : {}),
                **type.computed.transform_values { it.type.to_sym } }
            end

            def kind_of(field)
              case field.type
              when "choice" then [ :names, field.options ]
              when "integer" then :number
              else field.type.to_sym
              end
            end

            def said(expression)
              case expression
              when Liquid::VariableLookup then [ expression.name, *expression.lookups ].map { it.is_a?(String) ? it : "[…]" }.join(".")
              when Liquid::RangeLookup then "(…)"
              else expression.to_s
              end
            end

            def refuse(near, why, values = {})
              Declarative.refuse :package_template, file: @file, line: @line, near: Declarative.quote(near).presence || "…", why: Declarative.why(why, **values)
            end
        end
      end
    end
  end
end
