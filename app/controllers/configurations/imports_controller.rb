# Configurações › Instância › Importar do Brain 2 (O-04, C-07; the owner's picks A of `imp-origem` and D of `imp-relatorio`): the
# folder, the gate that says what was found in it, the live job, and the report. The owner's in person alone: it is no command, so
# no catalog, CLI or MCP has it. With no importer on there is no such page.
#
# Into a Brain that has records it is another act, with a gate of its own: a new Brain takes the place of this one, by the restore's
# engine (Backup::Restore::ImportPlan), which asks for him once more (Backup::InPerson).
class Configurations::ImportsController < Configurations::BaseController
  # The backup's lock comes before SQLite's one write lock (through_gate), which the gate then takes itself.
  skip_around_action :hold_gate
  before_action :require_importer

  GATE, REPLACE = %w[ brain2.import brain2.replace ].map do |name|
    Brain::Commands::Declaration.build(name, controller_path: "configurations/imports", action: "create", kind: :owner_act, gate: :confirm,
      irreversible: true, params: { brain2_folder: { type: :string, max: LocalFolder::MAX_LENGTH } }, example: {}, ui: true)
  end

  # The field's own schema. What the folder is refused for names it, so that one is answered before Rails logs it (through_gate).
  rescue_from(Brain::Error::Usage) { |refusal| refuse_beside refusal.message }

  def show
    load_page
  end

  def create
    if replaces?
      found.start(by: Backup::InPerson.now)
    else
      Brain2::Import.start(**found.to_h.symbolize_keys)
    end
    redirect_to report_settings_instance_import_path, status: :see_other
  end

  def report
    @report, @run, @replacing = Brain2::Import.report, Brain2::Import.last_run, Backup::Restore::Told.new
    @copy = Brain2::Import::Copy.kept
  end

  private
    def require_importer
      raise ActionController::RoutingError, "no importer is on" unless Brain2::Import.importer
    end

    # Anyone else is refused by either before the database is asked anything.
    def declared_command
      (Current.presence == "owner" && replaces? ? REPLACE : GATE) if action_name == "create"
    end

    # Asked once a request, so what he reads, what is compared and what starts are of one kind.
    def replaces? = @replaces.nil? ? @replaces = Brain2::Import.replaces? : @replaces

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

    # The folder is read before the gate's transaction, so nobody who writes waits for it.
    def prepare_gated_act = found

    def found
      @found ||= begin
        keep_typed
        Brain2::Import.refuse :has_records if Brain2::Import.records? && !replaces?
        refuse_when_busy

        found = Brain2::Import::Found.new(**Brain2::Import.look(@checked_params["brain2_folder"]).symbolize_keys)
        replaces? ? Backup::Restore::ImportPlan.new(found) : found
      end
    end

    # Cancelar opens the page again, which shows him what he typed; one too long for the session's cookie he types again.
    def keep_typed
      typed = @checked_params["brain2_folder"].to_s
      flash[:brain2_folder] = typed if typed.bytesize <= 1.kilobyte
    end

    # A memory being sent again is in the way only of an import into this very Brain (Brain2::Import.define).
    def refuse_when_busy
      busy = Brain2::Import.busy || (Brain2::Import.remaking unless replaces?)
      raise Brain::Error::Validation.new(busy, field: "folder") if busy
    end

    def gate_words
      { act: t(replaces? ? "act_replace" : "act", scope: "imports.gate"), when_text: t(replaces? ? "when_replace" : "when", scope: "imports.gate") }
    end

    def gate_payload = found.to_h

    def gate_preview
      found.lines
    end

    def refuse_beside(message)
      @refusal = message
      load_page
      render :show, status: :unprocessable_entity
    end

    def load_page
      @report, @run = Brain2::Import.report, Brain2::Import.last_run
      @records, @busy, @replacing = Brain2::Import.records?, Brain2::Import.at_work? || Backup::Restore.under_way?, replaces?
      @typed = params[:brain2_folder].presence || flash[:brain2_folder] || @run&.arguments&.dig("folder")
      @holders = Brain::Extensions.registry.entries(:import_entry).map { [ Brain::Extensions.registry.manifest(it.extension).title, Brain::Extensions.on?(it.extension) ] }
    end
end
