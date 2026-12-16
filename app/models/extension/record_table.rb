# An extension's records read from their table by its name, never through the extension's own class: while the
# extension is off nothing of it runs (spec/11 §3), yet its page and an exact code still say what waits for it (O-05,
# R14). The table is the one an isolated engine gives the record type's model: `Batches::Batch` keeps
# `batches_batches`.
class Extension::RecordTable
  attr_reader :name

  # The tables of the record types an extension registers.
  def self.of(extension)
    Brain::Extensions.registry.entries(:record_type).select { it.extension == extension }.map { new(it) }
  end

  def initialize(record_type)
    @name = record_type.attributes[:model].underscore.tr("/", "_").pluralize
  end

  def holds?(code)
    query { |table| table.project(1).where(table[:code].eq(code)).take(1) }.present?
  end

  def count
    query { |table| table.project(Arel.star.count) }.to_i
  end

  private
    # Nothing when the table is not there (an extension whose tables were never created).
    def query
      ApplicationRecord.with_connection do |connection|
        connection.select_value(yield(Arel::Table.new(name))) if connection.data_source_exists?(name)
      end
    end
end
