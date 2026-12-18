# An agent's own config folder on Agentes (spec/07 §6, Brain 2 2.68.0): the one place it is edited. Empty is the agent's
# default account. Brain judges the folder before it uses it (Harness::ConfigFolder), and moves a connected agent's
# connection there. The owner's in person: it decides where Brain writes in his home.
class Configurations::AgentConfigFoldersController < Configurations::BaseController
  include AgentScoped

  def update
    folder = params.expect(config_folder: %i[ path ])[:path].to_s.first(Harness::ConfigFolder::MAX_LENGTH + 1)
    reconnect = @harness.connected?

    if @harness.change_config_folder(folder, url: request.base_url)
      back_to_agent notice: t(outcome(reconnect), scope: "configurations.agent_config_folders.update", agent: @harness.name)
    else
      back_to_agent notice: t("configurations.agent_config_folders.update.unchanged", agent: @harness.name)
    end
  end

  private
    def outcome(reconnect)
      if reconnect then :moved
      elsif @harness.config_dir.present? then :saved
      else :default
      end
    end
end
