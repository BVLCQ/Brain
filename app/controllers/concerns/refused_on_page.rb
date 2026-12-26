# A settings switch or button that has no form of its own (Aplicar, Descartar, a number key, a pasted key): when the
# model refuses it, the owner's page answers with the refusal in his words in a toast, back where he acted, never an
# error page or an event's name (pitfall 9, L-07). The JSON face keeps F-06's shape, the action named in it.
module RefusedOnPage
  extend ActiveSupport::Concern

  included do
    rescue_from Brain::Error, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound, with: :refuse_on_page
  end

  private
    def refuse_on_page(error)
      if request.format.json?
        case error
        when ActiveRecord::RecordNotFound then render_not_found(error)
        when ActiveRecord::RecordInvalid then render_record_invalid(error)
        else render_error(error)
        end
      else
        message = error.is_a?(ActiveRecord::RecordNotFound) ? t("forms.errors.record_not_found") : error.message
        redirect_back_or_to Setup::Step.address(params[:return_to]) || settings_path, status: :see_other, alert: Form::Definition.owner_words(message)
      end
    end
end
