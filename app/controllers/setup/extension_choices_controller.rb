# Continuar on O que você quer usar: turns on what he ticked, with what it requires (Setup::ExtensionChoices), and goes on to
# the step that comes next with it on. What one press turned on, one Desfazer turns off.
class Setup::ExtensionChoicesController < Setup::BaseController
  def create
    choices = Setup::ExtensionChoices.new(params.expect(choices: { extensions: [] })[:extensions])
    saved = choices.save
    # Read after the change: an extension that came on may bring a step of its own.
    @setup = Setup.new
    step = @setup.find("extensoes")

    if saved
      redirect_to onward_path(step), status: :see_other, notice: told(choices)
    else
      load_step step, form: choices
      render "setup/steps/show", status: :unprocessable_entity
    end
  end

  private
    # What came on, and what came back with it: the doors he had opened, and what waited in Revisão.
    def told(choices)
      if choices.turned_on.any?
        restored, back = choices.restored_doors, ReviewQueue.new.items_of(choices.turned_on).size
        [ t("setup.extension_choices.create.done", count: choices.turned_on.size, titles: choices.turned_on.map { choices.title_of(it) }.to_sentence),
          (t("configurations.extensions.activations.create.restored", doors: restored.map(&:title).to_sentence, count: restored.size) if restored.any?),
          (t("configurations.extensions.activations.create.back", count: back) if back.positive?),
          (t("configurations.extensions.activations.create.memory") if Memory::SetupJobs.applying_missed?(choices.turned_on)) ].compact.join(" · ")
      end
    end
end
