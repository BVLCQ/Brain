module Brain2Import
  # Reads the TOML of Brain 2's config files (`config/brain.toml`, `config/watch.toml`), which Brain 2 reads with
  # Python's tomllib. Brain has no TOML gem and needs none for two small files it reads once: this reads the subset
  # those files use — comments, `[table]` and `[a.b]` headers, `[[array.of.tables]]`, bare and quoted keys, basic and
  # literal strings (escapes included), integers, floats, booleans, and arrays over one or more lines. Anything else is
  # refused, so a config the importer cannot read stops the import instead of being read wrong.
  class Toml
    class Unreadable < StandardError
      attr_reader :line

      def initialize(line, reason)
        @line = line
        super("line #{line}: #{reason}")
      end
    end

    # How deep a table or a list may be inside another: far more than Brain 2 writes, and far less than Ruby's stack.
    DEEPEST = 32

    ESCAPES = { "b" => "\b", "t" => "\t", "n" => "\n", "f" => "\f", "r" => "\r", "\"" => "\"", "\\" => "\\" }.freeze
    BARE_KEY = /\A[A-Za-z0-9_-]+/
    NUMBER = /\A[+-]?(?:0|[1-9][0-9_]*)(?:\.[0-9_]+)?(?:[eE][+-]?[0-9]+)?/

    def self.parse(text)
      new(text).parse
    end

    # Read as bytes, which are found by their place at once: with accents, a character is counted from the start each time.
    def initialize(text)
      @text = text.to_s.b
      @pos = 0
      @root = {}
      @table = @root
      @depth = 0
    end

    def parse
      until eof?
        skip_blank
        break if eof?

        if peek("[[")
          array_table
        elsif peek("[")
          table
        else
          pair(@table)
        end
        line_end
      end
      @root
    end

    private
      def table
        @pos += 1
        path = key_path
        expect("]")
        @table = path.reduce(@root) { |table, key| descend(table, key) }
      end

      def array_table
        @pos += 2
        path = key_path
        expect("]]")
        parent = path[0...-1].reduce(@root) { |table, key| descend(table, key) }
        list = (parent[path.last] ||= [])
        unreadable("#{path.join(".")} is not an array of tables") unless list.is_a?(Array)
        list << (@table = {})
      end

      def descend(table, key)
        value = table[key] ||= {}
        value = value.last if value.is_a?(Array) && value.last.is_a?(Hash)
        value.is_a?(Hash) ? value : unreadable("#{key} is not a table")
      end

      def pair(table)
        path = key_path
        expect("=")
        skip_spaces
        target = path[0...-1].reduce(table) { |inner, key| descend(inner, key) }
        unreadable("#{path.join(".")} is defined twice") if target.key?(path.last)
        target[path.last] = deeper(path.size) { value }
      end

      def key_path
        keys = [ key ]
        keys << key while skip_spaces && peek(".") && (@pos += 1)
        skip_spaces
        keys.size > DEEPEST ? unreadable("nested too deep") : keys
      end

      def deeper(levels = 1)
        @depth += levels
        @depth > DEEPEST ? unreadable("nested too deep") : yield.tap { @depth -= levels }
      end

      def key
        skip_spaces
        if peek("\"")
          basic_string
        elsif peek("'")
          literal_string
        elsif (match = BARE_KEY.match(rest))
          @pos += match[0].size
          match[0].force_encoding(Encoding::UTF_8)
        else
          unreadable("key expected")
        end
      end

      def value
        if peek("\"\"\"") || peek("'''")
          unreadable("multi-line strings are not read")
        elsif peek("\"")
          basic_string
        elsif peek("'")
          literal_string
        elsif peek("[")
          array
        elsif peek("{")
          inline_table
        elsif (word = rest[/\A(?:true|false)\b/])
          @pos += word.size
          word == "true"
        elsif (match = NUMBER.match(rest))
          @pos += match[0].size
          number = match[0].delete("_")
          number = number.match?(/[.eE]/) ? Float(number) : Integer(number, 10)
          number.finite? ? number : unreadable("number too large")
        else
          unreadable("value expected")
        end
      end

      def basic_string
        @pos += 1
        out = "".b
        loop do
          char = @text[@pos] || unreadable("unterminated string")
          @pos += 1
          case char
          when "\"" then return out.force_encoding(Encoding::UTF_8)
          when "\\" then out << escape
          when "\n" then unreadable("line break in a string")
          else out << char
          end
        end
      end

      def escape
        char = @text[@pos] || unreadable("unterminated escape")
        @pos += 1
        if ESCAPES.key?(char)
          ESCAPES[char]
        elsif char == "u" || char == "U"
          size = char == "u" ? 4 : 8
          hex = @text[@pos, size].to_s
          unreadable("bad unicode escape") unless hex.match?(/\A\h{#{size}}\z/)
          @pos += size
          point = hex.to_i(16)
          unreadable("no such character") if point > 0x10FFFF || point.between?(0xD800, 0xDFFF)
          [ point ].pack("U").b
        else
          unreadable("bad escape")
        end
      end

      def literal_string
        @pos += 1
        stop = @text.index("'", @pos) || unreadable("unterminated string")
        @text[@pos...stop].tap do |string|
          unreadable("line break in a string") if string.include?("\n")
          @pos = stop + 1
        end.force_encoding(Encoding::UTF_8)
      end

      def array
        @pos += 1
        items = []
        loop do
          skip_blank
          break @pos += 1 if peek("]")

          items << deeper { value }
          skip_blank
          if peek(",")
            @pos += 1
          elsif peek("]")
            @pos += 1
            break
          else
            unreadable("',' or ']' expected")
          end
        end
        items
      end

      def inline_table
        @pos += 1
        table = {}
        skip_spaces
        return (@pos += 1) && table if peek("}")

        loop do
          pair(table)
          skip_spaces
          if peek(",")
            @pos += 1
          elsif peek("}")
            @pos += 1
            break table
          else
            unreadable("',' or '}' expected")
          end
        end
      end

      def line_end
        skip_spaces
        skip_comment
        eof? || peek("\n") || peek("\r\n") || unreadable("line end expected")
      end

      def skip_blank
        loop do
          skip_spaces
          skip_comment
          break unless peek("\n") || peek("\r\n")

          @pos += peek("\r\n") ? 2 : 1
        end
      end

      def skip_spaces
        @pos += 1 while peek(" ") || peek("\t")
        true
      end

      def skip_comment
        @pos = @text.index("\n", @pos) || @text.size if peek("#")
      end

      def expect(token)
        skip_spaces
        peek(token) ? @pos += token.size : unreadable("'#{token}' expected")
      end

      def peek(token)
        @text[@pos, token.size] == token
      end

      def rest
        @text[@pos..]
      end

      def eof?
        @pos >= @text.size
      end

      def unreadable(reason)
        line = @text[0...@pos].count("\n") + 1
        raise Unreadable.new(line, reason)
      end
  end
end
