# The agents Configurações › Agentes connects (F-09, spec/07 §6): how Brain finds each one on this machine, and where
# each keeps the files Conectar writes. Where they come from is the agents matrix (docs/reports/agents-matrix.md, P0-06):
#
# - Claude Code keeps its MCP servers in `.claude.json`: in the home, or in `$CLAUDE_CONFIG_DIR` when the registration
#   names a config folder (Brain 2 2.68.0);
# - Codex keeps them in `config.toml` (TOML), in `~/.codex` or `$CODEX_HOME`;
# - Cursor keeps them in `~/.cursor/mcp.json`. It has no config folder of its own: with `CURSOR_CONFIG_DIR` set it still
#   loaded the home's servers (the matrix, §3.3), so a registration of Cursor names none;
# - Hermes keeps them in `config.yaml`, in `~/.hermes` or `$HERMES_HOME`.
#
# Detection only highlights an agent; the owner's click connects it (U4). It reads the PATH and the home it is given,
# never the process's own.
class Harness::Agent
  attr_reader :kind, :binary, :folder, :variable, :file, :format, :skill_agent, :hook_event

  def initialize(kind:, binary:, folder:, variable:, file:, format:, skill_agent:, file_in_home: false, hook_event: nil)
    @kind, @binary, @folder, @variable, @file, @format, @skill_agent, @hook_event = kind, binary, folder, variable, file, format, skill_agent, hook_event
    @file_in_home = file_in_home
  end

  # `hook_event` is the prompt-submit hook the agent's settings hold, where Conectar installs the recall hook (spec/07
  # §6 step 4, H-05): Claude Code's `UserPromptSubmit`, proven live in the matrix (P0-06). Hermes, Codex and Cursor
  # document one each, none verified live with its stdin shape: each declares its own when it is (ADR-0023 item 5).
  ALL = [
    new(kind: "claude-code", binary: "claude", folder: ".claude", variable: "CLAUDE_CONFIG_DIR", file: ".claude.json",
      format: :json, skill_agent: "claude", file_in_home: true, hook_event: "UserPromptSubmit"),
    new(kind: "codex", binary: "codex", folder: ".codex", variable: "CODEX_HOME", file: "config.toml",
      format: :toml, skill_agent: "codex"),
    new(kind: "cursor", binary: "cursor-agent", folder: ".cursor", variable: nil, file: "mcp.json",
      format: :json, skill_agent: "cursor"),
    new(kind: "hermes", binary: "hermes", folder: ".hermes", variable: "HERMES_HOME", file: "config.yaml",
      format: :yaml, skill_agent: "hermes")
  ].index_by(&:kind).freeze

  class << self
    def all
      ALL.values
    end

    def [](kind)
      ALL[kind.to_s]
    end

    def fetch(kind)
      self[kind] or raise Harness::Refused.new(:unknown_agent)
    end
  end

  # The agent's own name, as Agentes shows it and its harness keeps it.
  def name
    I18n.t(kind, scope: "harnesses.agents")
  end

  # Whether the agent is on this machine: its program on the PATH, or its folder in the home.
  def detected?(home:, path:)
    executable(path:).present? || File.directory?(home.join(folder))
  end

  # The agent's program on the PATH, or nil. Only absolute folders count: a relative one depends on where Brain runs.
  def executable(path:)
    path.to_s.split(File::PATH_SEPARATOR).filter_map do |directory|
      candidate = File.join(directory, binary)
      candidate if directory.start_with?("/") && File.file?(candidate) && File.executable?(candidate)
    end.first
  end

  def config_folder?
    variable.present?
  end

  # Whether Brain can restrict this agent's unattended run to its MCP server alone, with no shell and no file tool (F-08,
  # L-11): the P0-06 matrix proved it live for Claude Code and Hermes. Codex and Cursor cannot be restricted (the matrix,
  # §3.3–3.4): Cursor loads its home's servers whatever it is given and its headless run keeps write and shell; Codex was
  # not live-tested, and its sandbox still exposes the shell. An agent Brain cannot restrict runs no Auto-sync and resumes
  # no session (Harness::Restriction refuses it, with the reason shown).
  RESTRICTABLE = %w[ claude-code hermes ].freeze

  def restrictable?
    RESTRICTABLE.include?(kind)
  end

  # Whether Brain can run this agent apart from itself: with no tool at all (Harness::Restriction::NO_TOOLS), or with a
  # door's alone. Its command line can say so, and its answer comes back as data.
  def toolless?
    kind == "claude-code"
  end

  # The folder the agent reads its settings from: the registration's own (already judged by Harness::ConfigFolder), or
  # the agent's default in the home.
  def base(home:, config_dir: "")
    if config_dir.present?
      raise Harness::Refused.new(:config_folder_unsupported) unless config_folder?

      config_dir
    else
      home.join(folder)
    end
  end

  # The file Brain registers its MCP server in.
  def registration_path(home:, config_dir: "")
    if @file_in_home && config_dir.blank?
      home.join(file)
    else
      File.join(base(home:, config_dir:), file)
    end
  end

  def registration(home:, config_dir: "")
    Harness::Registration.new(format:, path: registration_path(home:, config_dir:), home:)
  end

  # Whether Conectar installs the recall hook for this agent (it has a prompt-submit hook Brain knows).
  def hook? = hook_event.present?

  # The file the agent's settings live in, where its hooks are (Claude Code's `settings.json`), in the config folder
  # when there is one, else the agent's own folder of the home.
  def settings_path(home:, config_dir: "")
    File.join(base(home:, config_dir:), "settings.json")
  end

  # The folder the agent skill goes in (`brain skill install`'s, under the config folder when there is one).
  def skills_root(home:, config_dir: "")
    File.join(base(home:, config_dir:), "skills")
  end

  # What every run and probe Brain starts for this agent adds to the agent's environment: its config folder.
  def environment(config_dir: "")
    if config_dir.present?
      raise Harness::Refused.new(:config_folder_unsupported) unless config_folder?

      { variable => config_dir }
    else
      {}
    end
  end
end
