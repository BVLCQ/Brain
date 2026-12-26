# Continuar on Sobre você, which keeps what he wrote and the documents he gave (Setup::Answers) and goes on; and Pedir a
# proposta (`p`), the same form with `ask`, which keeps them too, asks the agent (Setup::Draft) and stays. No command: an
# agent's ways in are `inbox.note` and `inbox.capture`, and only the owner in person asks for a draft.
class Setup::AnswersController < Setup::BaseController
  include RefusedOnPage

  def create
    @setup = Setup.new
    step = @setup.find("sobre")
    answers = Setup::Answers.new(**answers_params)

    if !answers.save
      load_step step, form: answers
      render "setup/steps/show", status: :unprocessable_entity
    elsif params[:ask]
      Setup::Draft.start_now
      redirect_to step.path, status: :see_other, notice: t("setup.answers.create.asked")
    else
      redirect_to onward_path(step), status: :see_other, notice: told(answers)
    end
  end

  private
    # What the save did, and nothing it did not.
    def told(answers)
      took_in = t(answers.captured? ? "setup.answers.create.kept" : "setup.answers.create.known") if answers.sent.any?
      [ took_in, *answers.closed.map { t("setup.answers.create.closed", code: it.code) } ].compact.join(" ").presence
    end

    # A file field sends an empty text beside its files.
    def answers_params
      given = params.expect(answers: [ *Setup::Answers::QUESTIONS, files: [] ]).to_h.symbolize_keys
      given.merge(files: Array(given[:files]).grep(ActionDispatch::Http::UploadedFile))
    end
end
