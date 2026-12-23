# The drop zone's command (E-16, P3-12): the owner brings files or folders from this machine, copied, and each file stays
# where it is. An agent never points Brain at paths by itself: the drop is the owner's, in person or relayed with his words.
#
# The owner's page goes back to Documentos with one line in the toast and the whole report kept on the server
# (Original::Drop::Report); the JSON face answers the same lists, capped with their counts.
class Documents::CapturesController < ApplicationController
  command "inbox.capture", on: :create, kind: :owner_act, inverse: "events.undo", ui: true, scope: :document,
    params: { paths: { type: :strings, max_items: 50, max: 1_000, required: true } }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { paths: [ "/Users/voce/Documentos/contrato-da-reforma.pdf" ] }

  around_action :refuse_out_of_the_log
  rescue_from Brain::Error, ActiveRecord::RecordInvalid, with: :refuse

  def create
    @drop = Original.drop(paths: params.dig(:document, :paths), **provenance)
    @lists = capped_lists
    @summary = summary

    respond_to do |format|
      format.html do
        flash[:drop_report] = Original::Drop::Report.keep(@lists) if @lists.any?
        redirect_to documents_path, status: :see_other, notice: @summary
      end
      format.json
    end
  end

  private
    # A refusal names the path it refuses, and Rails writes the message of every error a `rescue_from` handles in the log,
    # so these are answered before one gets there. The command layer refuses before any action runs, a call's params or its
    # voice, and that is `rescue_from`'s.
    def refuse_out_of_the_log
      yield
    rescue Brain::Error, ActiveRecord::RecordInvalid => error
      refuse error
    end

    def summary
      if @drop.captured.any? then t("documents.drop.captured", count: @drop.captured.size)
      elsif @drop.restored.any? then t("documents.drop.restored", count: @drop.restored.size)
      elsif @drop.duplicates.any? then t("documents.drop.only_duplicates", count: @drop.duplicates.size)
      elsif @drop.discarded.any? then t("documents.drop.only_discarded", count: @drop.discarded.size)
      else t(@lists.any? ? "documents.drop.nothing_but" : "documents.drop.nothing")
      end
    end

    def capped_lists
      @drop.lists.transform_values { |items| { "count" => items.size, "items" => items.first(Original::Drop::LISTED) } }
    end

    # The model's word, in the toast of the page he came from (L-07, pitfall 9); an agent gets F-06's shape.
    def refuse(error)
      if error.is_a?(ActiveRecord::RecordInvalid)
        error = Brain::Error::Validation.new(error.record.errors.full_messages.to_sentence, field: error.record.errors.attribute_names.first.to_s)
      end

      if request.format.json?
        render_error error
      else
        redirect_to documents_path, status: :see_other, alert: error.message.sub(/\A(?:#{Regexp.escape(declared_command.name)}|original_captured): /, "")
      end
    end

    # The owner's page never states a provenance (a browser cannot assert it); an agent's comes with its call.
    def provenance
      Current.presence == "owner" ? {} : params.fetch(:document, {}).permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end
end
