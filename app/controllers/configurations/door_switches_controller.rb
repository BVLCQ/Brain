# A door's switch on Portas (spec/06 §2): turning it on is the owner's consent, an owner act he confirms in the gate's
# dialog (P3-04), and each run through it is still approved on its exact payload; turning it off, anyone may, but a door that
# protects him, the backup (DoorSetting#turn_off, D-11).
# The door's destinations arrive with each door in Phase 6. The backup is the one that then runs alone, so it is turned on
# in words of its own (Backup::Consent).
class Configurations::DoorSwitchesController < Configurations::BaseController
  include RefusedOnPage

  # An agent states where its act came from (C-05): turning a door off is a fact, and an agent
  # alone that tries to turn one on meets the owner's gate, not a missing source. The scope is not `door`, the path's.
  command "settings.door_on", on: :create, kind: :owner_act, gate: :confirm, inverse: "settings.door_off", scope: :door_switch, ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}
  command "settings.door_off", on: :destroy, kind: :fact, owner_word: :guarded, inverse: "settings.door_on", scope: :door_switch, ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}

  before_action :set_door

  def create
    # A door on whose consent the declaration left behind is consented to again (P6-01c): the same switch and the same
    # gate, and the words say it was a new consent, not a first turning on.
    renewed = @door.consent_void?
    @door.turn_on(**provenance)
    respond_with(consent&.turned_on || t(@door.approved, scope: "configurations.door_switches.create.#{renewed ? "renewed" : "done"}", door: @door.title))
  end

  def destroy
    @door.turn_off(**provenance)
    respond_with(consent&.turned_off || t("configurations.door_switches.destroy.done", door: @door.title))
  end

  private
    # The owner's page never states a provenance (a browser cannot assert it); an agent's comes with its call.
    def provenance
      Current.presence == "owner" ? {} : params.fetch(:door_switch, {}).permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end

    # A door Portas lists now: the Core's, and those of the extensions that are on. One that is no more says so.
    def set_door
      raise Brain::Error::NotFound, DoorSetting.retired_words(params[:door]) if DoorSetting.retired?(params[:door])

      @door = DoorSetting.listed.find { it.door == params[:door] } or raise ActiveRecord::RecordNotFound
    end

    def respond_with(summary)
      respond_to do |format|
        format.html { redirect_to settings_doors_path(porta: @door.door), status: :see_other, notice: summary }
        format.json { render json: { ok: true, data: { door: @door.door, enabled: @door.enabled, open: @door.open? }, summary: } }
      end
    end

    # What the owner says yes to is what stands when he says it: a folder changed since the dialog opened asks again.
    def gate_payload
      super.merge("declaration" => @door.fingerprint).compact
    end

    # What the gate's dialog shows: the door, what it does, and that each run is still approved on its payload.
    def gate_preview
      consent&.lines || [ Gate::Line.say("configurations.door_switches.gate.door", door: @door.title, does: @door.purpose), Gate::Line.say("configurations.door_switches.gate.runs.#{@door.approved}") ]
    end

    def gate_words
      consent ? { act: consent.act, when_text: consent.when_text } : super
    end

    def consent
      Backup::Consent.new if @door.door == Backup::KIND
    end
end
