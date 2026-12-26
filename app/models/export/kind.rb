# A kind of export (spec/06 §4; ADR-0029 item 1), by the name a command gives it: the Core's own, or one an extension that is
# on registered (`export_kind`). It answers the two files its export writes, whole, or refuses before anything is written.
class Export::Kind < Data.define(:key, :label, :extension, :build)
  # The Core's kinds, each of one record: its label, and its document from the record's code.
  CORE = { "goal" => [ "exports.kinds.goal", ->(code) { Goal.find_by_code!(code).export_document } ] }.freeze

  def self.find(name)
    if CORE.key?(name)
      label, build = CORE.fetch(name)
      new(key: name, label:, extension: nil, build:)
    else
      entry = Brain::Extensions.registry.entries(:export_kind).find { it.key == name } || raise(Export::Refused.new(:kind_unknown, field: "kind", kind: name.first(40)))
      new(key: name, label: entry.attributes[:label], extension: entry.extension, build: entry.attributes[:build]).tap(&:refuse_when_off)
    end
  end

  def title = I18n.t(label)

  # The code of the record it is of, from any form he writes it in; nil for a kind that is of none.
  def subject_code(subject)
    if extension
      raise Export::Refused.new(:subject_unneeded, field: "subject", kind: title) if subject.present?
    elsif subject.blank?
      raise Export::Refused.new(:subject_missing, field: "subject", kind: title)
    else
      Goal.find_by(code: Codes.parse(subject))&.code || raise(Export::Refused.new(:subject_unknown, field: "subject", subject: subject.first(40)))
    end
  end

  # { "md" => …, "html" => … }. An extension's builder runs as the extension.
  def files(code)
    made = extension ? Brain::Extensions.acting_as(extension) { build.constantize.call } : build.(code).files
    files = { "md" => made["md"] || made["markdown"], "html" => made["html"] }
    raise TypeError, "a kind answers both of its files" unless files.values.all? { it.is_a?(String) && it.present? }

    files
  rescue Brain::Error
    raise
  rescue StandardError => error
    Rails.error.report(error, handled: true)
    raise Export::Refused.new(:build_failed, field: "kind", kind: title)
  end

  # The Markdown this kind would write now, dated `on`, to compare with one it wrote; nil for an extension's, which answers
  # texts already dated.
  def markdown(code, on:)
    Export::Markdown.new(build.(code), exported_on: on).to_s unless extension
  end

  def refuse_when_off
    unless Brain::Extensions.on?(extension)
      raise Export::Refused.new(:extension_off, field: "kind", extension:, kind: title)
    end
  end
end
