# Continuar on Conectores e fontes: lists what he ticked (Setup::SourceChoices), all of it or none, closes the task a skip
# left, and goes on. With no extension that reads sources on there was nothing to list, so that task stays open. One Desfazer takes the whole press back. An agent lists a source, with his words, by
# `settings.source_add` and `settings.repository_add`.
class Setup::SourceChoicesController < Setup::BaseController
  def create
    choices = Setup::SourceChoices.new(given)
    saved = choices.save
    @setup = Setup.new
    step = @setup.find("conectores")

    if saved && @setup.settled?(step)
      closed = @setup.asks?(step) ? Setup::Skip.new(step).settle : []
      redirect_to onward_path(step), status: :see_other, notice: told(choices, closed)
    else
      load_step step, form: choices
      @missing = t("setup.source_choices.missing") if saved
      render "setup/steps/show", status: :unprocessable_entity
    end
  end

  private
    # Nothing at all while no extension that reads sources is on: the page has no field then.
    def given
      params.permit(source_choices: Setup::SourceChoices.fields)[:source_choices]
    end

    # What was listed, which of it nobody reads yet, and that no round reads what his agent does (Q-70).
    def told(choices, closed)
      sources = choices.added.grep(Source)
      waiting = sources.select(&:toolless?).map(&:key)
      [ (t("setup.source_choices.create.done", names: choices.added.map { it.is_a?(Source) ? it.key : it.name }.to_sentence, count: choices.added.size) if choices.added.any?),
        (t("setup.source_choices.create.waiting", names: waiting.to_sentence, count: waiting.size) if waiting.any?),
        (t("setup.connector.unattended") if sources.any?),
        *closed.map { t("setup.answers.create.closed", code: it.code) } ].compact.join(" ").presence
    end
end
