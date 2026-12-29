# Every record of one extension, as an export says it to whoever has no Brain (J-03, R14, P7-06e, ADR-0030 item 71): what Removal offers before an
# extension goes, and an update that hides something in them before it comes in (P7-06g). It goes by the rows, and by the package only for the words
# (labels, states, options), so one that is off, broken, changed or gone is exported the same, with the names the fields were written by.
#
# Each file has the records twice: in a table for each type, to be read, where a hidden character is not drawn; and whole, as they are kept, every field
# of an older version and every reading of Brain's among them, with what a reader would not see written as its escape.
class Extension::Records
  # The export is made in memory. Past this it says so, and writes nothing.
  MAX_BYTES = 20.megabytes

  # A type he has records of. `label` is the package's word, or the name it was written with when no package is there to say.
  Type = Data.define(:name, :label, :count)

  # The texts of a document that is the records themselves: their codes stay (Export::Prose takes them out), and so do the lines of a field.
  module Words
    def self.text(value) = AgentText::Cleaning.text(value).strip
    def self.line(value) = text(value)
  end

  # Exports those of each of these extensions that has any, one export each, in person alone. What stops one stops the rest, and says which
  # were written before it.
  def self.export(names)
    done = []
    names.select { new(it).any? }.each { done << Export.write(kind: Export::Kind::RECORDS, subject: it) }
    done
  rescue Brain::Error, Brain::DiskRefusal => error
    raise error if error.is_a?(Brain::Error::ForbiddenPresence)
    Rails.error.report(error, handled: true) if error.is_a?(Brain::DiskRefusal)
    why = error.is_a?(Brain::Error) ? error.message : I18n.t("exports.refusals.disk_failed")
    raise Brain::Extensions::Refused.new(:records_not_exported, field: "export", why: [ why, said(done) ].compact.join(" "))
  end

  # Whether a record changed since one of those exports was made of it, asked inside the transaction of what they were made for.
  def self.moved_since?(exports) = Extension.uncached { exports.any? { it.basis != new(it.subject_code).basis } }

  # Which files those exports are, for a toast: a few by name, and then how many.
  def self.said(exports)
    I18n.t("extensions.records.exported", files: few(exports.map { "#{it.place.name}.html" })) if exports.any?
  end

  # The first of a list and how many more: a toast travels in a cookie.
  def self.few(words, limit: 3)
    words.size > limit ? I18n.t("extensions.records.few", first: words.first(limit).join(", "), count: words.size - limit) : words.to_sentence
  end

  attr_reader :name

  def initialize(name)
    @name = name
  end

  def any? = rows.exists?
  def count = types.sum(&:count)
  def types = @types ||= rows.group(:record_type).count.map { |type, count| Type.new(name: type, label: declared(type)&.label || type, count:) }.sort_by { [ Folding.fold(it.label), it.name ] }

  def too_big? = bytes > MAX_BYTES

  # Whether these are still the records an export was made of, whatever became of the package.
  def basis = Digest::SHA256.hexdigest(rows.pick(Arel.sql("count(*)"), Arel.sql("max(id)"), Arel.sql("max(updated_at)")).to_json)

  def document
    raise Export::Refused.new(:records_too_big, title:, limit: MAX_BYTES / 1.megabyte) if too_big?

    # Read once: the tables and what is whole are of the same records.
    kept = rows.order(:id).to_a
    raise Export::Refused.new(:subject_unknown, field: "subject", subject: name) if kept.empty?
    sections = kept.group_by(&:record_type).map { |type, records| section(declared(type), type, records) }.sort_by { Folding.fold(it.heading) }
    Export::Document.new(title: I18n.t("extensions.records.title", title:), exported_on: Current.today, intro:, sections:, sources: [], whole: whole(kept), prose: Words)
  end

  private
    def rows = ExtensionRecord.where(extension: name)
    def bytes = rows.sum(Arel.sql("length(CAST(document AS BLOB))"))
    def package = Brain::Extensions.registry.packages[name]
    def declared(type) = package&.types&.find { it.name == type }
    def title = package ? "“#{package.manifest.title}”" : "“#{name}”"
    def intro = I18n.t(package ? "extensions.records.intro" : "extensions.records.intro_unloaded", name:)

    def section(type, name, records) = Export::Document::Section.new(heading: "#{type&.label || name} (#{records.size})", blocks: [ table(type, records) ])

    # Today's fields in their order, then those only an older version had.
    def table(type, records)
      fields = type&.fields.to_h.keys
      fields += records.flat_map { it.document.keys }.uniq - fields
      stated = type&.moves.present? || records.any?(&:state)
      people = type ? ExtensionRecord.standing(records) : {}
      columns = [ word(:code), (word(:state) if stated), *fields.map { label_of(type, it) }, word(:created), word(:changed) ].compact
      rows = records.map do |record|
        [ record.code, (state_of(type, record) if stated), *fields.map { told(type, it, record.document[it], people) }, moment(record.created_at), moment(record.updated_at) ].compact
      end
      Export::Document::Table.new(columns:, rows:, filter: (1 if stated))
    end

    def label_of(type, field)
      if field == ExtensionRecord::READ then word(:reading)
      elsif type.nil? then field
      else type.fields.key?(field) ? type.texts.dig("fields", field) || field : I18n.t("extensions.records.columns.older", field:)
      end
    end

    # Never nil, so the column stays: a record with no state says nothing.
    def state_of(type, record) = (type ? record.current_state&.then { type.state_label(it) } : record.state).to_s

    def told(type, name, value, people)
      field = type&.fields&.[](name)
      case value
      when true, false then I18n.t("extension_records.template.#{value}")
      when Hash, Array then I18n.t("extensions.records.in_whole")
      when String
        if field&.type == "choice" then type.texts.dig("options", name, value) || value
        elsif field&.type == "person" && people[value] then "#{people[value]} (#{value})"
        elsif field&.type == "date" && value.match?(/\A\d{4}-\d{2}-\d{2}\z/) then value.split("-").reverse.join("/")
        else value
        end
      else value.to_s
      end
    end

    def word(column) = I18n.t(column, scope: "extensions.records.columns")
    def moment(time) = time.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M")

    def whole(records)
      Brain::Invisible.escape(JSON.pretty_generate("extension" => { "name" => name, "title" => package&.manifest&.title, "version" => Extension.where(name:).pick(:version) }.compact,
        "records" => records.map { |record| record.attributes.slice("code", "record_type", "state", "schema_version", "created_at", "updated_at", "document") }))
    end
end
