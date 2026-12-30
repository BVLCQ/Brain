# What routed recall answers (spec/05 §4): the parts, in the legs' order (record, memory, knowledge), each with its leg,
# the code it cites, its provenance label and its excerpt, and how each leg went. No part (`none?`) is "Não consta",
# a first-class answer, when every leg that was to be asked ran: Brain says so rather than complete it with a guess. When one
# could not be, Brain does not know, and says that instead (`no_answer`).
class Memory::Recall
  LEGS = %w[ record memory knowledge ].freeze

  # How a leg went: it gave parts (`answered`); nothing in it grounds an answer (`empty`); memory is off or no
  # provider is on (`off`); its provider failed or ran out of time (`unavailable`); or it was not asked, as the question
  # was about a record the record leg answered, or the cap was full (`skipped`), or its server is asked nothing
  # now (`held`, `another`, `untold`: Memory.silence). The knowledge leg alone may be `unconfirmed`: it was not asked, as the
  # memory leg brought nothing and the question asks for no document. The record leg alone may be `unread`: the question took
  # too long to read, or denies something Brain cannot tell (Memory::RecordLeg#unread?), so nothing told is no "Não consta".
  STATES = %w[ answered empty off unavailable skipped unread held another untold unconfirmed ].freeze

  # One part. `on` is the date its fact is as of, when Brain knows it; `status` marks a contradiction the ranking found
  # (`vale`, the standing value, or `supercedado`, with the code of what superseded it).
  # A hint, which an LLM wrote (Memory::Citation), says so in its `note`, and stands for nothing: it has no date, and is never
  # the standing value.
  Part = Data.define(:leg, :code, :label, :excerpt, :score, :on, :status, :superseded_by) do
    def initialize(leg:, code:, label:, excerpt:, score: nil, on: nil, status: nil, superseded_by: nil)
      hint = label == Memory::Reflection::LABEL
      super(leg:, code:, label:, excerpt:, score:, on: (on unless hint), status: (status unless hint && superseded_by.nil?), superseded_by:)
    end

    def note = (I18n.t("memory.recall.hint", code:) if label == Memory::Reflection::LABEL)

    def as_json(*)
      { "leg" => leg, "code" => code, "label" => label, "excerpt" => excerpt, "on" => on&.iso8601, "status" => status,
        "superseded_by" => superseded_by, "note" => note }.tap { it.delete("note") if note.nil? }
    end
  end

  # The states of a bank that was to be asked and gave no answer: whether it has one is not known.
  UNREACHED = %w[ unavailable held another untold ].freeze

  # What an answer with no part says, by its legs. The records were not read (`unread`), a bank could not be asked
  # (`unreached`), or the question was too short to be sent to one (`short`): Brain does not know. The knowledge bank had nothing
  # to confirm it (`unconfirmed`), or nothing answers it (`none`): "Não consta". Each is the name of its sentence, on every surface.
  def self.no_answer(legs)
    banks = legs.values_at("memory", "knowledge")

    if legs["record"] == "unread" then "unread"
    elsif banks.intersect?(UNREACHED) then "unreached"
    elsif banks.include?("skipped") then "short"
    elsif legs["knowledge"] == "unconfirmed" then "unconfirmed"
    else "none"
    end
  end

  # What the summary of an answer with parts says: how many there are, and whom or what it asked about that no record is of.
  def self.summary(parts, missing)
    [ I18n.t("memory.recall.summary", count: parts.size), missing_sentence(missing) ].compact.join(". ")
  end

  def self.missing_sentence(names)
    I18n.t("memory.recall.missing", names: names.to_sentence) if names.any?
  end

  attr_reader :parts, :legs, :question

  def initialize(parts:, legs:, question:)
    @parts, @legs, @question = parts.freeze, legs.freeze, question
  end

  def none?
    parts.empty?
  end

  def no_answer = self.class.no_answer(legs)

  def missing = question.missing
  def summary = self.class.summary(parts, missing)

  def parts_of(leg)
    parts.select { it.leg == leg }
  end

  def as_json(*)
    { "parts" => parts.map(&:as_json), "legs" => legs, "none" => none?,
      "route" => { "record" => question.record?, "literal" => question.literal?, "why" => question.why&.to_s, "codes" => question.codes,
        "people" => question.people.map(&:slug) } }.tap { it["missing"] = missing if missing.any? }
  end
end
