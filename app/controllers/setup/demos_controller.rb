# Ver a demo (P-17, spec/08 §4): Continuar opens one, the card follows it by its JSON, and "Fechar e apagar" ends it, here or in the
# demo itself. The owner's acts, in person, and no command: each starts or ends a program on his computer (Demo).
class Setup::DemosController < Setup::BaseController
  include RefusedOnPage

  def show
    respond_to do |format|
      format.html { redirect_to card_path, status: :see_other }
      format.json do
        demo = Demo.current
        render json: { ok: true, data: { signature: helpers.demo_signature(demo&.state, demo&.step) } }
      end
    end
  end

  def create
    Demo.open
    redirect_to card_path, status: :see_other, notice: t("setup.demos.create.done")
  end

  # In the demo there is no page to go back to, so it answers its last one: its server ends the answers it began before it stops.
  def destroy
    demo = Demo.current
    demo&.close

    if Demo.inside? && demo
      render :closed, layout: "public", formats: :html
    else
      redirect_to card_path, status: :see_other
    end
  end

  private
    def card_path = setup_step_path("inicio")
end
