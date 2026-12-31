# Turning an extension on (spec/11 §5.6; the owner's pick A of `ext-cadeia`). `new` shows, over the list, its chain in
# the order it turns on, after the memory provider it replaces and its Revisão items (spec/11 §3, O-06), the
# permissions of what turns on summed, and each door: asked the first time, its earlier consent restored after (O-07).
# `create` turns the chain on with the doors the owner consents to, and says what went off and what came back with it:
# the doors' consent and the Revisão items (O-06). Every door run is still approved on its exact payload.
#
# As a command it takes no answer of the dialog's: what he read and consented to travels under `gate`, which only his own session
# has (Commandable::RESERVED), and whatever the dialog is there to show refuses every other voice (Extension::Activation#turn_on).
class Configurations::Extensions::ActivationsController < Configurations::BaseController
  command "settings.extension_on", on: :create, kind: :fact, attended: true, owner_word: :guarded, inverse: "settings.extension_off", ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}

  include OverExtensions

  before_action :set_activation
  rescue_from Brain::Error::Usage, with: :show_again

  def new
    set_list
    @steps, @permissions, @asked_doors, @restored_doors = @activation.steps, @activation.permissions, @activation.asked_doors, @activation.restored_doors
    @waiting = @activation.waiting
    @refusal = @activation.refusal
  end

  def create
    accepted = accepted_words
    restored, displaced, left, asked = @activation.restored_doors, @activation.turning_off, @activation.waiting.size, @activation.asked_doors
    turned_on = telling_of_a_limit { @activation.turn_on(**shown, **agent_provenance) }
    summary = summary_of(turned_on, restored, ReviewQueue.new.items_of(turned_on).size, displaced:, left:, accepted:, unseen: unseen_words(turned_on, asked))

    respond_to do |format|
      format.html { redirect_to return_path, status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { turned_on: }, summary: } }
    end
  rescue Brain::Error => refusal
    respond_to do |format|
      format.html { redirect_to return_path, status: :see_other, alert: refusal.message }
      format.json { render json: { ok: false, error: refusal.to_h }, status: refusal.status }
    end
  end

  private
    # A page opened before an update of Brain may send what this version does not read: he sees the dialog as it is now.
    def show_again(error)
      return render_error(error) if request.format.json?

      redirect_to new_settings_extension_activation_path(params[:extension_name], return_to: url_from(params[:return_to])), status: :see_other,
        alert: t("configurations.extensions.activations.create.stale")
    end

    def set_activation
      @activation = Extension::Activation.new(params[:extension_name])
      @return_path = return_path
    end

    # What the dialog showed him and he sent back with his press: the doors he ticked, the skills and what the packages read.
    def shown
      answer = Current.presence == "owner" ? request.request_parameters[Gateable::KEY] : nil
      answer = {} unless answer.is_a?(Hash)
      consent, skills, reads = answer.values_at("consent", "skills", "reads").map { Array(it).grep(String) }

      { consent: consent.compact_blank, skills:, reads: (reads if answer.key?("reads")) }
    end

    # What an agent's switch leaves waiting for him, as it answers for no dialog: the doors, and what a package reads.
    def unseen_words(turned_on, asked)
      return [] if Current.presence == "owner"

      reading = Extension.where(name: turned_on).select { it.reads_to_accept.any? }.map { @activation.title_of(it.name) }
      [ (t("configurations.extensions.activations.create.doors_wait", doors: asked.map(&:title).to_sentence, count: asked.size) if turned_on.any? && asked.any?),
        (t("configurations.extensions.activations.create.reads_wait", titles: reading.to_sentence, count: reading.size) if reading.any?) ].compact
    end

    # Back where the owner turned it on: the list, or the page that said its area was off (O-05).
    def return_path
      url_from(params[:return_to]).presence || settings_extensions_path
    end

    # What his press accepts of one that is on already; nil when it asked for nothing.
    def accepted_words
      if @activation.reads_to_accept.any? && shown[:reads] then t("configurations.extensions.activations.create.reads_accepted", title: @activation.title)
      elsif @activation.changed.any? then t("configurations.extensions.activations.create.accepted", title: @activation.title)
      end
    end

    def summary_of(turned_on, restored, back, displaced:, left:, accepted:, unseen:)
      if turned_on.any?
        titles = turned_on.map { @activation.title_of(it) }
        parts = [ turned_on.many? ? t("configurations.extensions.activations.create.chain", titles: titles.join(" → ")) : t("configurations.extensions.activations.create.one", title: titles.first) ]
        parts << t("configurations.extensions.activations.create.turned_off", titles: displaced.map { @activation.title_of(it) }.to_sentence, count: displaced.size) if displaced.any?
        parts << t("configurations.extensions.activations.create.left", count: left) if left.positive?
        parts << t("configurations.extensions.activations.create.restored", doors: restored.map(&:title).to_sentence, count: restored.size) if restored.any?
        parts << t("configurations.extensions.activations.create.back", count: back) if back.positive?
        parts << t("configurations.extensions.activations.create.memory") if Memory::SetupJobs.applying_missed?(turned_on)
        [ *parts, *unseen ].join(" · ")
      elsif accepted
        accepted
      else
        t("configurations.extensions.activations.create.already_on", title: @activation.title)
      end
    end
end
