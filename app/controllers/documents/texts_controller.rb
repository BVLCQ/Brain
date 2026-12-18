# An original's text for the agent, in slices (spec/07 §2, `brain_inbox.extract_text`; Brain 2 2.66.0): `offset` and
# `limit` count characters, and the answer says the total and where the next slice starts, so the agent reads to the end
# whatever the text's shape, one very long line included. Any original, in the inbox or not. With no text, the answer
# says why and what to do instead (look at the image, transcribe the audio or video, N-11), never an error.
class Documents::TextsController < ApplicationController
  # The JSON face's alone: the owner reads an original's text on the reader's Original tab.
  include JsonOnly

  command "inbox.extract_text", on: :show, kind: :read, ui: false,
    params: { offset: { type: :integer, min: 0, max: Original::Text::MAX_OFFSET }, limit: { type: :integer, min: 1, max: Original::Text::MAX_LIMIT } },
    example: { offset: 0, limit: 5_000 }

  def show
    @original = Original.includes(file_attachment: :blob).find_by!(code: Codes.parse(params[:document_id]))
    @text = Original::Text.new(@original)
    @slice = @text.slice(offset: params[:offset] || 0, limit: params[:limit] || Original::Text::DEFAULT_LIMIT)
  end
end
