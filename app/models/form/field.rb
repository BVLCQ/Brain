# One field of a form, from one param of a command (Form::Definition). It carries what the page draws and nothing it
# decides: the kind of input, its words from the locale, the value as the owner last had it, the error beside it.
Form::Field = Data.define(:name, :input, :label, :hint, :placeholder, :required, :max, :choices, :source, :multiple, :value, :original, :selected, :error, :preview) do
  def combobox? = input == :combobox
  def preview? = input.in?(%i[ due effort ])

  # The name the browser posts it under: `task[title]`, and `task[people][]` for a list.
  def param(scope)
    base = scope ? "#{scope}[#{name}]" : name
    multiple ? "#{base}[]" : base
  end

  def dom_id(scope) = [ scope, name ].compact.join("_")
end
