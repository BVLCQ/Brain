module Brain
  module Extensions
    module Declarative
      class Template
        # Every filter there is (Grammar judges what each one takes, so nothing here meets a value of another kind). None works on a
        # text, and none says how a value is printed.
        module Filters
          def size(records) = over(records).size

          def sum(records, field) = over(records).filter_map { it[field] }.sum

          # Those with a yes in the field, or with that value.
          def where(records, field, value = true) = over(records).select { it[field] == value }

          # Those with no value in the field come last.
          def sort(records, field)
            with, without = over(records).partition { !it[field].nil? }
            with.sort_by.with_index { |record, index| [ record[field].then { it.is_a?(Values::Name) ? it.place : it }, index ] } + without
          end

          def default(value, other) = value.nil? ? other : value

          private
            def over(records)
              @context.resource_limits.increment_render_score(records.size)
              records
            end
        end
      end
    end
  end
end
