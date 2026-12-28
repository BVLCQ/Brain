module Brain
  module Extensions
    module Declarative
      # A package's YAML, read as plain data or refused (P7-01b, ADR-0030 item 2). The events are walked first, so what
      # `safe_load` lets through never gets there: a repeated key (the last would win), a tag (`!forno`, `!!binary`), a
      # second document (dropped in silence), a merge, a nesting deep enough to end the stack. Then the values are read,
      # and a key that is no text (`yes:`, `1:`) or a number that is no number (`.nan`) refuses the file too.
      class StrictYaml < Psych::Handler
        MAX_DEPTH = 16
        MAX_NODES = 5_000

        # `file` is the file's name inside the package, for the refusal alone. `max_nodes` is for a file that is no package's.
        def self.load(text, file:, max_nodes: MAX_NODES)
          walk(text, file, max_nodes)
          YAML.safe_load(text, aliases: false).tap { check(it, file) }
        rescue Psych::Exception
          Declarative.refuse(:package_yaml_syntax, file:)
        end

        # The parser reads up to 1,024 characters ahead before it hands over what it already has, so what stops it there is
        # told before our own count: libyaml 0.2.6 and later stop at 1,000 levels of their own, and 0.2.5 does not. What came
        # before that place is walked by itself, and refused by our count when it was too deep already, whatever the libyaml.
        def self.walk(text, file, max_nodes)
          Psych::Parser.new(new(file, max_nodes)).parse(text)
        rescue Psych::SyntaxError => error
          Psych::Parser.new(new(file, max_nodes)).parse(before(text, error))
          raise
        end
        private_class_method :walk

        # The text up to where the parser stopped, by its own lines: it breaks one at NEL, U+2028 and U+2029 too.
        def self.before(text, error)
          lines = text.lines.flat_map { it.split(/(?<=[\u0085\u2028\u2029])|(?<=\r)(?!\n)/) }
          lines.first(error.line - 1).join + lines.fetch(error.line - 1, "").first(error.column - 1)
        end
        private_class_method :before

        def self.check(value, file)
          case value
          when Hash
            Declarative.refuse(:package_yaml_key, file:) unless value.keys.all?(String)
            value.each_value { check(it, file) }
          when Array then value.each { check(it, file) }
          when Float then Declarative.refuse(:package_yaml_number, file:) unless value.finite?
          end
        end
        private_class_method :check

        def initialize(file, max_nodes)
          super()
          @file, @max_nodes = file, max_nodes
          @open = [] # one per collection still open: the keys a mapping has so far, or nil for a list
          @nodes = @documents = 0
        end

        def start_document(*)
          refuse :package_yaml_documents if (@documents += 1) > 1
        end

        def alias(_anchor) = refuse(:package_yaml_alias)

        def scalar(value, anchor, tag, *)
          node(anchor, tag, key: value)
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
          def node(anchor, tag, key: nil)
            refuse :package_yaml_alias if anchor
            refuse :package_yaml_tag if tag
            refuse :package_yaml_deep if (@nodes += 1) > @max_nodes

            if (mapping = @open.last)
              take_key(mapping, key) if mapping[:at_key]
              mapping[:at_key] = !mapping[:at_key]
            end
          end

          def take_key(mapping, key)
            refuse :package_yaml_key if key.nil? || key == "<<"
            refuse :package_yaml_repeated, key: Declarative.quote(key) unless mapping[:keys].add?(key)
          end

          def open_collection(collection)
            @open.push(collection)
            refuse :package_yaml_deep if @open.size > MAX_DEPTH
          end

          def refuse(reason, **values)
            Declarative.refuse(reason, file: @file, **values)
          end
      end
    end
  end
end
