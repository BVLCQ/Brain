# A kind of export (spec/06 §4; ADR-0029 item 1), by the name a command gives it: the Core's own, or one an extension that is
# on registered (`export_kind`). It answers the two files its export writes, whole, or refuses before anything is written.
class Export::Kind < Data.define(:key, :label, :extension, :build)
  # All an extension's records, by its name (P7-06e): his alone, on this computer alone (`refuse_others`).
  RECORDS = "records"
  # The Core's kinds, each of one record: its label, and its document from the record's code.
  CORE = { "goal" => [ "exports.kinds.goal", ->(code) { Goal.find_by_code!(code).export_document } ],
    RECORDS => [ "exports.kinds.records", ->(name) { Extension::Records.new(name).document } ] }.freeze

  class << self
    def find(name)
      known.find { it.key == name }&.tap(&:refuse_when_off) ||
        raise(Export::Refused.new(:kind_unknown, field: "kind", kind: name.first(40), kinds: (on.map(&:key) - [ RECORDS ]).to_sentence))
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
      (one? ? build.code_of(subject) : core_code(subject)) || raise(Export::Refused.new(:subject_unknown, field: "subject", subject: subject.first(40)))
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

  # The digest of what its document is made from now, for a kind made of a package's template and for an extension's records; nil for any other
  # one Brain's or an extension's code builds.
  def basis(code)
    if key == RECORDS then Extension::Records.new(code).basis
    elsif !coded? then Brain::Extensions.asking(extension) { build.basis(code) }
    end
  end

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

  # An extension's records leave whole, with what no command shows an agent. So only he takes them out, on the page, and never to Drive.
  def refuse_others(drive)
    return unless key == RECORDS

    raise Brain::Error::ForbiddenPresence, I18n.t("exports.refusals.records_in_person") unless Current.voice == "owner" && Current.via == "ui"
    raise Export::Refused.new(:records_stay, field: "drive") if drive.present?
  end

  private
    def core_code(subject) = key == RECORDS ? (subject if Extension::Records.new(subject).any?) : Goal.find_by(code: Codes.parse(subject))&.code

    # An extension's builder is asked for the document: the export, its file and its event are the Core's.
    def made(code) = extension ? Brain::Extensions.asking(extension) { build.is_a?(String) ? build.constantize.call : build.call(code) } : build.(code)
end
