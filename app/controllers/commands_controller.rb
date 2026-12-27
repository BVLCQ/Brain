# The command catalog (spec/03 §1, ADR-0002): every command, with its method and path, params' JSON Schema, who may call
# it, its gate, inverse, summary and an example. The CLI's `brain commands`, the MCP `describe` action and the agent
# skill read it; the owner never does, so it has no page. `skills` names the extensions that ship with Brain, are on and bring
# a skill: what `brain skill install` asks before it writes theirs (P4-13f). Never a text, nor an extension that is not Brain's.
class CommandsController < ApplicationController
  command "commands.list", on: :index, kind: :read, example: {}, ui: false

  def index
    @entries = Brain::Commands::Catalog.entries
    @skills = Extension::Skills.official.keys

    respond_to do |format|
      format.json
    end
  end
end
