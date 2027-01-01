# One field of a form, from one param of a command (Form::Definition). It carries what the page draws and nothing it
# decides: the kind of input, its words from the locale, the value as the owner last had it, the error beside it. A
# number's `min` and `step` are the command's own (a declared gain of hours takes halves, a zero included), never the
# branch's defaults, which would refuse what the schema allows (P3-11b). One that is not `asked` for the values the form has is
# drawn hidden and disabled, so it sends nothing, not even its name, until another choice asks for it.
Form::Field = Data.define(:name, :input, :asked, :asked_by, :label, :hint, :placeholder, :required, :max, :min, :step, :choices, :source, :multiple, :value, :original, :selected, :error, :preview, :autocomplete) do
  def combobox? = input == :combobox
  def preview? = input.to_s.in?(Form::Preview::KINDS)

  # The name the browser posts it under: `task[title]`, and `task[people][]` for a list.
  def param(scope)
    base = scope ? "#{scope}[#{name}]" : name
    multiple ? "#{base}[]" : base
  end

  def dom_id(scope) = [ scope, name ].compact.join("_")
end
