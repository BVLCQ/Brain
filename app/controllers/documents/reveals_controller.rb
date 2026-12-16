# "Mostrar na pasta" (O-08): the original's file shown in its folder, inert, and the owner sent back to where he clicked.
# A file that is gone, or one that runs, is refused in words (Original::InFolder).
class Documents::RevealsController < ApplicationController
  require_owner

  def create
    original = Original.find_by_code!(params[:document_id])
    Original::InFolder.new(original).reveal

    redirect_back_or_to document_path(original), status: :see_other, notice: t("documents.reveal.shown", code: original.code)
  rescue Brain::Error::Validation => refusal
    redirect_back_or_to document_path(original), status: :see_other, alert: refusal.message
  end
end
