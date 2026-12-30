# What Brain registers in an agent's config (spec/07 §6): its MCP server over stdio. That is the `brain3` wrapper
# (`brain mcp`, the CLI's bridge), called by its absolute path, so the agent finds it whatever its PATH holds. It takes
# the address of this Brain and the file that holds the agent's token (Harness::TokenFile), never the token itself.
# Every agent in the matrix runs a stdio server (P0-06).
class Harness::Registration::Server
  PATH_MAX = 1024
  LOOPBACK = %w[ 127.0.0.1 localhost ::1 [::1] ].freeze
  EXPLICIT_PORT = %r{\Ahttp://[^/]+:\d{1,5}/?\z}

  attr_reader :command, :url, :token_file, :name

  # `name` is what the agent knows it by: `brain3`, or `brain` after the switch (Harness::Named says which).
  def initialize(command:, url:, token_file:, name: Brain::Constants::MCP_SERVER_NAME)
    @name = name
    @command, @url, @token_file = checked_path(command), checked_url(url), checked_path(token_file)
  end

  def args
    [ "mcp", "--url", url, "--token-file", token_file ]
  end

  # The entry, as JSON configs (Claude Code, Cursor) and YAML ones (Hermes) hold it.
  def entry(type: true)
    { "type" => ("stdio" if type), "command" => command, "args" => args }.compact
  end

  # Whether an entry is one Brain wrote for this harness, even if it changed since: it reads this harness's token file,
  # a file only Brain makes.
  def ours?(entry)
    entry.is_a?(Hash) && entry["args"].is_a?(Array) && entry["args"].first == "mcp" && entry["args"].include?(token_file)
  end

  private
    def checked_path(path)
      path = path.to_s
      if path.start_with?("/") && path.length <= PATH_MAX && path.valid_encoding? && !path.match?(Harness::ConfigFolder::UNPRINTABLE)
        path
      else
        raise Harness::Refused.new(:server)
      end
    end

    # Brain's own address on this machine: plain HTTP on loopback, with its port written out (URI would take 80 for a
    # missing one), nothing else.
    def checked_url(url)
      uri = URI.parse(url.to_s)
      if uri.is_a?(URI::HTTP) && uri.scheme == "http" && LOOPBACK.include?(uri.host) && EXPLICIT_PORT.match?(url.to_s) && uri.userinfo.nil? &&
          uri.path.in?([ "", "/" ]) && uri.query.nil? && uri.fragment.nil?
        url.to_s.delete_suffix("/")
      else
        raise Harness::Refused.new(:server)
      end
    rescue URI::InvalidURIError
      raise Harness::Refused.new(:server)
    end
end
