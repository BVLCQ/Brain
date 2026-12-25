# Conectar and Desconectar on Agentes (F-09, spec/07 §6). Conectar starts a live job the agent's detail follows; the
# owner may leave while it runs. Desconectar takes away what Brain installed for the agent, behind the browser's
# confirmation, and revokes its token. Both are the owner's in person: Conectar issues a token (Harness::Connectable).
class Configurations::AgentConnectionsController < Configurations::BaseController
  include AgentScoped

  def create
    starts_over = !@harness.connected? || @harness.leftover?
    @harness.connect(scopes: Harness.scopes(relay: chosen?(:relay), write: chosen?(:write)), url: request.base_url, skills: asked[:skills].to_a)
    back_to_agent notice: [ t("configurations.agent_connections.create.started", agent: @harness.name), (aside_left if starts_over) ].compact.join(" ")
  end

  # The token is revoked whatever stays behind; what the home would not give up is said, so the owner can fix it and
  # press Desconectar again.
  def destroy
    kept = @harness.persisted? ? @harness.disconnect : {}
    said = t(kept.any? ? outcome_of(kept.keys) : :done, scope: "configurations.agent_connections.destroy", agent: @harness.name,
      why: kept.values.map { Harness::Kinds.message_for(it) }.uniq.join(" "))
    back_to_agent (kept.any? || aside_left ? :alert : :notice) => [ said, aside_left ].compact.join(" ")
  end

  private
    def aside_left = (t("configurations.agent_connections.aside_left") if @harness.rules_aside?)

    # What stayed decides what he is told, and where he is sent: there is a Desconectar to press again only while the agent
    # holds something of Brain's of its own, and what he allowed is then taken by Tirar.
    def outcome_of(parts)
      if parts.include?(:rules_file)
        @harness.connected? ? :rules_and_more_left : :rules_left
      else
        @harness.connected? ? :partial : :token_left
      end
    end

    # Reading is always given; relaying and writing are the owner's ticks (F-03). Nothing else is a scope here.
    def chosen?(scope) = asked[scope] == "1"

    # His ticks, and the extensions' skills the page named, by content (Extension::Skills).
    def asked = params.expect(connection: [ :relay, :write, skills: [] ])
end
