# Codex's `config.toml`: a `[mcp_servers.brain3]` table (`brain` after the switch) in Brain's marked block, at the end of the file. Ruby has no TOML
# parser and Brain takes no gem for one file, so the file is read line by line, only as far as Brain needs:
#
# - the tables and keys outside the block, to find a `brain3` server that is not Brain's (`[mcp_servers.brain3]`, a
#   `brain3` key under `[mcp_servers]`, or a dotted `mcp_servers.brain3` key);
# - servers written as a root `mcp_servers` value (an inline table or dotted keys), where a table of Brain's would make
#   the file invalid: Brain does not edit those;
# - multi-line strings, whose lines are text, not tables.
#
# Everything outside the block is kept byte for byte.
module Harness::Registration::Toml
  HEADER = /\A\[\[?(?<name>[^\]]*)\]\]?\s*(?:#.*)?\z/
  # The marks Brain 2 puts around its own entry, where it wrote it itself (docs/reference/v2).
  THEIR_MARKS = [ /\A\s*# >>> brain: /, /\A\s*# <<< brain <<<\s*\z/ ].freeze
  KEY = /\A(?<name>(?:"[^"]*"|'[^']*'|[^=])+?)\s*=/

  extend self

  def state(text, server)
    outside, range = Harness::Registration::Block.split(text)
    refuse_unsupported(outside)
    refuse_damaged(text.lines, range) if range
    table = table_of(server.name)

    if named?(outside, table) then :foreign
    elsif range.nil? then :missing
    elsif text.lines[range] == block(server) then :present
    elsif named?(text.lines[range], table) && text.lines[range].join.include?(string(server.token_file)) then :changed
    else :foreign
    end
  end

  def with(text, server)
    outside = Harness::Registration::Block.split(text).first.join
    outside += "\n" unless outside.empty? || outside.end_with?("\n")
    outside + block(server).join
  end

  def without(text, _server)
    Harness::Registration::Block.split(text).first.join
  end

  # The entry of a name, read only as far as it says what it runs (P9-03b): its program, its words, and which Brain 2 it is for. What it does not
  # say is nil: a server with an address alone runs nothing.
  def entry(text, name)
    if (range = range_of(text.lines, name))
      said = text.lines[range].join
      { "command" => value(said, /^\s*command\s*=\s*(.+)$/), "args" => value(said, /^\s*args\s*=\s*(.+)$/), "env" => { "BRAIN_HOME" => value(said, HOME) }.compact }
    end
  end

  # The text without that entry, marks included, and what puts it back where it was.
  def lift(text, name)
    Harness::Registration::Block.cut(text, range_of(text.lines, name)).tap do |left, _|
      raise Harness::Refused.new(:unsupported) if named?(left.lines, table_of(name))
    end
  end

  def give_back(text, _name, kept)
    Harness::Registration::Block.paste(text, kept) { it.size }
  end

  # Brain's own table by another name, on its one line.
  def rename(text, from, to)
    range = Harness::Registration::Block.find(text.lines)
    text.lines.each_with_index.map { |line, at| range.cover?(at) ? line.sub(/\A\[#{Regexp.escape(table_of(from))}\]/, "[#{table_of(to)}]") : line }.join
  end

  private
    HOME = /\bBRAIN_HOME"?\s*=\s*("(?:[^"\\]|\\.)*")/
    private_constant :HOME

    def table_of(name) = "mcp_servers.#{name}"
    def under?(name, table) = name == table || name.start_with?("#{table}.")

    # A value on one line, in the strings JSON writes too. Any other is not read.
    def value(text, pattern)
      text[pattern, 1]&.then { JSON.parse(it) }
    rescue JSON::ParserError
      raise Harness::Refused.new(:unsupported)
    end

    # The lines of the table of a name and of those under it, with Brain 2's marks when it has both. Nil when there is none; refused when the
    # server is written in another shape, or its tables are apart.
    def range_of(lines, name)
      table, headers = table_of(name), []
      each_statement(lines) do |inside, key, at|
        headers << [ at, inside ] if key.nil?
        raise Harness::Refused.new(:unsupported) if key && under?([ inside, key ].compact.join("."), table) && !(inside && under?(inside, table))
      end
      first = headers.index { |_, inside| under?(inside, table) } or return
      after = headers.drop(first).find { |_, inside| !under?(inside, table) }

      last = (after ? after.first : lines.size) - 1
      last -= 1 while lines[last].strip.empty? || lines[last].strip.start_with?("#")
      marked(lines, headers[first].first..last)
    end

    def marked(lines, range)
      marks = [ range.begin.positive? && lines[range.begin - 1].match?(THEIR_MARKS.first), lines[range.end + 1].to_s.match?(THEIR_MARKS.last) ]
      raise Harness::Refused.new(:unsupported) if marks.one?

      marks.all? ? (range.begin - 1)..(range.end + 1) : range
    end

    def block(server)
      Harness::Registration::Block.wrap([
        "[#{table_of(server.name)}]",
        "command = #{string(server.command)}",
        "args = [#{server.args.map { string(it) }.join(", ")}]"
      ])
    end

    # A TOML basic string: JSON's escapes are TOML's (the paths hold no control characters; Server refuses them).
    def string(value)
      JSON.generate(value)
    end

    # Brain's block holds its table alone. A table or key of anyone else's between its marks, or a key right after the
    # closing mark (which TOML reads as part of Brain's table), would go with the block: Brain does not guess, and
    # leaves the file for the owner.
    def refuse_damaged(lines, range)
      each_statement(lines[(range.begin + 1)...range.end]) do |table, _key|
        raise Harness::Refused.new(:damaged) unless table && Brain::ServerName::NAMES.any? { under?(table, table_of(it)) }
      end
      each_statement(lines[(range.end + 1)..]) do |_table, key|
        raise Harness::Refused.new(:damaged) if key

        break
      end
    end

    def refuse_unsupported(lines)
      each_statement(lines) do |table, key|
        raise Harness::Refused.new(:unsupported) if table.nil? && key&.split(".")&.first == "mcp_servers"
      end
    end

    # Whether these lines have a server of this name, however it is written.
    def named?(lines, wanted)
      each_statement(lines) { |table, key| return true if under?([ table, key ].compact.join("."), wanted) }
      false
    end

    # Yields each table header (table, nil) and each key (the table it is in, the key), with its line's number, skipping comments, blank lines
    # and the lines of multi-line strings.
    def each_statement(lines)
      table, quote = nil, nil
      lines.each_with_index do |line, at|
        stripped = line.strip
        if quote
          quote = nil if stripped.scan(quote).size.odd?
        elsif stripped.empty? || stripped.start_with?("#")
          next
        elsif (header = HEADER.match(stripped))
          table = dotted(header[:name])
          yield table, nil, at
        elsif (key = KEY.match(stripped))
          yield table, dotted(key[:name]), at
          quote = %w[ """ ''' ].find { stripped.scan(it).size.odd? }
        end
      end
    end

    # A dotted name with its quotes and the spaces around its dots taken out: `"mcp_servers" . brain3` is
    # `mcp_servers.brain3`.
    def dotted(name)
      name.scan(/\s*("[^"]*"|'[^']*'|[^.\s"']+)\s*(?:\.|\z)/).flatten.map { it.delete_prefix('"').delete_suffix('"').delete_prefix("'").delete_suffix("'") }.join(".")
    end
end
