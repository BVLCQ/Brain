# The pipeline's inbox (spec/07 §2 step 1, `brain_inbox.list`): the originals in the inbox, the oldest first, as the agent
# processes them. Each says its kind, when it arrived, its file and snapshot key, and whether it has text to read
# (`inbox.extract_text` reads it in slices) or what to do instead: look at the image, transcribe the audio or video (N-11).
# One whose artifact is written but was never marked processed stays in the list with `to_archive`, so a run cut short
# finishes it rather than leaving it in the inbox unseen (ADR-0018 item 6). The text itself is not in the list: one long
# transcript would make it as long as the transcript, which is the shape Brain 2 2.66.0 broke on. The owner's inbox is
# Documentos' Caixa tab.
class Documents::InboxesController < ApplicationController
  # The JSON face's alone: the owner reads the inbox on Documentos.
  include JsonOnly

  DEFAULT_LIMIT = 50
  MAX_LIMIT = 200

  ARTIFACT_SQL = "EXISTS (SELECT 1 FROM artifacts WHERE artifacts.original_id = originals.id)".freeze

  command "inbox.list", on: :show, kind: :read, ui: false,
    params: { limit: { type: :integer, min: 1, max: MAX_LIMIT } },
    example: { limit: 20 }

  def show
    @total = Original.inbox.count
    @to_archive = Original.inbox.where.associated(:artifact).count
    @originals = Original.inbox.order(:captured_at, :id).limit(params[:limit] || DEFAULT_LIMIT)
      .select(*Original.column_names.excluding("extracted_text").map { "originals.#{it}" },
        "#{Original::Text::EXTRACTED_SQL} AS text_extracted", "#{ARTIFACT_SQL} AS artifact_written")
      .includes(file_attachment: :blob)
  end
end
