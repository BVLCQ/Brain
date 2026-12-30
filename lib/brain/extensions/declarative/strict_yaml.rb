module Brain
  module Extensions
    module Declarative
      # A package's YAML, read as plain data or refused (P7-01b, ADR-0030 item 2). The events are walked first, so what
      # `safe_load` lets through never gets there: a repeated key (the last would win), a tag (`!forno`, `!!binary`), a
      # second document (dropped in silence), a merge, a nesting deep enough to end the stack, a key that is no text (`yes:`, `1:`),
      # a number that is no number (`.nan`), a day or a symbol. Each refusal has the line it was read on.
      class StrictYaml < Psych::Handler
        MAX_DEPTH = 16
        MAX_NODES = 5_000

        # `file` is the file's name inside the package, for the refusal alone. `max_nodes` is for a file that is no package's.
        def self.load(text, file:, max_nodes: MAX_NODES)
          walk(text, file, max_nodes)
          YAML.safe_load(text, aliases: false)
        end

        # The parser reads up to 1,024 characters ahead before it hands over what it already has, so what stops it there is
        # told before our own count: libyaml 0.2.6 and later stop at 1,000 levels of their own, and 0.2.5 does not. What came
        # before that place is walked by itself, and refused by our count when it was too deep already, whatever the libyaml.
        # The line a syntax error gives is where what holds it begins, so the one told is the last that did read.
        def self.walk(text, file, max_nodes)
          Psych::Parser.new(handler = new(file, max_nodes)).parse(text)
        rescue Psych::SyntaxError => error
          begin
            Psych::Parser.new(new(file, max_nodes)).parse(before(text, error))
          rescue Psych::SyntaxError
            nil # cut where it stopped reading, it may not read either
          end
          Declarative.refuse(:package_yaml_syntax, file:, line: [ handler.line, error.line ].max)
        end
        private_class_method :walk

        # The text up to where the parser stopped, by its own lines: it breaks one at NEL, U+2028 and U+2029 too.
        def self.before(text, error)
          lines = text.lines.flat_map { it.split(/(?<=[\u0085\u2028\u2029])|(?<=\r)(?!\n)/) }
          lines.first(error.line - 1).join + lines.fetch(error.line - 1, "").first(error.column - 1)
        end
        private_class_method :before

        # The last line something was read on.
        attr_reader :line

        def initialize(file, max_nodes)
          super()
          @file, @max_nodes = file, max_nodes
          @open = [] # one per collection still open: the keys a mapping has so far, or nil for a list
          @nodes = @documents = 0
          @line = 1
          # What a word with no quotation marks is, as `safe_load` reads it: a day or a symbol raises.
          @plain = Psych::ScalarScanner.new(Psych::ClassLoader::Restricted.new([], []))
        end

        # Where the next event begins, from 0.
        def event_location(line, *) = @line = line + 1

        def start_document(*)
          refuse :package_yaml_documents if (@documents += 1) > 1
        end

        def alias(_anchor) = refuse(:package_yaml_alias)

        def scalar(value, anchor, tag, plain, *)
          key = key_next?
          node(anchor, tag, key: value)
          word = plain ? @plain.tokenize(value) : value
          refuse :package_yaml_key, key: Declarative.quote(value).presence || "…" if key && !word.is_a?(String)
          refuse :package_yaml_number if word.is_a?(Float) && !word.finite?
        rescue Psych::DisallowedClass
          refuse :package_yaml_value
        end

        def start_mapping(anchor, tag, *)
          node(anchor, tag)
          open_collection({ keys: Set.new, at_key: true })
        end

        def start_sequence(anchor, tag, *)
          node(anchor, tag)
          open_collection(nil)
        end

        def end_mapping = @open.pop
        def end_sequence = @open.pop

        private
          def key_next? = !!@open.last&.fetch(:at_key)

          def node(anchor, tag, key: nil)
            refuse :package_yaml_alias if anchor
            refuse :package_yaml_tag if tag
            refuse :package_yaml_many, limit: @max_nodes if (@nodes += 1) > @max_nodes

            if (mapping = @open.last)
              take_key(mapping, key) if key_next?
              mapping[:at_key] = !mapping[:at_key]
            end
          end

          def take_key(mapping, key)
            refuse :package_yaml_merge if key.nil? || key == "<<"
            refuse :package_yaml_repeated, key: Declarative.quote(key) unless mapping[:keys].add?(key)
          end

          def open_collection(collection)
            @open.push(collection)
            refuse :package_yaml_deep, limit: MAX_DEPTH if @open.size > MAX_DEPTH
          end

          def refuse(reason, **values)
            Declarative.refuse(reason, file: @file, line: @line, **values)
          end
      end
    end
  end
end
