# The command layer's controller side (spec/03, ADR-0002): an action declares itself a command, and answers its JSON
# face in the one envelope, with the one error mapping.
#
#   command "probes.create", on: :create, kind: :fact, owner_word: "the example command of development and test, which holds nothing of his", irreversible: "…", params: { title: { type: :string, required: true } },
#     scope: :command_probe, example: { title: "Conferir o forno" }, ui: true
#
# A declared action is open to agents (a token on the JSON face), and before it reads anything the concern checks, in
# this order: the token's scope (`read` to read, `write` to change), the voice the request speaks with (Autonomy::Policy,
# the one place that rule lives; only the refusals nothing in the request could lift are raised here, the rest wait for
# the model's `track_event`), and the params against the declared JSON Schema. An undeclared action stays the owner's
# alone (Authentication).
#
# The voice comes from the token, never from input (L-02), with one exception that is the point of `relay`: a token with
# the `relay` scope may pass the owner's words as `quote`, and then speaks as the owner's relay (D-06, D-07). A `quote`
# from a token without that scope is dropped, so a write token cannot promote itself.
module Commandable
  extend ActiveSupport::Concern

  # Not params of any command, read before the schema sees the rest: the owner's words an agent relays, and the answer
  # the owner's session gives a command's gate (Gateable).
  RESERVED = %w[ quote gate ].freeze

  # What a form carries that is no param of any command: what the browser adds, and `return_to`, the step of the setup it
  # was sent from (Configurations::BaseController#back_to).
  FORM_KEYS = %w[ authenticity_token commit _method utf8 return_to ].freeze

  # The page of a refusal the HTML face has no form for, one of public/'s: F-06's own status where there is a page for it, and
  # the one of a refused change where there is none.
  REFUSAL_PAGES = Hash.new(422).merge("usage" => 400, "not_found" => 404).freeze

  included do
    class_attribute :command_declarations, instance_accessor: false, default: {}.freeze

    # A command run inside another's call (BrainMcp::InternalDispatch.nested) has no form and no cookie: the outer request
    # met the check for its own face.
    skip_forgery_protection if: :nested_command?

    around_action :answering_a_refusing_disk
    before_action :authorize_command, if: :command?
    around_action :preventing_writes_on_reads, if: :command?
    around_action :telling_of_a_limit, if: :command?

    helper_method :years_taken

    rescue_from Brain::Error, with: :render_error
    rescue_from ActiveRecord::RecordNotFound, with: :render_not_found
    rescue_from ActionController::ParameterMissing, with: :render_param_missing
    rescue_from ActiveRecord::RecordInvalid, with: :render_record_invalid
  end

  class_methods do
    # Declares the command an action is (see Brain::Commands::Declaration for the options), and opens the action to agents.
    def command(name, on:, **options)
      declaration = Brain::Commands::Declaration.build(name, controller_path:, action: on, **options)
      self.command_declarations = command_declarations.merge(on.to_s => declaration).freeze
      allow_agent_access only: on
    end
  end

  private
    # An agent's call is verified by its token, which a form's authenticity token cannot be (Rails runs this check
    # first). Only a declared action's JSON face takes it: any other write by a token meets the CSRF check (spec/01 §8).
    def verified_request?
      super || (command? && request.format.json? && bearer_token.present?)
    end

    # Rails wraps a flat JSON body under a key of its own, which the schema would judge as a second copy of the params;
    # a command wraps what it has judged itself, under its scope (check_params).
    def _wrapper_enabled?
      super && !command?
    end

    # A malformed JSON body fails while the params are read, before any callback can answer it. Every JSON answer, an
    # error's too, writes out the characters its reader cannot see, as the MCP tools and the CLI do (Brain::Invisible, #80).
    def process_action(*)
      super
      keep_refused_yeses
      response.body = Brain::Invisible.escape(response.body) if response.media_type == "application/json"
    rescue ActionDispatch::Http::Parameters::ParseError
      request.format.json? ? render_error(Brain::Error::Usage.new(I18n.t("brain.errors.json_malformed"))) : raise
    end

    # A full disk is an answer in words on both faces of every write, and here is the one place that gives it (apps/brain
    # #109). It tells him to repeat it only when nothing of it was recorded: a batch keeps what it had already done. What
    # fails after a commit never comes here (config/initializers/after_commit.rb).
    def answering_a_refusing_disk
      yield
    rescue Brain::DiskRefusal => error
      raise if query_only? || performed?

      Rails.error.report(error, handled: true)
      raise Brain::Error::DiskRefused.new(maybe_recorded: Brain::DiskRefusal.maybe_recorded?(error))
    end

    def declared_command
      self.class.command_declarations[action_name]
    end

    def command? = declared_command.present?

    def authorize_command
      declaration = declared_command
      refuse_unread_face declaration

      unless Current.presence == "owner"
        require_scope declaration
        Current.quote = relayed_quote if Current.scopes.to_a.include?("relay")
      end

      refuse_voice declaration if Current.from_a_phone?
      unless declaration.read?
        # The command's own refusal first: an agent sent to ask him for a yes to what no agent may do would ask for nothing.
        refuse_voice declaration
        Autonomy::Policy.authorize_voice(declaration.kind, action: declaration.name)
      end
      check_params declaration
      Autonomy::Policy.authorize_relay(declaration) unless declaration.read? || Current.presence == "owner"
      open_to_a_phone declaration if Current.from_a_phone?
    end

    # From here on the act is one a phone may do (Autonomy::Policy), if all that it brings is what one may give.
    def open_to_a_phone(declaration)
      if (field = @checked_params.keys.find { !declaration.phone_takes?(it) })
        raise Brain::Error::ForbiddenPresence.new(I18n.t("autonomy.refusals.phone"), field:)
      end

      Current.for_a_phone = true
    end

    # What an agent may do alone went on without the owner's words (Autonomy::Policy.authorize_relay), and needed them after all: it is told
    # of the switch, not to bring a yes. So is one whose date was his, which is an agent's own only with its reason. The reason a gate asks for is
    # about the call, whoever makes it, and a fact inside the call was told by its own switch (Brain::Commands::Facts).
    def telling_of_a_limit
      yield
    rescue Brain::Error::GateRequired, Brain::Error::Validation => error
      field = error.details[:field].to_s
      raise if Current.unheard.nil? || field.start_with?("facts/") || (error.is_a?(Brain::Error::GateRequired) ? field == "reason" : field != "due_reason")

      Autonomy::Policy.refuse_limit(Current.limit)
    end

    # The yeses of his that a switch refused, kept for him to see once the command ended, for a refusal rolls back all that it was in. Never at
    # the answer's cost.
    def keep_refused_yeses
      return if Current.refused_yeses.empty?

      about = { command: declared_command.name, code: params.values_at(*request.path_parameters.keys.grep(/id\z/), :code).compact.first }
      Current.refused_yeses.each { Preference.current.keep_refused_yes(**about, **it) }
    rescue ActiveRecord::ActiveRecordError, Brain::Error, SQLite3::Exception => error
      Rails.error.report(error, handled: true)
    end

    # A JSON-only GET (`ui: false`) refuses any other format, `Accept: */*` included, before the action reads (#313).
    # A GET used to skip both this refusal and the schema, so a JSON-only read could run on an unjudged HTML request
    # and only then answer 406. Writes still refuse unknown formats; a page GET keeps answering HTML.
    def refuse_unread_face(declaration)
      if query_only?
        raise ActionController::UnknownFormat if !declaration.ui && !request.format.json?
      else
        refuse_unknown_format
      end
    end

    # A voice the command refuses beyond its class's (Declaration#attended, #agent_only?, #in_person?), worded as an owner act's
    # refusal for it, or in words of their own for one only an agent, or only he, may call.
    def refuse_voice(declaration)
      if Current.from_a_phone?
        raise Brain::Error::ForbiddenPresence, I18n.t("autonomy.refusals.phone") unless declaration.phone?
      elsif (code = declaration.refused_voice(Current.voice))
        key = if declaration.agent_only? then "commands.agent_only"
        elsif declaration.in_person? then "commands.in_person"
        else "autonomy.refusals.owner_act.#{Current.voice}"
        end
        raise Brain::Error.for(code), I18n.t(key, action: declaration.name)
      end
    end

    # A token's read writes nothing (F-03): whatever a read command's action would change, the database refuses, so a read
    # scope can never reach a write through a command that reads (Brain::Extensions runs its read commands the same way).
    # The token's own `last_used_at` is written before, by authentication.
    def preventing_writes_on_reads(&)
      if declared_command.read? && (Current.presence != "owner" || Current.from_a_phone?)
        ActiveRecord::Base.while_preventing_writes(&)
      else
        yield
      end
    end

    # A command that writes answers its two faces, JSON and the page (a Turbo submit's stream type is a page's). Any other
    # format (`/tarefas.xml`, `Accept: text/plain`) is refused before anything is read or written, where Rails would
    # otherwise write first and find no answer to give after (406).
    def refuse_unknown_format
      raise ActionController::UnknownFormat unless request.format.json? || request.format.html?
    end

    # The owner's form (E-15): judged by the same schema as the JSON face, so a form can send nothing an agent could not.
    def form_post?
      request.format.html? && !query_only?
    end

    def require_scope(declaration)
      unless Current.scopes.to_a.include?(declaration.required_scope)
        raise Brain::Error::ForbiddenPresence, I18n.t("brain.errors.scope_required", needed: declaration.required_scope)
      end
    end

    # The owner's words, capped as every string a command takes is (spec/03: 10 000 characters), so a relay cannot store
    # megabytes on the Event and the Approval that keep them.
    def relayed_quote
      quote = request.request_parameters["quote"]
      raise Brain::Error::Usage.new(I18n.t("brain.errors.quote_text"), field: "quote") unless quote.nil? || quote.is_a?(String)

      max = Brain::Commands::Declaration::MAX_LENGTH
      raise Brain::Error::Usage.new(I18n.t("brain.errors.param_too_long", field: "quote", max:), field: "quote") if quote && quote.length > max

      quote.presence
    end

    # The declared params, judged as the action will read them: `params`, which merges the query and the body, and the
    # query wins at the top level. So a command takes its params from one place only (a GET's query, else the body) and
    # refuses the other, and a schema that judged one place would let the other carry what it forbids (a derived field,
    # a second copy of the scope key). They come flat, as the CLI sends them, or nested under the scope key, as a form
    # does, with nothing beside it.
    def check_params(declaration)
      refuse_second_source
      given = given_params
      given = unwrapped(declaration, given) unless query_only?
      given = as_typed(declaration, given) if form_post?

      @checked_params = coerce(declaration, given).to_h
      error = JSONSchemer.schema(declaration.schema).validate(@checked_params).first
      raise Brain::Error::Usage.new(params_message(error), field: params_field(error)) if error

      redact_secrets_from_quote(declaration)


      # What Rails' parameter wrapper would add for a flat body, under the scope key the action reads (see _wrapper_enabled?).
      params[declaration.scope] = given if declaration.scope && !query_only? && !params.key?(declaration.scope)
    end

    # The days this call gave with no year, each with the one Brain took (P4-17): whoever sees no form is told it here, beside
    # the answer (layouts/command). `day:` says how a param that no form shows is read.
    def years_taken
      declared_command.params.filter_map do |param, spec|
        typed, reading = @checked_params[param], spec[:day] || spec[:input]

        if reading.in?(%i[ due past ]) && DueDate.yearless?(typed) && (day = Form::Preview.read(reading, typed).value)
          I18n.t("due_dates.year_taken", field: param, typed: typed.squish, day: Date.iso8601(day).strftime("%d/%m/%Y"))
        end
      end
    end

    # A secret is written and never read back (M-05), and the owner handing one over nearly always says it, so the words
    # an agent relays keep "(segredo)" where the secret stood, before anything records them (the Event, an Approval). The
    # relay still speaks for him: his consent is in the words, not in the key.
    def redact_secrets_from_quote(declaration)
      return if Current.quote.blank?

      secrets = declaration.schema.fetch("properties", {}).select { |_, spec| spec["writeOnly"] }.keys
      values = secrets.flat_map { [ @checked_params[it].to_s, @checked_params[it].to_s.strip ] }.reject(&:empty?).uniq
      Current.quote = values.sort_by { -it.length }.reduce(Current.quote) { |quote, value| quote.gsub(value, I18n.t("brain.secret_in_quote")) }
    end

    # What the action reads of `params`: the request's own, without Rails' routing keys and the path's.
    def given_params
      given = params.to_unsafe_h.except("controller", "action", "format", *request.path_parameters.keys.map(&:to_s))
      given = given.except(*FORM_KEYS) if form_post?
      raise Brain::Error::Usage.new(I18n.t("brain.errors.params_object")) if given.key?("_json")

      if query_only? && given.key?("quote")
        raise Brain::Error::Usage.new(I18n.t("brain.errors.quote_on_read", command: declared_command.name), field: "quote")
      end

      query_only? ? given : given.except(*RESERVED)
    end

    # A GET has no body, and any other command has no query: the second place is refused, naming the first key in it.
    def refuse_second_source
      if query_only?
        raise Brain::Error::Usage.new(I18n.t("brain.errors.params_in_body")) if request.raw_post.present?
      elsif (key = request.query_parameters.except("format").keys.first)
        raise Brain::Error::Usage.new(I18n.t("brain.errors.params_in_query", field: key), field: key)
      end
    end

    def unwrapped(declaration, given)
      scope = declaration.scope
      return given unless scope && given.key?(scope)

      if (key = given.keys.find { it != scope })
        raise Brain::Error::Usage.new(I18n.t("brain.errors.param_unknown", field: key), field: key)
      end
      raise Brain::Error::Usage.new(I18n.t("brain.errors.params_object"), field: scope) unless given[scope].is_a?(Hash)

      given[scope]
    end

    # A form carries text only: a field left empty that is not text (a number, a choice) is a field not sent, and a number
    # is read as one before the schema judges it, an amount with its two places. An empty text stays, for an edit reads it as "clear this".
    def as_typed(declaration, given)
      given.to_h do |key, value|
        spec = declaration.params[key]
        typed = spec && (spec[:enum] || spec[:type].in?(%i[ integer number boolean date ])) ? value.presence : value
        typed = typed.split(",").map(&:strip).compact_blank if spec&.dig(:input).in?(%i[ list judged ]) && typed.is_a?(String)
        typed = typed.compact_blank if typed.is_a?(Array)
        typed = Kernel.format("%.2f", BigDecimal(typed)) if spec&.dig(:input) == :money && typed.to_s.match?(/\A-?\d{1,12}(\.\d{1,2})?\z/)

        [ key, typed.nil? ? nil : coerced(spec&.dig(:type), typed) ]
      end.compact
    end

    # A query string carries text only, so a GET's integers and booleans are read from it before the schema judges them.
    def coerce(declaration, given)
      return given unless query_only?

      given.to_h { |key, value| [ key, coerced(declaration.params.dig(key, :type), value) ] }
    end

    def coerced(type, value)
      case type
      when :integer then value.to_s.match?(/\A-?\d+\z/) ? value.to_i : value
      when :number then Float(value, exception: false) || value
      when :boolean then { "true" => true, "false" => false }.fetch(value.to_s, value)
      else value
      end
    end

    # Where the error is, as a path into the params: `title`, or `facts/2/command` inside a list of objects.
    def params_field(error)
      [ error["data_pointer"].delete_prefix("/").presence, error.dig("details", "missing_keys")&.first ].compact.join("/").presence
    end

    def params_message(error)
      field = params_field(error)

      case error["type"]
      when "required" then I18n.t("brain.errors.param_missing", field:)
      when "schema" then I18n.t("brain.errors.param_unknown", field:)
      when "enum" then I18n.t("brain.errors.param_enum", field:, values: error["schema"]["enum"].to_sentence(two_words_connector: " ou ", last_word_connector: " ou "))
      when "format" then I18n.t("brain.errors.param_date", field:)
      when "maxLength" then I18n.t("brain.errors.param_too_long", field:, max: error["schema"]["maxLength"])
      when "maxItems" then I18n.t("brain.errors.param_too_many", field:, max: error["schema"]["maxItems"])
      when "minimum" then I18n.t("brain.errors.param_below", field:, min: error["schema"]["minimum"])
      when "maximum" then I18n.t("brain.errors.param_above", field:, max: error["schema"]["maximum"])
      else I18n.t("brain.errors.param_type", field:, type: error["schema"]["type"])
      end
    end

    # A GET, or the HEAD that is routed like it, carries its params in the query and has no body to relay a quote in.
    def query_only?
      request.get? || request.head?
    end

    # What Rails raises, in F-06's terms on the JSON face; the HTML face keeps what Rails does with it (a 404 page).
    def render_not_found(exception)
      refuse_json exception, Brain::Error::NotFound.new
    end

    def render_param_missing(exception)
      refuse_json exception, Brain::Error::Usage.new(I18n.t("brain.errors.param_missing", field: exception.param), field: exception.param.to_s)
    end

    def render_record_invalid(exception)
      errors = exception.record.errors
      refuse_json exception, Brain::Error::Validation.new(errors.full_messages.to_sentence, field: errors.attribute_names.first.to_s)
    end

    def refuse_json(exception, error)
      request.format.json? ? render_error(error) : raise(exception)
    end

    # Rails answers an error by its cause too, so a view that broke on a refusal, or a fault in the rescue of one, comes to
    # `render_error` as the refusal it hides. Rails' own question of who answers an error writes a line of the log.
    def rescue_with_handler(exception)
      @fault = (exception unless exception.class.ancestors.map(&:name).intersect?(rescue_handlers.map(&:first)))
      super
    ensure
      @fault = nil
    end

    # Every refusal has one shape (F-06). On the HTML face it is a word on the page he sent it from, or a page of its own, after the
    # forms and the redirects that know better, but for a refusing disk, which any page may meet. What only hides one is a fault on both:
    # Rails reports it and answers 500, and so it does with any Brain::Error raised to it.
    def render_error(error)
      if request.format.json? && !@fault && !performed?
        render "commands/error", formats: :json, layout: false, locals: { error: }, status: error.status
      elsif error.is_a?(Brain::Error::DiskRefused) && !request.format.json?
        redirect_back_or_to root_path, status: :see_other, alert: error.message
      elsif @fault || performed?
        raise(@fault.nil? || @fault.is_a?(ActionView::Template::Error) ? error : @fault)
      elsif !query_only? && request.accept.to_s.include?("turbo-stream")
        # Turbo would draw the page in place of his, or nothing at all: his stays as it is, with what he wrote, and says why.
        flash.now[:alert] = error.message
        render turbo_stream: turbo_stream.append("toasts", partial: "layouts/shell/toast_items"), status: :unprocessable_content
      else
        status = REFUSAL_PAGES[error.code]
        render file: Rails.public_path.join("#{status}.html"), layout: false, content_type: "text/html", status:
      end
    end

    # A JSON action that renders nothing renders its jbuilder inside the envelope (layouts/command.json.jbuilder).
    def default_render(*)
      if command? && request.format.json?
        render(layout: "command")
      else
        super
      end
    end
end
