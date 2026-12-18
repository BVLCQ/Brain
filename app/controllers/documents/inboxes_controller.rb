# The pipeline's inbox (spec/07 §2 step 1, `brain_inbox.list`): the originals still without an artifact, the oldest first,
# as the agent processes them. Each says its kind, when it arrived, its file and snapshot key, and whether it has text to
# read (`inbox.extract_text` reads it in slices) or what to do instead: look at the image, transcribe the audio or video
# (N-11). The text itself is not in the list: one long transcript would make it as long as the transcript, which is the
# shape Brain 2 2.66.0 broke on. The owner's inbox is Documentos' Caixa tab.
class Documents::InboxesController < ApplicationController
  # The JSON face's alone: the owner reads the inbox on Documentos.
  include JsonOnly

  DEFAULT_LIMIT = 50
  MAX_LIMIT = 200

  command "inbox.list", on: :show, kind: :read, ui: false,
    params: { limit: { type: :integer, min: 1, max: MAX_LIMIT } },
    example: { limit: 20 }

  def show
    waiting = Original.awaiting_artifact

    @total = waiting.count
    @originals = waiting.order(:captured_at, :id).limit(params[:limit] || DEFAULT_LIMIT)
      .select(*Original.column_names.excluding("extracted_text").map { "originals.#{it}" }, "length(originals.extracted_text) AS text_characters")
      .includes(file_attachment: :blob)
  end
end
