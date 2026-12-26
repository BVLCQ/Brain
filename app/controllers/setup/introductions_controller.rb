# Continuar on Você e sua rotina: the owner says who he is, which creates his record the first time and corrects it after
# (Person.introduce). It is his in person and no command: who the owner is, no token may say.
class Setup::IntroductionsController < Setup::BaseController
  def create
    @setup = Setup.new
    introduction = Setup::Introduction.new(**introduction_params)

    if introduction.save
      redirect_to onward_path(@setup.find("voce")), status: :see_other, notice: t("setup.introductions.create.done", name: introduction.called)
    else
      load_step @setup.find("voce"), form: introduction
      render "setup/steps/show", status: :unprocessable_entity
    end
  end

  private
    def introduction_params
      params.expect(introduction: Setup::Introduction::FIELDS).to_h.symbolize_keys
    end
end
