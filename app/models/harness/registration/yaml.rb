# Hermes's `config.yaml`: the `brain3` server under `mcp_servers`, in Brain's marked block. Psych drops comments when it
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
  NAME = Harness::Registration::NAME
  ROOT = /\Amcp_servers:[ \t]*(?:#.*)?\n?\z/
  PERMITTED = [ Date, Time ].freeze

  extend self

  def state(text, server)
    outside, range = Harness::Registration::Block.split(text)

    if servers(parse(outside.join))&.key?(NAME) then :foreign
    elsif range.nil? then :missing
    elsif (found = servers(parse(text))&.dig(NAME)) == entry(server) then :present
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
    outside.tap { raise Harness::Refused.new(:unsupported) unless others(parse(outside)) == others(parse(text)) }
  end

  private
    def entry(server)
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
      root = lines.index { ROOT.match?(it) } or raise Harness::Refused.new(:unsupported)
      below = lines[(root + 1)..].find { !it.strip.empty? && !it.lstrip.start_with?("#") }
      indent = below && below[/\A */].length.positive? ? below[/\A */] : "  "

      lines[0..root] + Harness::Registration::Block.wrap(server_lines(server, ""), indent:) + lines[(root + 1)..]
    end

    def server_lines(server, indent)
      [ "#{indent}#{NAME}:", "#{indent}  command: #{JSON.generate(server.command)}", "#{indent}  args: #{JSON.generate(server.args)}" ]
    end

    def checked(text, before, server)
      after = parse(text)
      unless servers(after)&.dig(NAME) == entry(server) && others(after) == others(before)
        raise Harness::Refused.new(:unsupported)
      end
    end

    # The document without Brain's server, with an `mcp_servers` left empty taken out.
    def others(data)
      data = data.deep_dup || {}
      data["mcp_servers"]&.delete(NAME)
      data.delete("mcp_servers") if data["mcp_servers"].blank?
      data
    end
end
