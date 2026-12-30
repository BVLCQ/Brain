# frozen_string_literal: true

require "json"
require_relative "constants"

module Brain
  # The name of Brain's MCP server on this computer now (B-10, P9-03b): `brain3`, and `brain` from the moment the switch from Brain 2 went
  # through his agents until the way back begins. The journal of the switch says it (Brain2::Aside), on the disk, so an older database restored
  # does not forget it and the CLI reads the same. For one agent, its own config says it first (Harness::Named).
  module ServerName
    NAMES = [ Constants::MCP_SERVER_NAME, Constants::SWITCHED_MCP_SERVER_NAME ].freeze
    # A tool of Brain's as an agent names it, by either name.
    TOOL = /mcp__(?:#{NAMES.join("|")})__/i
    JOURNALS = "brain2-switch/[0-9]*/journal.json"

    module_function

    def at(data_dir) = switched?(data_dir, "agents_at") ? Constants::SWITCHED_MCP_SERVER_NAME : Constants::MCP_SERVER_NAME

    # Whether the newest journal says that the switch did this part (`agents_at`, or `names_at` for Brain::AppName), and the way back did not end. One that
    # does not read says nothing.
    def switched?(data_dir, part)
      newest = Dir.glob(File.join(data_dir.to_s, JOURNALS)).max_by { File.basename(File.dirname(it)).to_i }
      journal = JSON.parse(File.read(newest, encoding: "UTF-8")) if newest
      journal.is_a?(Hash) && !journal[part].nil? && journal["returned_at"].nil?
    rescue JSON::ParserError, SystemCallError
      false
    end
  end
end
