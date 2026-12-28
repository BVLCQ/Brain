# An extension's own network (R4, P7-03b), in a dialog over Extensões: the hosts it declares, his yes to them, which he types in
# the gate's dialog, and its key. It is his in person and no command: a package's skill may be what asks an agent for it
# (ADR-0030 item 31). The ticket is of the declaration he read, so one that changed since asks again.
class Configurations::Extensions::NetworksController < Configurations::BaseController
  include OverNetwork

  GATE = Brain::Commands::Declaration.build("extensions.network", controller_path: "configurations/extensions/networks", action: "create", kind: :owner_act,
    gate: :typed_consent, irreversible: true, example: {}, ui: true)

  before_action :set_extension

  def show
    @extension.native? ? set_natives : set_list
  end

  def create
    @extension.allow_network
    back_with "opened", title: network_title
  end

  def destroy
    @extension.close_network
    back_with "closed", title: network_title
  end

  private
    # A page's own write and no command, so a token's meets the form's check first, as on every page of his (spec/01 §8).
    def gate_declaration = (GATE if action_name == "create")
    def gate_reason = nil
    def carried_params = {}

    def set_extension
      @extension = Extension.find_by!(name: params[:extension_name])
      raise ActiveRecord::RecordNotFound unless @extension.network_state
      @extension.refuse_unloaded if action_name == "create"
    end

    def gate_words = @extension.native? ? { act: network_words("act"), when_text: network_words("when") } : {}
    def gate_payload = { "declaration" => @extension.network_fingerprint }

    # The hosts one a line, by the names he judges; then the key's, and what stays his.
    def gate_preview
      network = @extension.network
      [ Gate::Line.say("configurations.extensions.networks.asks", title: Gate::Line.theirs(network_title)), *network[:hosts].map { Gate::Line.id(it).under },
        (say(:key, host: Gate::Line.id(network[:credential])) if network[:credential]), say(:sends), say(:takes_back) ].compact
    end

    def say(key, **values) = Gate::Line.say("configurations.extensions.networks.#{@extension.native? ? "native" : "package"}.gate.#{key}", **values)
end
