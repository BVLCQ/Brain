# What the drop zone's two commands and the files of his browser share (E-16, P3-12c, P3-12d; Documents::CapturesController,
# MovesController and UploadsController): the owner's
# page goes back to Documentos with one line in the toast and the whole report kept on the server (Original::Drop::Report),
# the JSON face answers the same lists, capped with their counts, and a refusal reaches the owner in his words.
module DropAnswers
  extend ActiveSupport::Concern

  PARAMS = { paths: { type: :strings, max_items: 50, max: 1_000, required: true } }.merge(Brain::Commands::Declaration::PROVENANCE).freeze

  included do
    rescue_from Brain::Error, ActiveRecord::RecordInvalid, with: :refuse_on_page
  end

  private
    def paths = params.dig(:document, :paths)

    def answer_drop(summary)
      respond_to do |format|
        format.html do
          flash[:drop_report] = Original::Drop::Report.keep(capped_lists) if @drop.lists.any?
          redirect_to documents_path, status: :see_other, notice: summary
        end
        format.json do
          @summary, @lists = summary, capped_lists
          render "documents/drop", layout: "command"
        end
      end
    end

    def capped_lists
      @drop.lists.transform_values { |items| { "count" => items.size, "items" => items.first(Original::Drop::LISTED) } }
    end

    def nothing_brought
      if @drop.restored.any? then t("documents.drop.restored", count: @drop.restored.size)
      elsif @drop.duplicates.any? then t("documents.drop.only_duplicates", count: @drop.duplicates.size)
      elsif @drop.discarded.any? then t("documents.drop.only_discarded", count: @drop.discarded.size)
      else t(@drop.lists.any? ? "documents.drop.nothing_but" : "documents.drop.nothing")
      end
    end

    # The model's word, in the toast of the page he came from (L-07, pitfall 9); an agent gets F-06's shape.
    def refuse_on_page(error)
      if error.is_a?(ActiveRecord::RecordInvalid)
        error = Brain::Error::Validation.new(error.record.errors.full_messages.to_sentence, field: error.record.errors.attribute_names.first.to_s)
      end

      if request.format.json?
        render_error error
      else
        redirect_to documents_path, status: :see_other, alert: error.message.sub(/\A#{Regexp.union([ declared_command&.name, "original_captured" ].compact)}: /, "")
      end
    end

    # The owner's page never states a provenance (a browser cannot assert it); an agent's comes with its call.
    def provenance
      Current.presence == "owner" ? {} : params.fetch(:document, {}).permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end
end
