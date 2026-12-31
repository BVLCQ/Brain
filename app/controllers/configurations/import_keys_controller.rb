# The keys of his Brain 2, on the import's page (P9-02, spec/09 §1): one press reads their names and opens the gate with what
# becomes of each, and his yes stores the ones that come, encrypted, where Memória keeps a slot's key (MemorySetup#configure). It
# needs no import, and an import brings none. The owner's in person alone and no command, as the import is: an agent neither
# reads the names nor brings a key. No value is a param, a run's argument, a flash or a payload.
class Configurations::ImportKeysController < Configurations::ImportsController
  include MemoryChange

  GATE = Brain::Commands::Declaration.build("brain2.keys", controller_path: "configurations/import_keys", action: "create", kind: :owner_act, gate: :confirm,
    irreversible: true, params: Configurations::ImportsController::GATE.params, example: {}, ui: true)

  before_action :show_what_stays, only: :create

  def create
    @held = refuse_key_when_busy(*found.slots)
    MemorySetup.current.configure(slots: found.choices)
    redirect_to settings_instance_import_path, status: :see_other
  end

  private
    def declared_command = (GATE if action_name == "create")

    # With no key to bring there is nothing to say yes to: the page tells him why, name by name.
    def show_what_stays
      return if found.any?

      @names = found.lines
      load_page
      render :show, status: :unprocessable_entity
    rescue Brain::Extensions::Refused, Brain::Error::Validation => refusal
      refuse_beside refusal.message
    end

    def found
      @found ||= begin
        keep_typed
        refuse_when_busy
        Brain2::Import::Keys.look(@checked_params["brain2_folder"])
      end
    end

    def gate_words = { act: t("imports.keys.act"), when_text: t("imports.keys.when") }

    # The server gets them once they are kept.
    def answer_gated_act
      of_slots = found.slots.map { t(it, scope: "memory_setup.slots_of") }.to_sentence
      flash[:notice] = [ t("imports.keys.done", count: found.slots.size, of_slots:), next_step ].compact.join(" ")
    end

    # A memory job that began since the act looked keeps this one out: the keys are stored all the same, and he is told.
    def next_step
      if @held && apply_memory_key then t("configurations.memory_modes.update.applying")
      else found.slots.filter_map { told_waiting(it) }.first
      end
    rescue Brain::Error::Validation => busy
      busy.message
    end
end
