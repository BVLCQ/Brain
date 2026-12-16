# The command catalog (spec/03 §1, ADR-0002): every command, with its method and path, params' JSON Schema, who may call
# it, its gate, inverse, summary and an example. The CLI's `brain commands`, the MCP `describe` action and the agent
# skill read it; the owner never does, so it has no page.
class CommandsController < ApplicationController
  command "commands.list", on: :index, kind: :read, example: {}, ui: false

  def index
    @entries = Brain::Commands::Catalog.entries

    respond_to do |format|
      format.json
    end
  end
end
