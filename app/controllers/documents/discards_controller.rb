# Takes an original out of the inbox without an artifact (spec/07 §2 step 6, `brain_inbox.discard`): a duplicate, noise, a
# pull with nothing in it. It always says why. The original and its file stay; returning it to the inbox is the undo.
class Documents::DiscardsController < ApplicationController
  include JsonOnly

  command "inbox.discard", on: :create, kind: :fact, owner_word: :guarded, inverse: "events.undo", ui: false,
    params: { reason: { type: :string, required: true, max: 1_000 } }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { reason: "manual repetido: o mesmo do forno antigo" }

  def create
    @original = Original.find_by!(code: Codes.parse(params[:document_id]))
    @original.discard(reason: params[:reason], prov: params[:prov].presence, source: params[:source].presence)

    render "documents/status", layout: "command", locals: { summary: t("documents.pipeline.discarded", code: @original.code) }
  end
end
