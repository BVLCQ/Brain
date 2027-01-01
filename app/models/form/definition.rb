# A form is the `input` of a command, rendered (E-15, L-06, spec/01 §5, spec/04): the fields come from the params a
# command declares, in the order it declares them, with what only a page needs beside each param as extra keys of its
# spec (`input:`, `source:`, `placeholder:` where the example follows the form's values, `asked:` where they decide whether the
# field is there at all, with `asked_by:` for the choices of another field it comes with, which the browser follows, `takes:`
# where a record may keep a value the field does not take today, and `cut: false` where the browser must not cut a text that
# is too long, since the refusal says it).
# `input:` is `none` for a param no form shows (provenance), `hidden` for one the form carries
# as it is (an extension's code), `judged` for the codes of the records a refusal found too like this one, which one box of the
# refused form sends (#judgement), or the control's kind. The schema the JSON face judges ignores those keys, so a form and
# an agent are held to the one set of params. The words (label, hint, placeholder, the choices of a list) are the locale's,
# under `forms.<command>.<param>`, and nothing about a field is written in JavaScript.
#
#   command "actions.open", on: :create, scope: :task, params: { title: { type: :string, required: true },
#     due: { type: :string, input: :due }, project: { type: :string, input: :combobox, source: :projects } }, …
#
#   Form::Definition.new(declaration, url: tasks_path, method: :post, values: { "title" => "Pão" })
#
# `changed_only` is an edit: it shows the record's values, and the browser sends only the fields the owner changed (U11),
# which the server reads as "the rest stays" (an absent key is untouched, a blank one clears). `only` narrows the form
# to some params (the due date alone, Tarefa › Prazo). `aside` is a partial the dialog draws under the form, outside it,
# for what stands beside the command (the progress declared now, with Retirar, beside Declarar progresso). `now` is the page
# that shows the record as it is, offered with a refusal that is about no field of the form: what he sends again from a form
# opened on an older record is refused again. `only_typed` is the sentence of an edit whose record could not be read: the form has the fields in
# `values` and no other, since one drawn with a value the record does not have would be sent as a change.
class Form::Definition
  # What the models name a field in a refusal, where the command's param is called another thing.
  ERROR_FIELDS = { "due_on" => "due", "effort_minutes" => "effort", "blocked_by" => "blocked" }.freeze
  # The event a domain refusal is named for (Refusable): `person_added: `, `task_opened: `.
  EVENT_PREFIX = /\A[a-z]+(?:_[a-z]+)+: /
  # How much of a value no choice has is said in the list.
  KEPT_MAX = 60
  # The box a form refused as a repeated record shows: what it is sent as, the codes it carries, and whether he ticked it already.
  Judgement = Data.define(:param, :codes, :label, :ticked)

  attr_reader :declaration, :url, :method, :values, :originals, :changed_only, :error, :back, :title_values, :aside, :now, :only_typed, :candidates

  def initialize(declaration, url:, method:, back:, values: {}, originals: nil, changed_only: false, only: nil, error: nil, field_errors: {}, title_values: {},
    aside: nil, now: nil, only_typed: nil, candidates: [])
    @declaration = declaration
    @url = url
    @back = back
    @title_values = title_values
    @aside = aside
    @now = now
    @only_typed = only_typed
    @candidates = candidates
    @method = method
    @values = values.to_h.stringify_keys
    @originals = (originals || values).to_h.stringify_keys
    @changed_only = changed_only
    @only = (Array(only).map(&:to_s) if only.present?)
    @error = error
    @field_errors = field_errors.to_h.stringify_keys
  end

  # A refusal's words for the owner's face: an agent reads which event was refused (`task_opened: …`), and the owner, who
  # is looking at the form that would have recorded it, reads only what went wrong (pitfall 9, never an internal name).
  def self.owner_words(message)
    message.to_s.sub(EVENT_PREFIX, "")
  end

  def name = declaration.name
  def scope = declaration.scope
  # What the ids of its fields begin with. A package names its fields, and none may be the id of something else on the page: not of the
  # same field in the form on the page itself (one with no page to go back to), when this one is in a dialog over it.
  def id_scope = scope || (back ? "package-dialog-field" : "package-field" if Brain::Extensions.registry.package(declaration.owner))
  def title = I18n.t(@only ? "forms.#{name}.only.#{@only.first}.title" : "forms.#{name}.title", **title_values)
  def submit = I18n.t(@only ? "forms.#{name}.only.#{@only.first}.submit" : "forms.#{name}.submit")

  def fields
    @fields ||= declaration.params.filter_map { |param, spec| field(param, spec) if !spec[:input].in?(%i[ none judged ]) && offers?(param) }
  end

  # What he answers to a refusal that found records too like this one: that they are others. It stays as he ticked it while another
  # field is mended, and asks again when the refusal found one he had not judged.
  def judgement
    param, = declaration.params.find { |name, spec| spec[:input] == :judged && offers?(name) }
    return unless param

    judged = Array(values[param]).flat_map { it.to_s.split(",") }
    codes = judged | candidates.pluck(:code)
    Judgement.new(param: scope ? "#{scope}[#{param}]" : param, codes:, label: word(param, "label"), ticked: candidates.empty?) if codes.any?
  end

  # The pages of the records the refusal found too like this one, by code: what he looks at to answer the box.
  def alike_pages
    judgement ? candidates.pluck(:code).index_with { Nav.record_path(it) || ExtensionPage.record_path(it) }.compact : {}
  end

  # The same form as the owner left it, with a refusal put beside the field it names when the form has it, and above the
  # form when not.
  def refused(refusal, values: self.values)
    field = refusal.try(:details)&.dig(:field).to_s
    field = ERROR_FIELDS.fetch(field, field)
    message = self.class.owner_words(refusal.message)
    placed = fields.any? { it.name == field } ? { field_errors: { field => message } } : { error: message }

    self.class.new(declaration, url:, method:, back:, values:, originals:, changed_only:, only: @only, title_values:, aside:, now:, only_typed:,
      candidates: refusal.try(:details)&.dig(:candidates) || [], **placed)
  end

  private
    # A narrowed form shows its one field, and a phone those it may give (`phone:`, Brain::Commands::Declaration): an edit leaves the rest be.
    def offers?(param)
      (@only.nil? || @only.include?(param)) && (only_typed.nil? || values.key?(param)) && (!Current.from_a_phone? || declaration.phone_takes?(param))
    end

    def field(param, spec)
      input, kept = input_for(param, spec), kept?(param, spec)
      choices = choices_for(param, spec) if input == :select
      value = values[param]
      value = (value.nil? ? spec[:default] : value) unless changed_only
      asked = spec[:asked].nil? || spec[:asked].call(values)
      value = nil unless asked

      Form::Field.new(name: param, input:, asked:, asked_by: spec[:asked_by], label: word(param, "label", param.humanize),
        hint: kept ? I18n.t("forms.kept.hint") : word(param, "hint"), placeholder: spec[:placeholder] ? spec[:placeholder].call(values) : word(param, "placeholder"),
        required: spec[:required] == true, max: (max_of(spec) unless spec[:cut] == false || kept), min: spec.fetch(:min, 1), step: spec.fetch(:step, 1), choices:, source: spec[:source]&.to_s, multiple: spec[:type] == :strings && input != :list,
        value: spec[:type] == :strings ? (input == :list ? Array(value).join(", ") : Array(value)) : value.to_s.presence,
        original: Array((originals[param] if asked)).then { spec[:type] == :strings ? (input == :list ? it.join(", ") : it) : it.first.to_s.presence }, selected: input == :combobox ? selected_of(spec, value) : [],
        error: @field_errors[param], preview: (Form::Preview.read(input, value) if input.to_s.in?(Form::Preview::KINDS)), autocomplete: spec[:autocomplete])
    end

    # A field's words are its command's (`forms.people.add.fields.name.label`), or its area's when the commands of one area
    # share the field (`forms.actions.fields.title.label` is the title of opening a task and of editing one).
    def word(param, key, fallback = nil)
      found = [ "forms.#{name}.fields.#{param}.#{key}", "forms.#{name.split(".").first}.fields.#{param}.#{key}" ].find { I18n.exists?(it) }

      found ? I18n.t(found) : fallback
    end

    # Whether the record keeps in it a value that the field does not take today (`takes:`). It is shown whole, for the control would lose
    # it, or make it another, in a form he opened to change something else.
    def kept?(param, spec)
      changed_only && !spec[:takes].nil? && !originals[param].nil? && !spec[:takes].call(originals[param])
    end

    # The control of a param. Two values a record keeps need another: one the field does not take today, and a text of more than one line.
    def input_for(param, spec)
      input = spec[:input] || default_input(spec)
      input = :text if kept?(param, spec) && input.in?(%i[ number money date ])

      # An input of one line takes a line break out of a text, or shows nothing of it.
      input == :text && changed_only && originals[param].to_s.match?(Brain::OneLine::BREAK) ? :textarea : input
    end

    def default_input(spec)
      if spec[:enum] || spec[:choices] then :select
      elsif spec[:type].in?(%i[ integer number ]) then :number
      elsif spec[:max].to_i > 400 then :textarea
      else :text
      end
    end

    def max_of(spec)
      spec[:max] || (Brain::Commands::Declaration::MAX_LENGTH if spec[:type].in?(%i[ string strings ]))
    end

    # The choices of a list: what the command offers now, read at the moment the form is drawn (a `choices` lambda may
    # take the values, so a select can follow the record the form names — the mover's stages, P3-11b), else the
    # schema's `enum`. A choice that brings its own name comes as a pair (a kind of source, named by its extension), with the
    # option's attributes after it when it has any. The
    # catalog the agents read holds the enum and never varies with a record or an extension.
    def choices_for(param, spec)
      offered = spec[:choices] || spec[:enum]
      offered = offered.respond_to?(:call) ? (offered.parameters.empty? ? offered.call : offered.call(values)) : offered
      offered = offered.map { |choice| choice.is_a?(Array) ? choice : [ word(param, "options.#{choice}", choice.to_s), choice.to_s ] }
      kept_choice(param, spec, offered) + offered
    end

    # What the record has stands among the choices even when none of them is it, as nothing chosen does in a field that asks for one now:
    # a list with no such choice would show, and send, the first of the others.
    def kept_choice(param, spec, offered)
      if kept?(param, spec) then [ [ kept_words(originals[param].to_s), originals[param].to_s ] ]
      elsif changed_only && spec[:takes] && originals[param].nil? && offered.none? { it.second.blank? } then [ [ "", "" ] ]
      else []
      end
    end

    # Somebody else's words between Brain's, in an option, which takes no markup: marked as a gate's line marks them.
    def kept_words(value)
      I18n.t("forms.kept.option", value: Gate::Line.theirs(value.truncate(KEPT_MAX, omission: "…")).to_s)
    end

    def selected_of(spec, value)
      Form::Options.find(spec[:source].to_s, Array(value))
    end
end
