# "Ler de novo": the owner asks for a PDF that broke the reader to be read once more (ADR-0026), and is told how it went. It is
# his in person, and no command: nothing else reads again a file that already cost the whole of a limit.
class Documents::RereadingsController < ApplicationController
  def create
    original = Original.find_by_code!(params[:document_id])
    text = Original::Text.new(original)
    # A page from before the agent transcribed it still offers it: the agent's words stand, and nothing is read.
    return redirect_to_document(original, notice: t("documents.reread.transcribed", code: original.code)) if text.transcribed?

    text.read_again
    redirect_to_document(original, **outcome(original, text.missing_reason))
  end

  private
    def redirect_to_document(original, **flash)
      redirect_to document_path(original, aba: "original"), status: :see_other, **flash
    end

    # What is said: how it went, and never more than is known. A read that stopped for the computer says so, and the page keeps
    # the reason it had; one that the file caused says that, and the failed word covers whatever else.
    def outcome(original, reason)
      case reason
      when nil then { notice: t("documents.reread.read", code: original.code) }
      when :scanned then { notice: t("documents.reread.scanned", code: original.code) }
      when :pdf_busy, :pdf_slow, :pdf_stopped then { alert: t("documents.reread.#{reason}", code: original.code) }
      when :pdf_no_limit then { alert: t("originals.text.pdf_no_limit", code: original.code) }
      else { alert: t("documents.reread.failed", code: original.code) }
      end
    end
end
