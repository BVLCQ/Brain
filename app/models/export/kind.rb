# A kind of export (spec/06 §4; ADR-0029 item 1), by the name a command gives it: the Core's own, or one an extension that is
# on registered (`export_kind`). It answers the two files its export writes, whole, or refuses before anything is written.
class Export::Kind < Data.define(:key, :label, :extension, :build)
  # The Core's kinds, each of one record: its label, and its document from the record's code.
  CORE = { "goal" => [ "exports.kinds.goal", ->(code) { Goal.find_by_code!(code).export_document } ] }.freeze

  class << self
    def find(name)
      known.find { it.key == name }&.tap(&:refuse_when_off) ||
        raise(Export::Refused.new(:kind_unknown, field: "kind", kind: name.first(40), kinds: on.map(&:key).to_sentence))
    end

    # Every kind there is, those of an extension that is off included.
    def known
      CORE.map { |key, (label, build)| new(key:, label:, extension: nil, build:) } +
        Brain::Extensions.registry.entries(:export_kind).map { new(key: it.key, label: it.attributes[:label], extension: it.extension, build: it.attributes[:build]) }
    end

    def on = known.select(&:on?)
  end

  def title = I18n.t(label)
  # Inside a sentence, where a package's title has its own marks already.
  def quoted = title.start_with?("“") ? title : "“#{title}”"

  # The code of the record it is of, from any form he writes it in; nil for a kind that is of none.
  def subject_code(subject)
    if extension && !one?
      raise Export::Refused.new(:subject_unneeded, field: "subject", kind: quoted) if subject.present?
    elsif subject.blank?
      raise Export::Refused.new(:subject_missing, field: "subject", kind: quoted)
    else
      (one? ? build.code_of(subject) : Goal.find_by(code: Codes.parse(subject))&.code) || raise(Export::Refused.new(:subject_unknown, field: "subject", subject: subject.first(40)))
    end
  end

  # The folder he chose for the record alone (C-09), or nil.
  def own_folder(code) = (Goal.find_by(code:)&.export_folder.presence if key == "goal")

  # { "md" => …, "html" => … }. An extension's builder answers a document (Brain::Extensions::Exports), or its two texts whole.
  def files(code)
    made = made(code)
    made = made.files if made.is_a?(Export::Document)
    files = { "md" => made["md"] || made["markdown"], "html" => made["html"] }
    raise TypeError, "a kind answers both of its files" unless files.values.all? { it.is_a?(String) && it.present? }

    files
  rescue Brain::Error
    raise
  rescue StandardError => error
    Rails.error.report(error, handled: true)
    raise Export::Refused.new(:build_failed, field: "kind", kind: quoted)
  end

  # The digest of what its document is made from now, for a kind made of a package's template; nil for one Brain's or an
  # extension's code builds.
  def basis(code) = (Brain::Extensions.acting_as(extension) { build.basis(code) } unless coded?)

  # Whether code Brain trusts builds it, and not a template a stranger wrote.
  def coded? = extension.nil? || build.is_a?(String)

  # Whether it is a package's template of one of its records, by the code.
  def one? = !coded? && build.one?

  # The Markdown this kind would write now, dated `on`, to compare with one it wrote; nil for an extension's that answers
  # texts already dated. Never for a template's, whose basis answers (Export::Drive#changed?).
  def markdown(code, on:)
    document = made(code)
    Export::Markdown.new(document, exported_on: on).to_s if document.is_a?(Export::Document)
  end

  def on? = extension.nil? || Brain::Extensions.on?(extension)

  def refuse_when_off
    raise Export::Refused.new(:extension_off, field: "kind", extension:, kind: quoted) unless on?
  end

  private
    # An extension's builder runs as the extension.
    def made(code) = extension ? Brain::Extensions.acting_as(extension) { build.is_a?(String) ? build.constantize.call : build.call(code) } : build.(code)
end
