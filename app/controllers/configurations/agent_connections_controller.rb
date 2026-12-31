# Conectar and Desconectar on Agentes (F-09, spec/07 §6). Conectar starts a live job the agent's detail follows; the
# owner may leave while it runs. Desconectar takes away what Brain installed for the agent, behind the browser's
# confirmation, and revokes its token. Both are the owner's in person: Conectar issues a token (Harness::Connectable).
class Configurations::AgentConnectionsController < Configurations::BaseController
  include AgentScoped

  def create
    starts_over, taken = !@harness.connected? || @harness.leftover?, taken_from_another?
    @harness.connect(scopes: Harness.scopes(relay: chosen?(:relay), write: chosen?(:write)), url: request.base_url, skills: asked[:skills].to_a)
    back_to_agent notice: [ t("configurations.agent_connections.create.started", agent: @harness.name), (t("configurations.agent_connections.create.taken") if taken), (aside_left if starts_over) ].compact.join(" ")
  end

  # The token is revoked whatever stays behind; what the home would not give up is said, so the owner can fix it and
  # press Desconectar again, and so is what was another Brain's, or his own by now.
  def destroy
    removal = @harness.persisted? ? @harness.disconnect : Harness::Connectable::Removal.new
    said = [ t(outcome_of(removal), scope: "configurations.agent_connections.destroy", agent: @harness.name,
      why: removal.refusals.values.map { Harness::Kinds.message_for(it) }.uniq.join(" ")), *changed_by_hand(removal),
      (t("configurations.agent_connections.files_of_another") if removal.another), aside_left ].compact
    back_to_agent (outcome_of(removal) == :done && aside_left.nil? ? :notice : :alert) => said.join(" ")
  end

  private
    def aside_left = (t("configurations.agent_connections.aside_left") if @harness.rules_aside?)

    # What stayed decides what he is told, and where he is sent: there is a Desconectar to press again only while the agent
    # holds something of Brain's of its own, and what he allowed is then taken by Tirar.
    def outcome_of(removal)
      if removal.another then :of_another
      elsif removal.refusals.key?(:rules_file) then @harness.connected? ? :rules_and_more_left : :rules_left
      elsif removal.refusals.any? then @harness.connected? ? :partial : (removal.unread ? :unread_left : :token_left)
      else removal.his? ? :yours_left : :done
      end
    end

    # What he had changed in what Brain put there, whether it went or stayed.
    def changed_by_hand(removal)
      went = removal.changed.keys.map { t(it, scope: "configurations.agent_connections.destroy.went") }
      [
        (t("configurations.agent_connections.destroy.went_changed", what: went.to_sentence) if went.any?),
        (t("configurations.agent_connections.destroy.skill_changed") if removal.skills.any? && !removal.refusals.key?(:skill)),
        (t("configurations.agent_connections.destroy.own_server") if removal.own_server)
      ].compact
    end

    # Asked before Conectar's job writes this Brain's token over it. A file that cannot be read is the job's to say.
    def taken_from_another?
      @harness.taken_by_another?
    rescue Harness::Refused
      false
    end

    # Reading is always given; relaying and writing are the owner's ticks (F-03). Nothing else is a scope here.
    def chosen?(scope) = asked[scope] == "1"

    # His ticks, and the extensions' skills the page named, by content (Extension::Skills).
    def asked = params.expect(connection: [ :relay, :write, skills: [] ])
end
