# Codex's `config.toml`: a `[mcp_servers.brain3]` table in Brain's marked block, at the end of the file. Ruby has no TOML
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
  NAME = Harness::Registration::NAME
  TABLE = "mcp_servers.#{NAME}"
  HEADER = /\A\[\[?(?<name>[^\]]*)\]\]?\s*(?:#.*)?\z/
  KEY = /\A(?<name>(?:"[^"]*"|'[^']*'|[^=])+?)\s*=/

  extend self

  def state(text, server)
    outside, range = Harness::Registration::Block.split(text)
    refuse_unsupported(outside)
    refuse_damaged(text.lines, range) if range

    if foreign?(outside) then :foreign
    elsif range.nil? then :missing
    elsif text.lines[range] == block(server) then :present
    elsif text.lines[range].join.include?(string(server.token_file)) then :changed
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

  private
    def block(server)
      Harness::Registration::Block.wrap([
        "[#{TABLE}]",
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
        raise Harness::Refused.new(:damaged) unless table == TABLE || table&.start_with?("#{TABLE}.")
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

    def foreign?(lines)
      each_statement(lines) do |table, key|
        name = [ table, key ].compact.join(".")
        return true if name == TABLE || name.start_with?("#{TABLE}.")
      end
      false
    end

    # Yields each table header (table, nil) and each key (the table it is in, the key), skipping comments, blank lines
    # and the lines of multi-line strings.
    def each_statement(lines)
      table, quote = nil, nil
      lines.each do |line|
        stripped = line.strip
        if quote
          quote = nil if stripped.scan(quote).size.odd?
        elsif stripped.empty? || stripped.start_with?("#")
          next
        elsif (header = HEADER.match(stripped))
          table = dotted(header[:name])
          yield table, nil
        elsif (key = KEY.match(stripped))
          yield table, dotted(key[:name])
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
