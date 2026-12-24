# Marcar como visto (P3-12b, P2-09's "Novos, ainda não vistos"): the owner's mark that he has looked at an original,
# one from the reader (`s`) or all the news at once from Documentos (`t`). The mark is an event, never a column (C-06),
# so Desfazer in the toast brings every one back. A fact, so anyone present may record it, and it takes nothing of the
# owner's back.
class Documents::SeensController < ApplicationController
  command "inbox.seen", on: :create, kind: :fact,
    owner_word: "the mark only says he looked, and its undo restores the mark alone; no decision of his is taken back",
    inverse: "events.undo", ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}

  command "inbox.seen_all", on: :create_all, kind: :fact,
    owner_word: "the same mark of having looked, on all the news at once; no decision of his is taken back",
    inverse: "events.undo", ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}

  before_action :set_original, only: :create

  def create
    @original.see(**provenance)
    answer t("documents.seens.seen", code: @original.code), back: document_path(@original.code)
  end

  # One event per original (D-08's batch rule). Above what one undo takes together, the receipt says so and each mark
  # comes back alone (ADR-0003: no promise of a together-undo that the toast does not offer).
  def create_all
    news = Original.unseen.order(:id).to_a
    news.each { it.see(**provenance) }

    answer seen_all_line(news.size), back: documents_path, view: "documents/seen_all", codes: news.map(&:code)
  end

  private
    def seen_all_line(count)
      if count > Event::Undoable::TOGETHER_MAX + 1
        t("documents.seens.seen_all_many", count:)
      else
        t("documents.seens.seen_all", count:)
      end
    end

    def set_original
      @original = Original.find_by!(code: Codes.parse(params[:document_id]))
    end

    def answer(summary, back:, view: "documents/status", **locals)
      respond_to do |format|
        format.html { redirect_back_or_to back, status: :see_other, notice: summary }
        format.json { render view, layout: "command", locals: { summary:, **locals } }
      end
    end

    # The owner's own page never states a provenance (a browser cannot assert it); an agent's comes with its call.
    def provenance
      Current.presence == "owner" ? {} : params.permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end
end
