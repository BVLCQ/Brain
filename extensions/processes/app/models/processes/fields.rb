module Processes
  # What the extension's two forms declare (Brain 2's `process add` and `process update`, E-forms-map 47 and 48; the
  # owner's pick C of `processos` draws the first six fields as its dialog does): the params of the commands, as the
  # catalog, the JSON face and the owner's form all read them (E-15, one definition on the server). The words are the
  # locale's (`forms.processes.*`). Hours are never a field: the model computes them (K-02).
  module Fields
    # What an agent or the owner's form states about where a fact came from (C-05), as the Core's commands declare it:
    # never a field of a form.
    PROVENANCE = {
      prov: { type: :string, enum: %w[ doc observado declarado sem-fonte sistema ], input: :none },
      source: { type: :string, code: true, max: 500, input: :none }
    }.freeze

    ADD = {
      title: { type: :string, required: true, max: 300 },
      area: { type: :string, required: true, input: :combobox, source: :areas },
      owner: { type: :string, input: :combobox, source: :people },
      recurrence: { type: :string, enum: Process::RECURRENCES },
      duration: { type: :string, input: :effort, max: 100, default: "1h" },
      executors: { type: :strings, input: :combobox, source: :people },
      per_month: { type: :number },
      tools: { type: :strings, input: :list },
      io: { type: :string, max: 2_000, input: :textarea },
      pains: { type: :strings, input: :list },
      maturity: { type: :integer, min: 1, max: 5, input: :select, choices: Process::MATURITIES },
      note: { type: :string, max: 2_000, input: :textarea }
    }.freeze

    # The edit sends only what changed (U11), so nothing is required but the code it carries hidden; maturity is the
    # buttons of the detail's to set (one editor per fact), so no form of the edit shows it, though an agent may send it.
    UPDATE = ADD.except(:maturity).transform_values { it.except(:required, :default) }
      .merge(maturity: { type: :integer, min: 1, max: 5, input: :none }, code: { type: :string, code: true, required: true, input: :hidden }).freeze
  end
end
