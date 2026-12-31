# Saúde's daily drift check (spec/07 §6, P4-08d): what Conectar installed for a connected agent, read back from its home
# with nothing written. An agent that rewrites its own config from memory, a file the owner edited by hand, a token
# revoked on Agentes or a skill an update left behind each show as drift, which Saúde words for the owner
# (Health::Checks.agents) and Agentes fixes.
module Harness::Drifting
  SERVER = { missing: :server_missing, changed: :server_changed, foreign: :server_foreign }.freeze
  HOOK = { missing: :hook_missing, changed: :hook_changed }.freeze
  SCRIPT = { missing: :hook_script_missing, changed: :hook_script_changed }.freeze
  TOKEN_FILE = { missing: :token_file_missing, open: :token_file_open }.freeze
  SKILL = { missing: :skill_missing, stale: :skill_stale, changed: :skill_changed }.freeze

  # What drifted, as the reasons Saúde words (`health.checks.agents.parts`), in the order of Conectar's steps; none while
  # everything is as Conectar left it. A Desconectar that left Brain's files is one reason of its own: its token is
  # revoked, so nothing else is read. So is one that another Brain of this computer took since: what is there is that
  # one's. An agent of a kind Brain keeps no files for ("Outro agente") has nothing to read.
  def drift
    if !connected? || Harness::Agent[agent_kind].nil? then []
    elsif leftover? then [ :leftover ]
    elsif of_another? then [ :of_another ]
    else [ token_drift, server_drift, cli_drift, skill_drift, hook_drift ].compact
    end
  end

  private
    # A file that does not read is said below, as the part it is.
    def of_another?
      taken_by_another?
    rescue Harness::Refused
      false
    end

    def token_drift
      access_tokens.active.none? ? :token_revoked : TOKEN_FILE[token_file.state]
    rescue Harness::Refused
      :token_file_unreadable
    end

    # Brain's server as the newest Conectar wrote it, the address included (ADR-0016 item 21).
    def server_drift
      mcp_registered ? SERVER[registration.state(server(url: registered_url))] : :server_missing
    rescue Harness::Refused
      :server_unreadable
    end

    # The recall hook as the newest Conectar wrote it (the entry, then the script it runs), the address included as
    # the server's is. Only an agent whose hook Conectar installs has one (Harness::Agent#hook?). One connected before
    # Conectar installed hooks (before P5-06) has the flag clear, so nothing is read of the hook and the drift is
    # `hook_missing`: the reason Saúde words, and Conectar again installs it and records it (Connectable#record_connection).
    def hook_drift
      return nil unless installs_hook?
      return :hook_missing unless hook_installed

      installed = hook(url: registered_url)
      state = installed.settings.state(installed)
      state == :present ? SCRIPT[installed.script.state] : HOOK[state]
    rescue Harness::Refused
      :hook_unreadable
    end

    # The registration calls the wrapper by its absolute path (ADR-0016 item 8).
    def cli_drift
      :cli_missing unless Harness.machine.executable?(Harness.machine.command)
    end

    def skill_drift
      SKILL[skill.status] if skill_installed
    rescue Brain::Cli::Failure, Harness::Refused
      :skill_unreadable
    end

    # The address the newest Conectar that wrote Brain's server was given. Conectar records the connection only once
    # that step is done, so a connected agent always has one; the installed Brain's own address stands in otherwise.
    def registered_url
      writer = runs.where(kind: "harness_connect").includes(:steps).find { |run| run.steps.any? { it.key == "mcp" && it.done? } }
      writer&.arguments&.dig("url") || Harness::Connectable::REMOVAL_URL
    end
end
