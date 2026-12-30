# Configurações › Instância › Importar do Brain 2 › A troca e a volta (C-07, P9-03a; the owner's pick A of `imp-troca`): which of the two
# is on, the live job, "Usar o Brain 3" and "Voltar para o Brain 2". The owner's in person alone: it is no command, so no catalog, CLI or
# MCP has it. The way back needs no importer: with something of Brain 2's kept, the page is here whatever extensions are on.
class Configurations::ImportSwitchesController < Configurations::BaseController
  # The backup's lock comes before SQLite's one write lock (through_gate), which the gate then takes itself.
  skip_around_action :hold_gate
  before_action :require_importer_or_aside

  SWITCH = Brain::Commands::Declaration.build("brain2.switch", controller_path: "configurations/import_switches", action: "create", kind: :owner_act, gate: :confirm,
    irreversible: true, params: { anyway: { type: :boolean } }, example: {}, ui: true)
  BACK = Brain::Commands::Declaration.build("brain2.back", controller_path: "configurations/import_switches", action: "destroy", kind: :owner_act, gate: :confirm,
    irreversible: true, params: {}, example: {}, ui: true)

  def show
    load_page
  end

  def create
    Brain2::Switch.start(asked)
    redirect_to settings_instance_import_switch_path, status: :see_other
  end

  def destroy
    Brain2::Switch.start_back(asked)
    redirect_to settings_instance_import_switch_path, status: :see_other
  end

  private
    def require_importer_or_aside
      raise ActionController::RoutingError, "no importer is on" unless Brain2::Import.importer || (Brain2::Aside.current && !Demo.for_show?)
    end

    def declared_command = { "create" => SWITCH, "destroy" => BACK }[action_name]

    # No token opens it, so a token's write meets the form's own check, as on every page of his (spec/01 §8).
    def verified_request?
      super && (request.get? || bearer_token.blank? || !protect_against_forgery?)
    end

    def refuse_unknown_format
      raise ActionController::UnknownFormat unless request.format.html?
    end

    # No copy or restore begins between what the ticket is compared with and the start.
    def through_gate(&)
      Backup::Restore.exclusively { super }
    rescue Brain::Extensions::Refused, Brain::Error::Validation => refusal
      refuse_beside refusal.message
    end

    # Brain 2 is looked at before the gate's transaction, so nobody who writes waits for it. What it wrote since the import is offered to be
    # brought first, before any yes.
    def prepare_gated_act
      if (busy = Brain2::Switch.busy) then raise Brain::Error::Validation.new(busy, field: "run")
      elsif action_name == "create" && asked.wrote? && !@checked_params["anyway"]
        @wrote = true
        raise Brain::Error::Validation.new(t("configurations.import_switches.show.wrote"), field: "run")
      else asked
      end
    end

    def asked = @asked ||= action_name == "create" ? Brain2::Switch.plan : Brain2::Switch.way_back

    def gate_words
      if action_name == "create" && asked.completes? then { act: t("brain2_switch.gate.act_complete"), when_text: t("brain2_switch.gate.when"), submit: t("brain2_switch.gate.submit_complete") }
      elsif action_name == "create" then { act: t("brain2_switch.gate.act"), when_text: t("brain2_switch.gate.when") }
      else { act: t("brain2_switch.gate.act_back"), when_text: t("brain2_switch.gate.when_back") }
      end
    end

    def gate_payload = asked.to_h
    def gate_preview = asked.lines
    def gate_warning = (asked.warning if action_name == "create")

    def refuse_beside(message)
      @refusal = message unless @wrote
      load_page
      render :show, status: :unprocessable_entity
    end

    def load_page
      @standing, @run, @busy = Brain2::Switch::Standing.new, Brain2::Switch.last_run, Brain2::Switch.busy.present?
      @importer = Brain2::Import.importer_name.present?
      # A switch on its way, or stopped, goes on from its own steps: a second "Usar o Brain 3" beside them would only begin it again.
      @under_way = @run&.kind == "brain2_switch" && (@run.active? || @run.retryable?)
      @held = @importer ? Brain2::Switch.held : :extension_off
    end
end
