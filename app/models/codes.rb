# Human codes (C-04, spec/02 §1), ported from Brain 2's ids.py. Brain stores and emits only the current forms
# (`TASK-0146`, `GOAL-1`, `PROJ-3.2`); the legacy ones (`A-0146`, `G1`, `P3.2`…) are accepted on input forever and
# translated, never stored.
module Codes
  # Prefix → digits of zero padding (0 = none: plan nodes). The number grows past the width (`TASK-10000`). An
  # extension's record types bring their own prefixes (`PROC`, `OPP`), registered at boot (spec/11 §3).
  WIDTHS = {
    "TASK" => 4, "DEC" => 4, "WIN" => 4, "PROP" => 4, "MSG" => 4, "PUB" => 4, "ASK" => 4, "FB" => 4,
    "SRC" => 4, "GOAL" => 0, "PROJ" => 0
  }.freeze

  # Brain 2's old forms (ids.LEGACY_LONG, plus the plan nodes' letters). `F-` is the `focus` extension's (P6-02b): an old form
  # is a code only while its prefix is somebody's.
  LEGACY = { "A-" => "TASK", "D-" => "DEC", "E-" => "WIN", "R-" => "PROP", "M-" => "MSG", "S-" => "PUB", "F-" => "FOCUS",
    "G" => "GOAL", "P" => "PROJ" }.freeze

  DELIVERABLE_SEQUENCE = /\APROJ-(?:0|[1-9][0-9]*)\z/

  extend self

  # The current form of any accepted code, or nil when the value is not a code.
  def parse(value)
    if (sequence, number = split(value))
      make(sequence, number)
    end
  end

  # The sequence a code is numbered in and its number: `TASK-0146` → ["TASK", 146], `P3.2` → ["PROJ-3", 2].
  def split(value)
    if (match = code_form.match(strip(value)))
      prefix = prefix_of(match[:form])
      number = match[:number].to_i

      if match[:deliverable].nil?
        [ prefix, number ]
      elsif prefix == "PROJ"
        [ "PROJ-#{number}", match[:deliverable].to_i ]
      end
    end
  end

  def make(sequence, number)
    if (width = widths[sequence])
      "#{sequence}-#{number.to_s.rjust(width, "0")}"
    elsif sequence?(sequence)
      "#{sequence}.#{number}"
    else
      raise ArgumentError, "unknown code sequence: #{sequence.inspect}"
    end
  end

  def sequence?(sequence)
    widths.key?(sequence) || DELIVERABLE_SEQUENCE.match?(sequence.to_s)
  end

  # The Core's prefixes, and those the loaded extensions registered for their record types (spec/11 §3).
  def widths
    WIDTHS.merge(Brain::Extensions.registry.code_widths)
  end

  # Every accepted form of a prefix's codes, unanchored, for route constraints. A project's address takes its
  # deliverables' too (`PROJ-3.2`), unless `deliverable:` says only one of them: false a project's, true a deliverable's
  # (the writes, whose controllers differ).
  def pattern(prefix, deliverable: nil)
    forms = [ "#{prefix}-", LEGACY.key(prefix) ].compact
    sequence = { nil => "(?:\\.[0-9]+)?", true => "\\.[0-9]+", false => "" }.fetch(deliverable) if prefix == "PROJ"

    /(?:#{Regexp.union(forms).source})[0-9]+#{sequence}/i
  end

  private
    # Every accepted form, the longest first so `FOCUS-` wins over `F-`; built once per set of prefixes.
    def code_form
      prefixes = widths.keys
      (@code_forms ||= {})[prefixes] ||= begin
        forms = (prefixes.map { "#{it}-" } + LEGACY.select { |_, prefix| prefix.in?(prefixes) }.keys).sort_by { -it.size }
        /\A(?<form>#{Regexp.union(forms).source})(?<number>[0-9]+)(?:\.(?<deliverable>[0-9]+))?\z/i
      end
    end

    # Python's str.strip(): unicode whitespace too (U+0085, U+00A0, U+2028, U+2029).
    def strip(value)
      value.to_s.gsub(/\A[[:space:]]+|[[:space:]]+\z/, "")
    end

    def prefix_of(form)
      form = form.upcase
      LEGACY.fetch(form) { form.delete_suffix("-") }
    end
end
