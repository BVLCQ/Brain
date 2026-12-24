# Takes an original out of the inbox without an artifact (spec/07 §2 step 6, `brain_inbox.discard`): a duplicate, noise,
# a pull with nothing in it. It always says why: the `reason` gate asks it on the owner's page (its dialog, L-07), and
# every token's face in the body (blank is refused on both faces, Gate#require_reason and the model's own check). The
# original and its file stay; Devolver à caixa de entrada — the undo in the toast — returns it, and #70 keeps an agent
# alone from that undo when the discard was the owner's.
class Documents::DiscardsController < ApplicationController
  command "inbox.discard", on: :create, kind: :fact, gate: :reason, owner_word: :guarded, inverse: "events.undo", ui: true,
    params: { reason: { type: :string, max: 1_000 } }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { reason: "manual repetido: o mesmo do forno antigo" }

  before_action :set_original
  rescue_from Brain::Error, ActiveRecord::RecordInvalid, with: :refuse_on_page

  def create
    @original.discard(reason: params[:reason].to_s.presence, **provenance)

    respond_to do |format|
      format.html { redirect_back_or_to document_path(@original.code), status: :see_other,
        notice: t("documents.pipeline.discarded", code: @original.code) }
      format.json { render "documents/status", layout: "command",
        locals: { summary: t("documents.pipeline.discarded", code: @original.code) } }
    end
  end

  private
    def set_original
      @original = Original.find_by!(code: Codes.parse(params[:document_id]))
    end

    # The toast's Desfazer takes back the discard alone, which is the change this request made: what came back is the
    # original, and the record of his yes stays as it is, never read back as "aprovou uma aprovação".
    def undo_event_ids
      [ Current.recorded_event_ids.first ].compact
    end

    # The dialog shows the one line of what is discarded: the original's code and its title, its file staying in Brain.
    def gate_preview
      [ Gate::Line.say("documents.discards.create.preview", code: Gate::Line.id(@original.code),
        title: (@original.artifact&.title || @original.file.filename.to_s)) ]
    end

    # The model's word, in the toast of the page he came from (L-07, pitfall 9); an agent gets F-06's shape.
    def refuse_on_page(error)
      if error.is_a?(ActiveRecord::RecordInvalid)
        error = Brain::Error::Validation.new(error.record.errors.full_messages.to_sentence,
          field: error.record.errors.attribute_names.first.to_s)
      end

      if request.format.json?
        render_error error
      else
        redirect_back_or_to document_path(@original&.code || params[:document_id]), status: :see_other,
          alert: Form::Definition.owner_words(error.message)
      end
    end

    # The owner's own page never states a provenance (a browser cannot assert it); an agent's comes with its call.
    def provenance
      Current.presence == "owner" ? {} : params.permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end
end
