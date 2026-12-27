module Processes
  # The import entry (spec/09, spec/11 §3): Brain 2's `process.*` records, folded as state._apply_portfolio folds them,
  # written once as the processes they ended as, under their Brain 2 codes (C-04). Their events stay Brain 2's, kept by
  # the importer as `v2_process_*` history, so no Brain 3 event is invented here.
  class Importer
    TEXTS = { "title" => :title, "area" => :area_slug, "owner" => :owner_slug, "recurrence" => :recurrence, "io" => :io }.freeze
    NUMBERS = { "per_month" => [ :per_month, :number ], "duration_min" => [ :duration_minutes, :minutes ], "maturity" => [ :maturity, :whole ] }.freeze
    LISTS = { "executors" => "executor_slugs", "tools" => "tools", "pains" => "pains" }.freeze

    def self.call(records)
      new.call(records)
    end

    def call(records)
      folded = records.each_with_object({}) { |record, processes| apply(processes, record) }
      folded.each_value { Process.create!(**it, **numbers(it)) }
    end

    private
      def apply(processes, record)
        data = record.data
        if record.type == "process.added"
          processes[record.id] = { code: record.id, title: data["title"], area_slug: data["area"], status: Process::ACTIVE, prov: record.prov.presence,
            source: Brain::Extensions::CoreImport.source(record.source), executor_slugs: [], tools: [], pains: [], notes: [] }
        end

        process = processes.fetch(record.id) { Brain::Extensions::CoreImport.refuse_broken(record) }
        if record.type == "process.retired"
          process.merge!(status: Process::RETIRED, retired_reason: data["reason"])
        else
          revise(process, data)
        end
      end

      # As they ended, each read once: one that does not read is blank, and named.
      def numbers(process)
        NUMBERS.each_value.to_h do |column, as|
          [ column, Brain::Extensions::CoreImport.number(process[column], as:, record: process[:code], field: I18n.t(column, scope: "processes.page.fields")) ]
        end
      end

      def revise(process, data)
        TEXTS.each { |field, column| process[column] = data[field] if data[field].present? }
        NUMBERS.each { |field, (column, _)| process[column] = data[field] unless data[field].nil? }
        LISTS.each { |field, column| process[column.to_sym] = Array(data[field]).dup if data.key?(field) }
        LISTS.each { |field, column| Array(data["#{field}_add"]).each { process[column.to_sym] |= [ it ] } }
        process[:notes] += [ data["note"] ] if data["note"].present?

        process[:area_slug] = known(process, :area) { Brain::Extensions::Areas.resolve(process[:area_slug]) }
        process[:owner_slug] = known(process, :owner) { person(process[:owner_slug]) } if process[:owner_slug]
        process[:executor_slugs] = known(process, :executors) { process[:executor_slugs].map { person(it) }.uniq }
      end

      def known(process, field, &)
        Brain::Extensions::CoreImport.known(record: process[:code], field: I18n.t(field, scope: "processes.page.fields"), &)
      end

      # Whoever Brain 2 named: a person merged since answers for whoever absorbed them.
      def person(slug)
        Brain::Extensions::People.resolve(slug)
      end
  end
end
