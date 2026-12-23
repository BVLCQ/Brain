# Marks an original processed once its artifact is written (spec/07 §2 step 6, `brain_inbox.archive`; Brain 2's
# `raw archive`): it leaves the inbox. It cannot be marked processed without an artifact; the way out without one is
# `inbox.discard`, with a reason. The file stays where it was stored at capture, so nothing moves on disk.
class Documents::ProcessingsController < ApplicationController
  include JsonOnly

  command "inbox.archive", on: :create, kind: :fact, owner_word: :guarded, inverse: "events.undo", ui: false,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}

  def create
    @original = Original.find_by!(code: Codes.parse(params[:document_id]))
    @original.process(prov: params[:prov].presence, source: params[:source].presence)

    render "documents/status", layout: "command", locals: { summary: t("documents.pipeline.archived", code: @original.code) }
  end
end
