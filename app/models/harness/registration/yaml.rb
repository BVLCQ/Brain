# Hermes's `config.yaml`: Brain's server (`brain3`, `brain` after the switch) under `mcp_servers`, in Brain's marked block. Psych drops comments when it
# writes, so Brain never writes the document through it: it adds or removes its block's lines, and Psych only reads, to
# judge the file before and after.
#
# - With a block-style `mcp_servers:` at the root, the block goes right under it, at the indent of its servers.
# - With none, the block brings its own `mcp_servers:` at the end of the file.
# - Any other shape (`mcp_servers: {}`, a flow mapping, a list) is left for the owner to edit: a second root
#   `mcp_servers:` would make the loader drop every server above it.
#
# The new file must read back as the old one plus Brain's server alone, or nothing is written.
module Harness::Registration::Yaml
  ROOT = /\Amcp_servers:[ \t]*(?:#.*)?\n?\z/
  PERMITTED = [ Date, Time ].freeze

  extend self

  def state(text, server)
    outside, range = Harness::Registration::Block.split(text)

    if servers(parse(outside.join))&.key?(server.name) then :foreign
    elsif range.nil? then :missing
    elsif (found = servers(parse(text))&.dig(server.name)) == own_entry(server) then :present
    elsif server.ours?(found) then :changed
    else :foreign
    end
  end

  def with(text, server)
    lines = Harness::Registration::Block.split(text).first
    data = parse(lines.join)
    servers(data)

    added = if data&.key?("mcp_servers")
      under_root(lines, server)
    else
      lines.dup.tap { it[-1] += "\n" if it.any? && !it.last.end_with?("\n") }.concat(Harness::Registration::Block.wrap([ "mcp_servers:", *server_lines(server, "  ") ]))
    end

    added.join.tap { checked(it, parse(text), server) }
  end

  def without(text, server)
    outside = Harness::Registration::Block.split(text).first.join
    outside.tap { raise Harness::Refused.new(:unsupported) unless others(parse(outside), server.name) == others(parse(text), server.name) }
  end

  # The entry of a name, as the agent has it, or nil when the name is free (P9-03b). One that is no mapping, an empty one included, says nothing
  # and has the name all the same.
  def entry(text, name)
    all = servers(parse(text)).to_h
    all[name].then { it.is_a?(Hash) ? it : {} } if all.key?(name)
  end

  # The text without the lines of that entry, and what puts them back where they were.
  def lift(text, name)
    Harness::Registration::Block.cut(text, range_of(text.lines, name)).tap do |left, _|
      raise Harness::Refused.new(:unsupported) unless entry(left, name).nil? && others(parse(left), name) == others(parse(text), name)
    end
  end

  def give_back(text, name, kept)
    text += "#{"\n" unless text.empty? || text.end_with?("\n")}mcp_servers:\n" unless parse(text)&.key?("mcp_servers")

    Harness::Registration::Block.paste(text, kept) { root_in(it) + 1 }.tap do |back|
      raise Harness::Refused.new(:unsupported) unless entry(back, name) && others(parse(back), name) == others(parse(text), name)
    end
  end

  # Brain's own entry by another name, on its one line.
  def rename(text, from, to)
    range = Harness::Registration::Block.find(text.lines)
    text.lines.each_with_index.map { |line, at| range.cover?(at) ? line.sub(/\A(\s*)#{Regexp.escape(from)}:$/, "\\1#{to}:") : line }.join
  end

  private
    def own_entry(server)
      server.entry(type: false)
    end

    def parse(text)
      data = Psych.safe_load(text, permitted_classes: PERMITTED, aliases: false)
      raise Harness::Refused.new(:unsupported) unless data.nil? || data.is_a?(Hash)

      data
    rescue Psych::Exception
      raise Harness::Refused.new(:unparseable)
    end

    def servers(data)
      servers = data&.dig("mcp_servers")
      raise Harness::Refused.new(:unsupported) unless servers.nil? || servers.is_a?(Hash)

      servers
    end

    # The block under the root `mcp_servers:` line, at the indent of the first server below it (two spaces when it has
    # none yet).
    def under_root(lines, server)
      root = root_in(lines)
      below = lines[(root + 1)..].find { !it.strip.empty? && !it.lstrip.start_with?("#") }
      indent = below && below[/\A */].length.positive? ? below[/\A */] : "  "

      lines[0..root] + Harness::Registration::Block.wrap(server_lines(server, ""), indent:) + lines[(root + 1)..]
    end

    def root_in(lines) = lines.index { ROOT.match?(it) } || raise(Harness::Refused.new(:unsupported))

    # The lines of a server's entry: its key's, and those further in, up to the next key. Blank lines and comments after it are not its own.
    def range_of(lines, name)
      root = root_in(lines)
      first = ((root + 1)...lines.size).find { lines[it].match?(/\A +(["']?)#{Regexp.escape(name)}\1:\s*(?:#.*)?$/) } or raise Harness::Refused.new(:unsupported)
      depth = lines[first][/\A */].size
      after = ((first + 1)...lines.size).find { !spare?(lines[it]) && lines[it][/\A */].size <= depth }

      last = (after || lines.size) - 1
      last -= 1 while spare?(lines[last])
      first..last
    end

    def spare?(line) = line.strip.empty? || line.lstrip.start_with?("#")

    def server_lines(server, indent)
      [ "#{indent}#{server.name}:", "#{indent}  command: #{JSON.generate(server.command)}", "#{indent}  args: #{JSON.generate(server.args)}" ]
    end

    def checked(text, before, server)
      after = parse(text)
      unless servers(after)&.dig(server.name) == own_entry(server) && others(after, server.name) == others(before, server.name)
        raise Harness::Refused.new(:unsupported)
      end
    end

    # The document without the server of this name, with an `mcp_servers` left empty taken out.
    def others(data, name)
      data = data.deep_dup || {}
      data["mcp_servers"]&.delete(name)
      data.delete("mcp_servers") if data["mcp_servers"].blank?
      data
    end
end
