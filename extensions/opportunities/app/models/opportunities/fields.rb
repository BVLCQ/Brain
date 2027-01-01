module Opportunities
  # What the extension's forms declare (Brain 2's `opportunity` forms, E-forms-map; the picks A of `oportunidades` and
  # `oportunidade` draw the writes where they sit): the params of the commands, as the catalog, the JSON face and the
  # owner's forms all read them (E-15, one definition on the server). The score itself is never a field: the model
  # computes it (K-02, spec/02 §6).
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
      kind: { type: :string, enum: Opportunity::KINDS, input: :select },
      problem: { type: :string, max: 2_000, input: :textarea },
      suggestion: { type: :string, max: 2_000, input: :textarea },
      gain: { type: :string, max: 2_000, input: :textarea },
      hours_saved: { type: :number, min: 0, step: 0.5 },
      goal: { type: :string, code: true, input: :combobox, source: :goals },
      people: { type: :strings, input: :combobox, source: :people },
      process: { type: :string, code: true, input: :combobox, source: :processes },
      # The stage the owner's voice may open in, and a lateral's reason: an agent's params, never fields of a form
      # (the form records in ideia; the mover is the status command's).
      status: { type: :string, enum: Opportunity::STATUSES, input: :none },
      reason: { type: :string, max: 500, input: :none },
      # The ones like it that were judged to be other ideas: an agent's param, and a box of the form once it was refused.
      not_duplicate_of: { type: :strings, code: true, max_items: 50, max: 100, input: :judged }
    }.freeze

    # The edit sends only what changed (U11), so nothing is required but the code it carries hidden; the title is
    # rename's fact, never a field here.
    UPDATE = ADD.except(:status, :reason, :title, :not_duplicate_of).transform_values { it.except(:required) }
      .merge(code: { type: :string, code: true, required: true, input: :hidden }).freeze

    RENAME = {
      code: { type: :string, code: true, required: true, input: :hidden },
      title: { type: :string, required: true, max: 300 }
    }.freeze

    # The mover: the stages the form offers are the record's own (no em-andamento while it was not promoted, the
    # control does not offer what the model refuses); the laterals' reason is a field of the form, which the model
    # asks for whoever calls.
    STATUS = {
      code: { type: :string, code: true, required: true, input: :hidden },
      status: { type: :string, required: true, enum: Opportunity::STATUSES, input: :select,
        choices: ->(values) { Status.choices_for(values["code"]) } },
      reason: { type: :string, max: 500 }
    }.freeze

    # The three axes against the rubric, whose options are the rubric's words; `confirm` takes a suggestion as the
    # owner's, and `reason` is the suggestion's, an agent's param. A `score` param does not exist.
    SCORE = {
      code: { type: :string, code: true, required: true, input: :hidden },
      impact: { type: :integer, min: 1, max: 5, input: :select, choices: -> { Opportunity::Rubric::RANGE.to_a.reverse } },
      confidence: { type: :integer, min: 1, max: 5, input: :select, choices: -> { Opportunity::Rubric::RANGE.to_a.reverse } },
      ease: { type: :integer, min: 1, max: 5, input: :select, choices: -> { Opportunity::Rubric::RANGE.to_a.reverse } },
      reason: { type: :string, max: 500, input: :none },
      confirm: { type: :boolean, input: :none }
    }.merge(PROVENANCE.slice(:prov, :source)).freeze

    EVIDENCE = {
      code: { type: :string, code: true, required: true, input: :hidden },
      source: { type: :string, code: true, required: true, max: 500 }
    }.merge(PROVENANCE.slice(:prov)).freeze

    # The promotion: the level and, for a project or a deliverable, where it goes under; the node's title, when it is
    # not the opportunity's own. The reason and the evidence are the structural gate's (asked in its dialog), never
    # fields of the form.
    PROMOTE = {
      code: { type: :string, code: true, required: true, input: :hidden },
      level: { type: :string, enum: Brain::Extensions::Planning::LEVELS, input: :select },
      goal: { type: :string, code: true, input: :combobox, source: :goals },
      project: { type: :string, code: true, input: :combobox, source: :projects },
      title: { type: :string, max: 300 },
      reason: { type: :string, max: 1_000, input: :none },
      evidence: { type: :string, max: 500, input: :none }
    }.freeze
  end
end
