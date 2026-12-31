# The owner's form over a command (E-15, L-06, U11): the dialog the server draws from the command's declared params
# (Form::Definition), the same params an agent sends to the JSON face. A controller that includes it answers the form's
# own pages (`new`, `edit`), and when a save is refused puts the form back over its page, with what the owner typed and
# the refusal beside the field it names (`show_form`), never losing a word of it.
#
#   def new = show_form(form_for(:create, url: tasks_path))
#
# The page behind the dialog is the controller's own (`render_page`), so a refusal and a direct visit to `/tarefas/nova`
# read the same.
module Formable
  extend ActiveSupport::Concern

  included do
    rescue_from Brain::Error, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound, with: :refuse_command
  end

  private
    # The definition of the command an action is, on the controller's own url.
    def form_for(action, url:, method: :post, values: {}, **options)
      Form::Definition.new(self.class.command_declarations.fetch(action.to_s), url:, method:, values:, **options)
    end

    # The form over the page it opens from (`render_page` is the controller's: it sets what the page needs and renders it). Params that the
    # command refuses are judged before the page has its frame, and the page keeps its menu all the same.
    def show_form(form, status: :ok)
      @shell ||= set_shell if framed?
      @form = form
      render_page(status)
    end

    # What the browser sent for the command's fields, as the owner typed it: the declared params only, so nothing else
    # reaches the model, text as text and a list as a list.
    def submitted(action)
      declaration = self.class.command_declarations.fetch(action.to_s)
      permitted = declaration.params.flat_map { |name, spec| spec[:type] == :strings ? [ name, { name => [] } ] : [ name ] }
      sent = params.fetch(declaration.scope, {}).permit(*permitted).to_h.with_indifferent_access

      sent.to_h do |name, value|
        list = declaration.params.dig(name, :input) == :list && value.is_a?(String)
        [ name, list ? value.split(",").map(&:strip).compact_blank : (value.is_a?(Array) ? value.compact_blank : value) ]
      end.with_indifferent_access
    end

    # What an agent says about where a fact came from: the owner's own pages never say it (a browser cannot assert it).
    def provenance
      Current.presence == "owner" ? {} : { prov: params.dig(declared_command.scope, :prov).presence, source: params.dig(declared_command.scope, :source).presence }.compact
    end

    # What the owner's form shows for a refusal; anything else is what the command layer says (Commandable).
    # `refused_form` loads the record its form is about: the params are judged before a controller's own callbacks.
    def refuse_command(error)
      return render_not_found(error) if error.is_a?(ActiveRecord::RecordNotFound) && !form_post?

      error = Brain::Error::Validation.new(error.record.errors.full_messages.to_sentence, field: error.record.errors.attribute_names.first.to_s) if error.is_a?(ActiveRecord::RecordInvalid)
      error = Brain::Error::NotFound.new(I18n.t("forms.errors.record_not_found")) if error.is_a?(ActiveRecord::RecordNotFound)

      if form_post? && respond_to?(:refused_form, true)
        show_form(refused_form(error), status: :unprocessable_entity)
      else
        render_error(bearer_presented? || (nested_command? && Current.presence != "owner") ? error : in_owner_words(error))
      end
    end

    # The owner's own page asks in JSON too (the combobox's "nova pessoa"): he reads what went wrong, never the name of the
    # event it would have recorded. An agent's token keeps the whole message, and so does a fact an agent's call runs.
    def in_owner_words(error)
      error.is_a?(Brain::Error) ? error.class.new(Form::Definition.owner_words(error.message), **error.details) : error
    end
end
