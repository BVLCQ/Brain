# What a gate's dialog shows and posts back (gates/_dialog, the owner's pick D of `portoes`): the gate's name and when it
# asks, the act in words, what the act carries (its preview, or for an exact payload the payload itself with its
# destination and short digest), the field the gate asks for, and the command's params carried along with the ticket.
class Gate::Dialog
  attr_reader :gate, :ticket, :tickets, :url, :method, :back, :warning, :refusal, :id

  delegate :kind, :name, :destination, :short_digest, :reasoned?, to: :gate

  # `id` and `act` are the styleguide's, which shows every gate's dialog on one page with its own words. `tickets` are a
  # batch's, one per item it approves (P3-08: a ticket approves one approvable), in place of the one `ticket`.
  def initialize(gate, ticket:, params:, scope:, url:, method:, back:, preview:, warning: nil, refusal: nil, id: "gate-dialog", act: nil,
    when_text: nil, submit: nil, tickets: nil)
    raise ArgumentError, "a gate shows Gate::Lines, never a bare text" unless preview.nil? || preview.all?(Gate::Line)

    @gate, @ticket, @params, @scope, @url, @method, @back, @preview, @refusal = gate, ticket, params, scope, url, method, back, preview, refusal
    @id, @act, @when_text, @submit, @tickets, @warning = id, act, when_text, submit, tickets, warning
  end

  def title
    I18n.t("gates.kinds.#{kind}.name")
  end

  # When the gate asks: the command's own words for one whose act is not what the kind's sentence says (a move takes files
  # from their place on this computer), else the kind's. An extension has no say in it.
  def when_text
    @when_text || I18n.t(("gates.whens.#{name}" unless extension), default: I18n.t("gates.kinds.#{kind}.when"))
  end

  # The act, as the owner reads it: the command's own words for the dialog, else its summary. An extension's are the
  # extension's, and said to be.
  def act
    words = @act || I18n.t("gates.acts.#{name}", default: gate.declaration.summary)
    extension ? Gate::Line.say("gates.line.extension_act", extension:, act: words).to_s : words
  end

  def submit
    @submit || I18n.t("gates.submits.#{name}", default: I18n.t("gates.kinds.#{kind}.submit"))
  end

  # What the act carries, in lines: the controller's own, or one per param, named in the owner's words. Those of an
  # extension's command stand under a line of Brain's that says whose they are.
  def preview
    lines = @preview || gate.payload.map { |param, value| Gate::Line.say("gates.line.param", label: label_of(param), value: carried(value)) }
    extension && lines.any? ? [ Gate::Line.say("gates.line.extension", extension:), *lines.map(&:under) ] : lines
  end

  # The submit's key as the owner's pick D shows it: Aceitar is `a`; the others submit with ⌘↵, which every dialog
  # takes from its fields too (dialog_controller). `a` is the gate's on every confirm gate, so it is never the key of
  # the control that opens one (GateOpenersTest): the page's keys are inert while a dialog is open, and a second press
  # of the opener would land on Aceitar.
  def self.accept_key(kind)
    "a" if kind == "confirm"
  end

  def key
    self.class.accept_key(kind)
  end

  def key_label
    I18n.t("gates.kinds.#{kind}.key", default: nil)
  end

  def exact_payload?
    kind == "exact_payload"
  end

  def typed_consent?
    kind == "typed_consent"
  end

  # The document the payload is, for the dialog to show it as one, an extension's as its plan rests on it; nil for any other payload.
  def document
    @document ||= Gate::Document.of(gate.payload.dig("plan", :rests_on) || gate.payload, destination:) if exact_payload?
  end

  # Whether a door's payload is read line by line, as its own plan words it, instead of as the JSON it is.
  def worded? = exact_payload? && @preview.present?

  # The payload exactly as it will run, keys in the order the digest reads them, one JSON line each: a text of it cannot
  # end its line or its quotation, and a character nobody sees is written as JSON's escape.
  def payload_lines
    Brain::Invisible.escape(JSON.pretty_generate(Approval.canonical(gate.payload.as_json))).split("\n")
  end

  def reason_field
    @scope ? "#{@scope}[reason]" : "reason"
  end

  def reason_max
    gate.declaration.params.dig("reason", :max) || Brain::Commands::Declaration::MAX_LENGTH
  end

  # The refusal's message beside the field it names, or above the form, in the owner's words: never the command's name.
  def error_for(field)
    owner_words(refusal.message) if refusal && refusal.details[:field] == field
  end

  def form_error
    owner_words(refusal.message) if refusal && refusal.details[:field].nil?
  end

  # The command's params as hidden fields: each [name, value], nested under the scope key as the form sent them.
  def hidden_fields
    @params.flat_map { |key, value| pairs(@scope ? "#{@scope}[#{key}]" : key.to_s, value) }
  end

  private
    # The title of the extension the command belongs to, as its manifest gives it; nil for one of the Core's.
    def extension
      owner = gate.declaration.owner
      Brain::Extensions.registry.manifest(owner)&.title || owner unless owner == "core"
    end

    # A record's code reads as one; anything else a param carries was typed by somebody.
    def carried(value)
      case value
      when Array then Gate::Line.join(value.map { carried(it) })
      when String then Codes.parse(value) == value ? Gate::Line.id(value) : value
      when true, false then Gate::Line.id(value.to_s)
      else value
      end
    end

    # A param as the command's form labels it (Form::Definition's words), never its internal name when one is written.
    def label_of(param)
      keys = [ "forms.#{name}.fields.#{param}.label", "forms.#{name.split(".").first}.fields.#{param}.label", "gates.fields.#{param}" ]
      (found = keys.find { I18n.exists?(it) }) ? Gate::Line.say(found) : Gate::Line.id(param.to_s)
    end

    def owner_words(message)
      message.sub(/\A#{Regexp.escape(name)}: /, "")
    end

    # An empty list is one blank `name[]`, which the command layer reads back as `[]` (Commandable#as_typed): dropping it
    # would post the key absent, so the digest the ticket binds would no longer match and the act would run without it.
    def pairs(name, value)
      case value
      when Hash then value.flat_map { |key, item| pairs("#{name}[#{key}]", item) }
      when Array then value.empty? ? [ [ "#{name}[]", "" ] ] : value.flat_map { pairs("#{name}[]", it) }
      else [ [ name, value.to_s ] ]
      end
    end
end
