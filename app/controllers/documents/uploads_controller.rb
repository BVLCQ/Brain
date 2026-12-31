# The files he chooses in the system's window, or drops on the box (P3-12d, Q-151 B): always copies, for a browser never says
# where a file is. It is his in person and no command: an agent has `inbox.capture`, by the paths, with his words.
class Documents::UploadsController < ApplicationController
  include DropAnswers

  def create
    @drop = Original.receive(**sent)
    answer_drop @drop.captured.any? ? t("documents.drop.captured", count: @drop.captured.size) : nothing_brought
  end

  private
    # A file field with nothing chosen sends an empty text.
    def sent
      given = params.expect(document: [ files: [], modified: [] ])
      { files: Array(given[:files]).grep(ActionDispatch::Http::UploadedFile), modified: Array(given[:modified]) }
    end

    # When some did not come in, those that did are named beside them.
    def capped_lists
      came = @drop.captured.map { { "path" => it.source, "code" => it.original.code, "title" => it.original.file.filename.to_s } }
      came.any? ? super.merge("captured" => { "count" => came.size, "items" => came }) : super
    end
end
