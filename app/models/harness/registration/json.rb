# Claude Code's `.claude.json` and Cursor's `mcp.json`: the `brain3` entry of the `mcpServers` object. JSON has no
# comments, so the entry is its own mark: it is Brain's when it reads this harness's token file (Server#ours?). The
# rest of the document is kept as it parsed, in its order, and written back as the agents write it (two spaces).
module Harness::Registration::Json
  NAME = Harness::Registration::NAME

  extend self

  def state(text, server)
    entry = servers(parse(text))&.dig(NAME)

    if entry.nil? then :missing
    elsif entry == server.entry then :present
    elsif server.ours?(entry) then :changed
    else :foreign
    end
  end

  def with(text, server)
    data = parse(text)
    (servers(data) || data["mcpServers"] = {})[NAME] = server.entry
    generate(data, text)
  end

  # The document without Brain's entry, or nothing when the document is left empty.
  def without(text, _server)
    data = parse(text)
    servers(data).delete(NAME)
    data.delete("mcpServers") if data["mcpServers"].empty?
    data.empty? ? "" : generate(data, text)
  end

  private
    def parse(text)
      data = text.strip.empty? ? {} : JSON.parse(text)
      raise Harness::Refused.new(:unsupported) unless data.is_a?(Hash)

      data
    rescue JSON::ParserError, JSON::NestingError
      raise Harness::Refused.new(:unparseable)
    end

    def servers(data)
      servers = data["mcpServers"]
      raise Harness::Refused.new(:unsupported) unless servers.nil? || servers.is_a?(Hash)

      servers
    end

    # The new document, once it reads back as the one before with only Brain's entry changed.
    def generate(data, before)
      JSON.pretty_generate(data).concat("\n").tap do |after|
        raise Harness::Refused.new(:unsupported) unless others(parse(after)) == others(parse(before))
      end
    end

    def others(data)
      data = data.deep_dup
      data["mcpServers"]&.delete(NAME)
      data.delete("mcpServers") if data["mcpServers"].blank?
      data
    end
end
