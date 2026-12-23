# What a gate's dialog shows and posts back (gates/_dialog, the owner's pick D of `portoes`): the gate's name and when it
# asks, the act in words, what the act carries (its preview, or for an exact payload the payload itself with its
# destination and short digest), the field the gate asks for, and the command's params carried along with the ticket.
class Gate::Dialog
  # What a reader cannot see, or what would break a line in two: controls, format characters (zero-width, bidi, tags) and
  # the Unicode line breaks.
  INVISIBLE = /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/

  # A plan's line as the owner reads it, here and in Revisão's open item: it holds text an agent wrote, so it stays one
  # line, and a character he could not see is shown by its code.
  def self.shown(line)
    line.gsub(INVISIBLE) { format("[U+%04X]", it.ord) }
  end

  attr_reader :gate, :ticket, :tickets, :url, :method, :back, :warning, :refusal, :id

  delegate :kind, :name, :destination, :short_digest, :reasoned?, to: :gate

  # `id` and `act` are the styleguide's, which shows every gate's dialog on one page with its own words. `tickets` are a
  # batch's, one per item it approves (P3-08: a ticket approves one approvable), in place of the one `ticket`.
  def initialize(gate, ticket:, params:, scope:, url:, method:, back:, preview:, warning: nil, refusal: nil, id: "gate-dialog", act: nil,
    when_text: nil, tickets: nil)
    @gate, @ticket, @params, @scope, @url, @method, @back, @preview, @refusal = gate, ticket, params, scope, url, method, back, preview, refusal
    @id, @act, @when_text, @tickets, @warning = id, act, when_text, tickets, warning
  end

  def title
    I18n.t("gates.kinds.#{kind}.name")
  end

  # When the gate asks: the command's own words for one whose act is not what the kind's sentence says (a move takes files
  # from their place on this computer), else the kind's.
  def when_text
    @when_text || I18n.t("gates.whens.#{name}", default: I18n.t("gates.kinds.#{kind}.when"))
  end

  # The act, as the owner reads it: the command's own words for the dialog, else its summary.
  def act
    @act || I18n.t("gates.acts.#{name}", default: gate.declaration.summary)
  end

  def submit
    I18n.t("gates.submits.#{name}", default: I18n.t("gates.kinds.#{kind}.submit"))
  end

  # What the act carries, in lines: the controller's own, or one per param, named in the owner's words.
  def preview
    @preview || gate.payload.map { |param, value| "#{label_of(param)}: #{value.is_a?(Array) ? value.join(", ") : value}" }
  end

  # The submit's key as the owner's pick D shows it: Aceitar is `a`; the others submit with ⌘↵, which every dialog
  # takes from its fields too (dialog_controller).
  def key
    "a" if kind == "confirm"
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

  # The payload exactly as it will run, keys in the order the digest reads them.
  def payload_text
    JSON.pretty_generate(Approval.canonical(gate.payload.as_json))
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
    # A param as the command's form labels it (Form::Definition's words), never its internal name when one is written.
    def label_of(param)
      keys = [ "forms.#{name}.fields.#{param}.label", "forms.#{name.split(".").first}.fields.#{param}.label", "gates.fields.#{param}" ]
      (found = keys.find { I18n.exists?(it) }) ? I18n.t(found) : param.to_s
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
