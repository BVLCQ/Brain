require "mcp"

module BrainMcp
  # The prompts (F-07, spec/03 §5): Brain 2's skills, rewritten to name tool actions, one Markdown file each in
  # `app/mcp/prompts/` (Brain::SkillPack, which `brain skill install` reads too). A full prompt is served with the rules
  # every request follows; a pointer is the one line that says which screen took the skill's work.
  #
  # A prompt that takes the owner's request (`argument` in its frontmatter) has one optional argument, `pedido`, appended
  # below the prompt as the owner's words: capped as any string a command takes, and stripped of the escape sequences,
  # control characters and bidirectional marks a terminal or a reader could act on (Brain::Cli::Terminal.clean).
  module Prompts
    ARGUMENT = "pedido"

    module_function

    # The prompts of the moment (F-07, P4-12): Brain 2's skills from their files, then the skills of the extensions
    # that are on (O-05), each saying first which extension it is of and whether that one is Brain's. That line leaves none
    # of them a pointer, so the rules always come after it: only a prompt of Brain's own may go without (ADR-0030 item 5).
    def all
      [ *Brain::SkillPack.prompts, *Extension::Skills.offered.flat_map(&:served) ].map { build(it) }
    end

    def build(prompt)
      arguments = prompt.argument ? [ MCP::Prompt::Argument.new(name: ARGUMENT, description: prompt.argument, required: false) ] : []

      MCP::Prompt.define(name: prompt.name, description: prompt.description, arguments:) do |args|
        Prompts.result(prompt, args)
      end
    end

    def result(prompt, args)
      text = Brain::SkillPack.text(prompt)
      request = request_of(prompt, args)
      text = "#{text.rstrip}\n\n#{I18n.t("mcp.prompts.request")}\n\n#{request}\n" if request

      MCP::Prompt::Result.new(description: prompt.description, messages: [ MCP::Prompt::Message.new(role: "user", content: MCP::Content::Text.new(text)) ])
    end

    def request_of(prompt, args)
      args = args.to_h.transform_keys(&:to_s)
      refuse I18n.t("mcp.prompts.errors.unknown", argument: ARGUMENT) unless (args.keys - [ ARGUMENT ]).empty? && (prompt.argument || args.empty?)

      value = args[ARGUMENT]
      return if value.nil?

      refuse I18n.t("mcp.prompts.errors.text", argument: ARGUMENT) unless value.is_a?(String)
      refuse I18n.t("brain.errors.param_too_long", field: ARGUMENT, max: Brain::Commands::Declaration::MAX_LENGTH) if value.length > Brain::Commands::Declaration::MAX_LENGTH

      Brain::Cli::Terminal.clean(value).strip.presence
    end

    def refuse(message)
      raise MCP::Server::RequestHandlerError.new(message, nil, error_type: :invalid_params, error_code: JsonRpcHandler::ErrorCode::INVALID_PARAMS)
    end
  end
end
