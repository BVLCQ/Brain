# "Pedir ao agente agora" (P4-11b, spec/07 §2 with §5's limits; the owner's picks B of `documentos` and C of `leitor`):
# starts InboxDump, the restricted agent on the inbox, as a live job the caixa and the reader follow. The owner's, in
# person or relayed with his words; an agent alone is sent to his gate and an unattended run is refused, as the kind of
# the command says. Its undo is the job's cancel.
class Documents::DumpsController < ApplicationController
  include RefusedOnPage

  command "inbox.agent_run", on: :create, kind: :owner_act, ui: true, inverse: "events.undo", params: {}, example: {}

  def create
    @run = InboxDump.start_now
    unavailable = Harness::AgentStep.unavailable_reason

    respond_to do |format|
      notice = unavailable ? t("documents.dumps.create.no_agent", reason: unavailable) : t("documents.dumps.create.asked")

      format.html { redirect_to documents_path, status: :see_other, notice: }
      format.json { render :create, layout: "command", status: :created, locals: { summary: notice } }
    end
  end
end
