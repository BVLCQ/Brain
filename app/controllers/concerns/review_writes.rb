# What Revisão's writes share (P3-08, spec/04 §5): the owner acts where the item is (Revisão, a proposal's or a
# question's page, Início's Precisa de você) and comes back there, with a toast that says what happened; an agent gets
# the command's envelope. A refusal on the page is a toast too, in the owner's words (L-07: never an error page, never
# the internal name of the act it would have recorded), as Desfazer's are (Events::UndosController).
module ReviewWrites
  extend ActiveSupport::Concern

  included do
    rescue_from Brain::Error, ActiveRecord::RecordInvalid, with: :refuse_on_page
    # A permission's answer reads and writes the agent's rules file, which may not let it.
    rescue_from(Harness::Refused) { refuse_on_page(Brain::Error::Validation.new(Harness::Kinds.message_for(it))) }
  end

  private
    def respond_with_review(summary, data)
      respond_to do |format|
        format.html { redirect_to back_where_he_acted, status: :see_other, notice: summary }
        format.json { render json: { ok: true, data:, summary: } }
      end
    end

    # The JSON face keeps F-06's shape (Commandable); the owner's page goes back where he was, with the reason.
    def refuse_on_page(error)
      if request.format.json?
        error.is_a?(Brain::Error) ? render_error(error) : render_record_invalid(error)
      else
        redirect_to back_where_he_acted, status: :see_other, alert: owner_line(error)
      end
    end

    # The page he acted on, when it is one of Brain's; Revisão when it is not, or when it is this write's own address (the
    # gate's dialog on a page of its own, for a submit that was not Turbo's, posts back to where it was drawn).
    def back_where_he_acted
      back = url_from(request.referer)
      back && URI.parse(back).path != request.path ? back : reviews_path
    rescue URI::InvalidURIError
      reviews_path
    end

    def owner_line(error)
      owner_words(error.is_a?(ActiveRecord::RecordInvalid) ? error.record.errors.full_messages.to_sentence : error.message)
    end

    # A model's refusal starts with the act it would have recorded (`proposal_rejected: …`), which is no word of the
    # owner's.
    def owner_words(message)
      message.to_s.sub(/\A[a-z_.]+: /, "")
    end

    def provenance
      params.permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end
end
