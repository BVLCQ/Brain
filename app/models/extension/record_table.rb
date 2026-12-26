# An extension's records read from their table by its name, never through the extension's own class: while the
# extension is off nothing of it runs (spec/11 §3), yet its page and an exact code still say what waits for it (O-05,
# R14). The table is the one the record type declares, or else the one an isolated engine gives its model, built as
# Active Record builds it (the engine's prefix, then the class name demodulized, underscored and pluralized with the
# inflections, so `Batches::Batch` keeps `batches_batches` and `Batches::Equipment` `batches_equipment`) and without
# loading the model.
class Extension::RecordTable
  attr_reader :name

  # The tables of the record types an extension registers.
  def self.of(extension)
    Brain::Extensions.registry.entries(:record_type).select { it.extension == extension }.map { new(it) }
  end

  # Any table of records with a code, by its name: a link of a package asks one of the Core's which codes are there.
  def self.named(name) = new(nil, name:)

  def initialize(record_type, name: nil)
    @only = { extension: record_type.extension, record_type: record_type.key } if record_type&.declared?
    @name = name || record_type.attributes[:table] || default_table(record_type.attributes[:model])
  end

  def holds?(code) = among([ code ]).any?

  # Those of the codes that are there.
  def among(codes)
    query { |table| table.project(table[:code]).where(table[:code].in(codes)) }
  end

  def count
    query { |table| table.project(Arel.star.count) }.first.to_i
  end

  private
    # Matches Active Record for `Ext::Model` only. A model nested in another model, or under a module with its own
    # `table_name_prefix`, declares `table:`.
    def default_table(model)
      *namespace, name = model.split("::")
      "#{"#{namespace.first.underscore}_" if namespace.any?}#{name.underscore.pluralize}"
    end

    # Nothing when the table is not there (an extension whose tables were never created). The table every package shares
    # holds the records of each: only this type's are read.
    def query
      ApplicationRecord.with_connection do |connection|
        next [] unless connection.data_source_exists?(name)

        table = Arel::Table.new(name)
        connection.select_values(@only.to_h.reduce(yield(table)) { |read, (column, value)| read.where(table[column].eq(value)) })
      end
    end
end
