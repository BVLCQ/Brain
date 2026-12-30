# The restriction a run Brain starts puts a connected agent under (F-08, L-11; spec/07 §4–5; the P0-06 matrix): its MCP
# server alone, with no shell and no file tool, from a folder of Brain's, with the agent's config folder (P4-08) in its
# environment. P4-10's \"Responder e retomar\" resumes a session under it, and Auto-sync's agent step runs under it (P4-11).
#
# What it never passes is a vendor's bypass flag (`--dangerously-skip-permissions`, `--yolo`, `--full-auto`, `--force`):
# BYPASS_FLAGS is the list a test holds every argv against. An agent that cannot be restricted (Harness::Agent) is refused
# before anything runs, with the reason the owner reads (L-07: never the argv, never what the agent printed).
#
# - Claude Code: `-p <prompt>` with JSON output, `--strict-mcp-config --mcp-config` a file Brain writes in the working
#   folder holding Brain's server alone, `--tools ""` (no built-in tool), `--allowedTools` Brain's tools and the harness's
#   allow rules, `--permission-mode dontAsk` (a tool not allowed is denied and recorded, never asked), and `--resume <id>`.
# - Hermes: `chat -Q --oneshot --ignore-rules -t mcp-<its server's name> -q <prompt>`, the toolset of Brain's server alone, and
#   `--resume <id>`. Its server is the one Conectar registered in its config (P4-08).
#
# A round that reads by his connectors (`connectors`, Q-70 B; AutoSync::Connectors, off until P4-13i) is Claude Code's alone, and
# goes without `--strict-mcp-config`, which hides them. In its place `--setting-sources=` keeps his own settings out, with
# the permissions he gave for when he is there; `--allowedTools` is Brain's tools and those read tools, with no allow rule; and
# `--disallowedTools` refuses the tools known to write, which beats any permission. That the second does what its
# documentation says, and that the connectors still come, nobody has seen yet.
#
# So do a door's run that he approved and the check of a connection (`with_connectors`; ADR-0007, P4-13h): the door has its own tools
# alone, and the other tools known to write are refused by name; the check has none, and of those is refused only the ones that publish
# (PUBLISHERS), since a refusal would hide from it the very tools it is asked about.
#
# Whose token the agent reaches Brain with: the harness's own (its token file, Harness::TokenFile), or, for an Auto-sync
# round, the round's `unattended` token in a file of Brain's inside the working folder (`token_file`), which goes with it.
# The owner's token is never handed to a round. A door's run, like one with no tool, reaches no Brain at all (`apart?`).
class Harness::Restriction
  # The flags no restricted run ever passes (AGENTS.md, spec/07 §5).
  BYPASS_FLAGS = %w[ --dangerously-skip-permissions --yolo --full-auto --force ].freeze
  # How long an agent gets to answer before the run is stopped.
  TIMEOUT = 30.minutes
  # The MCP config file Brain writes in the working folder for `--strict-mcp-config`.
  CONFIG_FILE = "brain-mcp.json"
  # A prompt Brain sends is capped as every text a command takes is (spec/03).
  PROMPT_MAX = 10_000
  # A door's, when Brain laid out a document in it as the Docs API's own requests (Doors::OnePager::Layout), which take several characters for
  # each of his. Windows takes 32,767 in a whole command line, where each quotation mark counts twice.
  DOOR_PROMPT_MAX = 24_000
  # What of that line is left for the prompt as it is written there: a door's other arguments, the names of what it is refused above all, take
  # nearly 7,000 (DoorConnectorTest measures them).
  LINE_MAX = 25_000
  # The tool names a door's list may never carry: Brain's own, by either name this Brain has, or by the `brain_*` shape Brain
  # 2's read tools carry behind another server's name. The run's config names no server of Brain's, so none would resolve; a
  # door that asks for one is refused all the same. The match is case-insensitive: a capital changes no letter of the name
  # Brain refuses (`MCP__brain3__brain_tasks` is the same tool as its lowercase spelling). The manifest refuses them at
  # load; this is the run's own second door.
  BRAIN_TOOLS = /\Amcp__(?:(?:#{Brain::ServerName::NAMES.join("|")})__|[a-z0-9_-]+__brain_)/i
  # Claude Code's session ids (UUIDs), as its output names them. The first character is a letter or a digit, never the
  # dash an agent's own output might lead with (`--dangerously-skip-permissions` reads as a "session" otherwise, and a
  # resume would put it in the argv after `--resume`).
  SESSION = /\A[A-Za-z0-9][A-Za-z0-9-]{7,63}\z/
  # No tool at all: the MCP config names no server, Brain's included, and the argv carries no `--allowedTools`, so `dontAsk` denies
  # every call that would ask, recording the denial. Under the strict flag there is nothing to call; the check of a connection sees
  # his connectors' tools, and that denial is what holds it. His hooks are off too: Brain's own (Harness::Hook) would hand the prompt to Brain and answer with his memory. A
  # run that asks a question about the agent's own connectors — the probe of a connection (P6-01a) — never reaches
  # Google, not even to read, and has no business reading Brain either. A door never runs this way: one without its
  # tools is refused (`door_tools`), here and in the door runner. Only claude-code can run it: a harness whose argv
  # cannot say "no tools" (Hermes today: `-t` would mount Brain's whole toolset, and its output is not the JSON
  # result document the answer is read from) is refused before anything starts, until a toolset-less run exists
  # there (the fix round of PR #33; the run itself is left to P6-01b or its own row).
  NO_TOOLS = :none
  # No hook, and no artifact published: `false` from any source turns those off (https://code.claude.com/docs/en/settings, `enableArtifact`).
  APART_SETTINGS = JSON.generate(disableAllHooks: true, enableArtifact: false).freeze

  # What publishes and comes with Claude Code with nobody having added it: its artifacts, which load even under the strict flag,
  # and Claude Docs. A deny rule may name a whole server.
  PUBLISHERS = %w[ mcp__claude-artifacts__* mcp__claude_ai_Claude_Docs__* ].freeze

  # Whether a command line has room for this prompt, on any machine: Windows writes one more character for each quotation mark, and for each
  # backslash right before one.
  def self.line_takes?(prompt) = prompt.length + prompt.scan(/\\*"/).sum(&:length) <= LINE_MAX

  attr_reader :harness, :prompt, :session, :work_dir, :url, :token_file

  # `session` is the id a former run learned (`--resume`); nil starts a session. `token_file` is the file Brain's server
  # reads the agent's token from; nil is the harness's own. `allowed` is the tool list a door run hands the agent
  # (P4-12, spec/06 §2: only that door's tools); nil is Brain's own tool list, what every run but a door's gets.
  # `connectors` are the read tools of his own connectors, beside Brain's: a run with tools of its own takes none, and each is
  # judged here again. `with_connectors` loads his connectors for a run apart from Brain, a door's or the check's.
  def initialize(harness, prompt:, url:, work_dir:, session: nil, token_file: nil, allowed: nil, connectors: [], with_connectors: false)
    raise Harness::Refused.new(:cannot_restrict) unless harness.agent.restrictable?
    raise Harness::Refused.new(:not_connected) unless harness.connected?
    raise Harness::Refused.new(:session_invalid) if session.present? && !SESSION.match?(session.to_s)
    raise Harness::Refused.new(:door_tools) if allowed.is_a?(Array) && allowed.blank?
    raise Harness::Refused.new(:connector_tools) unless connectors.empty? || (allowed.nil? && harness.agent.toolless? && connectors.all? { Brain::Extensions::ReadTool.for_round?(it) })

    raise ArgumentError, "only a run apart from Brain loads his connectors whole" if with_connectors && allowed.nil?

    @harness, @url, @work_dir = harness, url, work_dir
    @prompt = prompt.to_s
    raise Harness::Refused.new(:prompt_invalid) if @prompt.blank? || @prompt.length > (allowed.is_a?(Array) ? DOOR_PROMPT_MAX : PROMPT_MAX)
    raise Harness::Refused.new(:no_tools_unsupported) if allowed == NO_TOOLS && !harness.agent.toolless?
    raise Harness::Refused.new(:door_unsupported) if allowed.is_a?(Array) && !harness.agent.toolless?
    @session = session.presence
    @token_file = token_file&.to_s
    @allowed, @connectors, @with_connectors = allowed, connectors, with_connectors
  end

  # The agent's program, by its absolute path, on the PATH Brain reads; nil when it is not on this machine.
  def executable
    harness.agent.executable(path: Harness.machine.path)
  end

  def env
    Harness.machine.environment.merge(harness.agent.environment(config_dir: harness.config_dir))
  end

  # The argv the run starts with, the program by its absolute path. Refused when the program is not on this machine.
  def argv
    program = executable or raise Harness::Refused.new(:program_missing)

    case harness.agent_kind
    when "claude-code" then [ program, "-p", prompt, "--output-format", "json", *server_flags, "--mcp-config", config_path,
      "--tools", "", *allowed_flags, *refused_flags, *hook_flags, "--permission-mode", "dontAsk", *resume_flags ]
    when "hermes"
      harness.refuse_foreign_server
      [ program, "chat", "-Q", "--oneshot", "--ignore-rules", "-t", "mcp-#{server_name}", *resume_flags, "-q", prompt ]
    end
  end

  def config_path
    File.join(work_dir, CONFIG_FILE)
  end

  # Brain's server alone, in the working folder, as Claude Code's `--mcp-config` reads it: the entry Conectar
  # registered, by the name this agent has it under (stdio, the wrapper by its absolute path, the token file), never the
  # token. The token file is the one the caller named, or the harness's own. A run apart from Brain gets no server, so no token either.
  def write_config
    File.open(config_path, "w", 0o600) { it.write(JSON.pretty_generate({ "mcpServers" => (apart? ? {} : { server_name => server.entry }) })) }
  end

  # What the agent may call. A door run (P4-12): exactly the tools its declaration registered, named as the agent
  # knows them (the connector's, `mcp__google__create_event`), and nothing beside them — no Brain tool, no allow rule
  # (spec/06 §2: only that door's tools). `NO_TOOLS` (P6-01a): the flag is omitted whole, so `dontAsk` denies every
  # call. Every other restricted run: Brain's tools by their MCP names, and the harness's allow rules
  # (Harness::RulesFile). A door is never among them: a restricted run never applies one (spec/07 §5), and the
  # opportunity door's closing tool is never in an unattended allow-list. A run that reads by his connectors leaves the allow
  # rules out: under the strict flag one that names a connector's tool reaches nothing, and here it would, whatever Fontes says.
  def allowed_tools
    if toolless?
      []
    elsif @allowed
      tools = @allowed.map(&:to_s)
      raise Harness::Refused.new(:door_tools_brain) if tools.any? { it.match?(BRAIN_TOOLS) }

      tools
    else
      tools = BrainMcp::Group.all.map(&:name) + BrainMcp::Group::READ_TOOLS - %w[ brain_doors ]
      tools.map { "#{own_prefix}#{it}" } + (reading? ? @connectors : harness.allow_rules.map { it.sub(/\A#{Brain::ServerName::TOOL}/, own_prefix) })
    end
  end

  # What a run that has his connectors is refused by name, on whatever server it is: all that is known to write, but the names of what a
  # door's run was handed, since a refusal beats what is allowed. Another server's tool of one of those names is held by the allow-list.
  def refused_tools
    return [] unless his_connectors?
    return PUBLISHERS if toolless?

    (Source::Kind.write_tools.map { "mcp__*__#{it}" } + PUBLISHERS).reject { |refused| Array(@allowed).any? { File.fnmatch?(refused, it) } }
  end

  private
    # Asked once, so the config and the tools of a run say the same. A rule he allowed under the other name is of the same tool.
    def server_name = @server_name ||= harness.server_name
    def own_prefix = "mcp__#{server_name}__"

    def toolless? = @allowed == NO_TOOLS
    def reading? = @connectors.any?
    def his_connectors? = reading? || @with_connectors

    # A run that never reaches Brain: one with no tool, and a door's. What a door's agent did is read from its answer
    # (Doors::Attempt), so Brain's server would only give an agent that reads the owner's Drive a way into his records, and
    # his hooks would hand it his memory beside the payload he approved.
    def apart? = toolless? || @allowed.is_a?(Array)

    def server
      file = token_file || Harness::TokenFile.new(slug: harness.slug, home: Harness.machine.home).path
      Harness::Registration::Server.new(command: Harness.machine.command, url:, token_file: file, name: server_name)
    end

    def server_flags
      his_connectors? ? [ "--setting-sources=" ] : [ "--strict-mcp-config" ]
    end

    def refused_flags
      refused_tools.any? ? [ "--disallowedTools", *refused_tools ] : []
    end

    # His hooks are commands of his shell, and Brain's own answers with his memory: neither runs beside what others wrote.
    def hook_flags
      apart? || reading? ? [ "--settings", APART_SETTINGS ] : []
    end

    def resume_flags
      session ? [ "--resume", session ] : []
    end

    def allowed_flags
      tools = allowed_tools
      tools.empty? ? [] : [ "--allowedTools", *tools ]
    end
end
