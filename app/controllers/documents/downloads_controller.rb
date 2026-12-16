# Baixar (P-05, ADR-0006 §6): a copy of the original's file, always as an attachment of no type the browser would run or
# render (a web page, an SVG or a script stays a file), so the original itself is never touched and nothing in it runs.
# The file is read through its storage service a chunk at a time, so a long recording is never held in memory.
class Documents::DownloadsController < ApplicationController
  require_owner

  def show
    original = Original.find_by_code!(params[:document_id])

    if Original::InFolder.new(original).missing?
      redirect_to document_path(original), status: :see_other, alert: t("originals.in_folder.missing", code: original.code)
    else
      send_file_headers! type: "application/octet-stream", disposition: "attachment", filename: original.file.filename.to_s
      response.headers["Content-Length"] = original.file.byte_size.to_s
      self.response_body = Enumerator.new { |chunks| original.file.download { chunks << it } }
    end
  end
end
