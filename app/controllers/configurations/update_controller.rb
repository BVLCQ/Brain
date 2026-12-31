# Atualização e Novidades (B-08, B-15; the owner's pick B of `cfg-atualizacao`, "Versão em destaque"): the version
# installed and the one waiting, its two buttons, the live job's steps while one runs, and Novidades below. Its JSON face
# is what the page polls while a job runs, so the steps resolve in place whether or not Brain restarted in the middle.
class Configurations::UpdateController < Configurations::BaseController
  def show
    @job = Update::Outcome.settle
    @state = Update.state
    @available = @state.available
    @news = Update::News.versions(state: @state)
    @running = Update.job.running?
    @service_files = Update::ServiceFiles.notice(@available) if @available && Update::Apply.available? && !@running

    respond_to do |format|
      format.html
      format.json
    end
  end
end
