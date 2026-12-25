# "Restaurar…" on a copy, "Voltar para a anterior" and "Apagar de vez…" (C-11, spec/06 §6): the owner's in person alone, behind a gate
# that says what it does and binds what it says (Backup::Restore::Plan, Backup::Restore::LettingGo::Plan). They are no commands, so no
# catalog, CLI or MCP has them: their gates are declared here, and the actions are never opened to agents. The engine asks for him
# again (Backup::InPerson).
class Configurations::RestoresController < Configurations::BaseController
  include BackupPage

  # The backup's lock comes before SQLite's one write lock (through_gate), which the gate then takes itself.
  skip_around_action :hold_gate

  GATES = { "copy" => [ "backup.restore", "create", :confirm ], "kept" => [ "backup.go_back", "create", :confirm ],
    "let_go" => [ "backup.let_go", "destroy", :typed_consent ] }.transform_values do |name, action, gate|
    Brain::Commands::Declaration.build(name, controller_path: "configurations/restores", action:, kind: :owner_act, gate:, irreversible: true,
      params: { copy: { type: :string, max: 60 }, kept: { type: :string, max: 60 } }, example: {}, ui: true)
  end.freeze

  # A refusal is said beside the copy it is of, and nothing was touched.
  rescue_from(Backup::Restore::Refused) { |refused| refuse_beside t(refused.reason, scope: "restores.reasons") }
  rescue_from(Brain::Error::Validation, Brain::Error::Usage) { |refusal| refuse_beside refusal.message }

  # The page's live job is the answer: a notice would stay on it after the switch.
  def create
    plan.start(by: Backup::InPerson.now)
    redirect_to settings_backup_path, status: :see_other
  end

  # The kept Brain he chose goes, for good.
  def destroy
    plan.start(by: Backup::InPerson.now)
    redirect_to settings_backup_path, status: :see_other, notice: t("restores.let_go")
  end

  private
    def declared_command
      case action_name
      when "create" then GATES[params[:kept].present? ? "kept" : "copy"]
      when "destroy" then GATES["let_go"]
      end
    end

    # No token opens it, so a token's call meets the form's own check, as on every page of his (spec/01 §8).
    def verified_request?
      super && (bearer_token.blank? || !protect_against_forgery?)
    end

    # A page's act: his JSON face has none, and an agent's call was refused before this.
    def refuse_unknown_format
      raise ActionController::UnknownFormat unless request.format.html?
    end

    # The backup's lock before the gate's transaction, so what the ticket is compared with is what starts.
    def through_gate(&)
      raise Brain::Error::Validation, t("restores.refusals.unavailable") unless Backup::Restore.availability.call

      Backup::Restore.exclusively { super }
    end

    # What is lost with a kept Brain is read file by file: before the gate's transaction, so nobody who writes waits for that.
    def prepare_gated_act = (plan if letting_go?)

    def plan
      @plan ||= if letting_go? then Backup::Restore::LettingGo::Plan.of(kept: @checked_params["kept"])
      else Backup::Restore::Plan.of(**@checked_params.symbolize_keys.compact_blank)
      end
    end

    def letting_go? = action_name == "destroy"

    # The date, the size and that it is for good are in the act itself, which stands over the field he types in.
    def gate_words
      return { act: t("restores.gate.let_go", at: plan.until_when, size: helpers.backup_size(plan.proof.bytes), count: plan.proof.files), when_text: t("restores.gate.let_go_when") } if letting_go?

      { act: t(plan.back? ? "act_back" : "act", scope: "restores.gate"), when_text: t("restores.gate.when") }
    end

    def gate_payload = plan.to_h
    def gate_preview = plan.lines
    def gate_warning = (plan.warning if letting_go?)

    def refuse_beside(message)
      @restore_refusal = { of: @checked_params.to_h.values.compact_blank.first, message: }
      load_backup
      render "configurations/backup/show", status: :unprocessable_entity
    end
end
