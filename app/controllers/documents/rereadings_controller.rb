# "Ler de novo": the owner asks for a PDF that broke the reader to be read once more (ADR-0026), and is told how it went. It is
# his in person, and no command: nothing else reads again a file that already cost the whole of a limit.
class Documents::RereadingsController < ApplicationController
  def create
    original = Original.find_by_code!(params[:document_id])
    text = Original::Text.new(original).read_again

    redirect_to document_path(original, aba: "original"), status: :see_other, **outcome(original, text)
  end

  private
    def outcome(original, text)
      case text.missing_reason
      when nil then { notice: t("documents.reread.read", code: original.code) }
      when :scanned then { notice: t("documents.reread.scanned", code: original.code) }
      when :pdf_busy then { alert: t("documents.reread.busy") }
      else { alert: t("documents.reread.failed", code: original.code) }
      end
    end
end
