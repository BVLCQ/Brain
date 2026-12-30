# The one door of the commands extensions register (spec/11 §3, P3-02). It declares nothing itself: the command a request
# names is the registry's, built as a Declaration like a Core command's, so Commandable checks the token's scope, the
# voice (Autonomy::Policy) and the params against the schema exactly as it does for a controller's own. There is no second
# path. While the extension is off the command is no command (O-05): `not_found`, before anything is read.
#
# A command with a control on the owner's page (`ui: true`) answers that page here too (P3-11a, ADR-0002's amendment):
# `GET` at its address draws its form from its declaration over the extension's page, and the form's post goes through
# the same checks and the command's gate (Gateable), then lands on the record's page with the extension's toast. The
# page under the dialog is the record's when the params name a `code` the extension's page holds, else the extension's
# first page, so a direct visit, a refused post and the gate's dialog read the same; a form a package has on its own page
# comes back refused over that page as he had it.
class ExtensionCommandsController < ApplicationController
  include ExtensionAnswers

  allow_agent_access only: :call

  # A phone calls the command, and opens its form, when the command says so and its extension is on.
  def self.open_to_a_phone?(action, verb:, params:)
    address = "/#{params[:path]}"
    command = action == "form" ? ExtensionCommand.all.find { it.form? && it.path == address } : ExtensionCommand.find(verb, address)
    command.present? && command.on? && command.declaration.phone?
  end

  def call
    respond_to do |format|
      format.json do
        @data = served.call(@checked_params.deep_dup)
        @summary = served.declaration.summary
        render layout: "command"
      end
      format.html do
        @data = served.call(@checked_params.deep_dup)
        redirect_to landing_path, status: :see_other, notice: done_line
      end
    end
  end

  # The form of a command the owner's page has a control for, over the extension's page.
  def form
    raise ActiveRecord::RecordNotFound, "no form at #{request.path}" unless served&.on? && served.form?

    form = form_definition
    @unanswered ? redirect_to(page_path, status: :see_other, alert: helpers.unanswered_line(@unanswered)) : show_form(form)
  end

  private
    # The command the request names: the one at its verb (the JSON face, a form's post), else the write whose form a GET
    # at the address opens.
    def served
      @served ||= ExtensionCommand.find(request.request_method, "/#{request.path_parameters[:path]}") ||
        ExtensionCommand.all.find { it.form? && it.path == "/#{request.path_parameters[:path]}" }
    end

    # Only the command's call is a command (Commandable's checks, the gate): the form's GET is a page, the owner's alone.
    def declared_command
      served.declaration if action_name == "call" && served
    end

    # The extension that is off has no command to authorize: it is not found, whoever asks (the token's scope tells
    # nothing about a command that is not there).
    def authorize_command
      raise ActiveRecord::RecordNotFound, "no command at #{request.path}" unless served&.on?
      # The page's face lands on the extension's page after the act: with none, it is refused before anything is written.
      raise ActionController::UnknownFormat if form_post? && served.first_page.nil?

      super
    end

    # An extension names its own params, and what is written in them may be the owner's text, so the log has none of their
    # values, whatever they are called (config/initializers/filter_parameter_logging.rb knows the Core's names alone).
    def process_action(*)
      request.set_header("action_dispatch.parameter_filter", [ /./ ])
      super
    end

    # An act made on a package's page leaves him where he pressed: on the board, where the card moved, or on the page of the list, with what
    # he had open. Any other, one made in a form's dialog and a reading of Brain's, which he asked for to read it, land on the record.
    def landing_path = (pressed_at unless served.of_package&.act == "generate") || served.landing_path(@data)

    # The page of the package he acted on, as he had it.
    def pressed_at
      from = URI(request.referer) if served.of_package && url_from(request.referer)
      page = ExtensionPage.find(from.path) if from
      from.request_uri if page&.extension == served.extension && (page.id.nil? || Brain::Extensions.code(page.id))
    end

    # A field of a package he emptied, which no text says, is one the command clears.
    def as_typed(declaration, given)
      emptied = given.select { |_, value| value.blank? }.keys & declaration.params.keys
      served.edits? && served.of_package && emptied.any? ? super.except(*emptied).merge("clear" => emptied) : super
    end

    # The toast after the act: the extension's own line for it (the one for an edit that changed nothing when the
    # handler says so), else the command's summary.
    def done_line
      done = I18n.t("forms.#{served.name}.done", code: @data["code"], default: served.declaration.summary)

      @data["changed"] == [] ? I18n.t("forms.#{served.name}.unchanged", code: @data["code"], default: done) : done
    end

    # The owner's page answers a refusal as the same form back over its page (422), with what he typed and the refusal
    # beside its field, in his words (Formable's way, pitfall 9). A press of a package's page, or of a door's with no gate, has no form to come back with (a move
    # that another tab made first), so it takes him back where he pressed, as Tarefas does; anything else is the command layer's answer.
    def render_error(error)
      if form_post? && served.form?
        show_form(form_definition(values: typed, error:), status: :unprocessable_entity)
      elsif form_post? && (served.of_package || served.press?)
        redirect_back_or_to page_path, status: :see_other, alert: Form::Definition.owner_words(error.message)
      else
        super
      end
    end

    # The record he pressed went away while its page was open; or the extension was turned off while a page of the Core's had its button
    # (Extension::PageActs), which he goes back to by what the button asked, and never by an address the request gives.
    def render_not_found(exception)
      if form_post? && served&.on? && served.of_package
        redirect_to served.first_page.attributes[:path], status: :see_other, alert: t("extension_records.record_gone")
      elsif (page = page_with_the_button)
        redirect_to page, status: :see_other, alert: t("extension_pages.page_acts.turned_off", extension: Brain::Extensions.registry.shown_title(served.extension))
      else
        super
      end
    end

    def page_with_the_button
      Extension::PageActs.address_of(served.of_package, typed) if form_post? && served && !served.on? && served.of_package&.act == "generate"
    end

    def show_form(form, status: :ok)
      @form = form
      render_under(status:)
    end

    # The command's form on its own address: an edit opens with the record's values (the handler answers them) and sends
    # only what changed (U11); a refused one comes back with what the owner typed, over the record's own in an edit, since what
    # he did not touch was not sent. When the record's values were refused, it has what he typed alone, and says so.
    def form_definition(values: nil, error: nil)
      edit = served.edits?
      # A form that is not an edit opens with the code the request names, so its record-aware choices (the mover's
      # stages, P3-11b) follow the record; an edit opens with the record's values, the code included.
      originals = edit ? answer_of(served.extension) { served.form_values(params) }.to_h : { "code" => record_code }.compact
      values = values ? (edit ? originals.merge(values) : values) : originals

      Form::Definition.new(served.declaration, url: served.path, method: served.verb.to_sym, back: page_path, values:, originals: (originals if edit), changed_only: edit,
        title_values: { code: record_code }, now: page_path, only_typed: (only_typed_line if edit && @unanswered))
        .then { error ? it.refused(error, values:) : it }
    end

    def only_typed_line = t("extension_pages.only_typed", title: Brain::Extensions.registry.shown_title(@unanswered))

    # What the browser posted, as text, the browser's own keys left out.
    def typed
      request.request_parameters.except(*Commandable::FORM_KEYS).to_h.stringify_keys
    end

    # A gated command whose class works out what it will write (a promotion, #60) shows that and binds that, from the one
    # plan: anything it would write, or rests on, that changed after the dialog opened refuses the ticket, and nothing else
    # does. Gateable asks for the payload inside the transaction the act runs in, so nothing changes between the two. What
    # cannot leave now is refused here, before he is asked for a yes.
    def gate_plan
      served.plan(@checked_params)&.tap { raise Brain::Error::Validation.new(it.trouble, field: "door") if it.trouble }
    end

    # Where a door's plan says it goes, and what he has to know before he says yes.
    def gate_destination = planned.try(:destination) || super
    def gate_warning = planned.try(:warning)

    # The page under the form: the record's when the params name a code, else the one he sent the form of a package from, with what he had
    # open, else the extension's first page.
    def page_path
      @page_path ||= served.first_page&.attributes&.fetch(:path).then do |root|
        record_code ? "#{root}/#{record_code}" : (pressed_at if form_post?) || root if root
      end
    end

    # The code the request names, from the one source its face reads (pitfall 1): a GET's query, else the body.
    def record_code
      code = (request.get? ? request.query_parameters : request.request_parameters)[:code].presence
      Brain::Extensions.code(code) || code if code
    end

    # Renders the extension's page as ExtensionPagesController shows it: the Core's header and the extension's template
    # with what its `with` answers; the layout then draws the form's dialog (or the gate's) over it.
    def render_under(status:)
      path, query = record_code ? page_path : page_path&.split("?", 2)
      @page = ExtensionPage.find(path)
      raise ActiveRecord::RecordNotFound, "no page at #{page_path}" unless @page&.extension == served.extension

      @model = answer_of_page(@page, @asked = Rack::Utils.parse_query(query))
      render "extension_pages/show", status:
    end
end
