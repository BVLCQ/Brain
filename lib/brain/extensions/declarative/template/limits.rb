module Brain
  module Extensions
    module Declarative
      class Template
        # What a template may take to render, whatever it says: steps, text and time. Liquid counts nothing for a loop with an
        # empty body, so each turn is a step here, and a filter counts one for each record it goes over (Filters). What is made of
        # the text after it is counted here too: the parts of the document, and whatever is written that the text did not have.
        # The rest, the two files, takes a time that goes with these counts.
        class Limits < Liquid::ResourceLimits
          STEPS = 500_000
          # Of the template's own text, and again of the values in it.
          BYTES = 512.kilobytes
          SECONDS = 5
          # Of all the types it reads.
          RECORDS = 5_000
          RECORDS_BYTES = 8.megabytes
          # Of the document: headings, items, cells, and the lines of its paragraphs.
          PARTS = 50_000
          COLUMNS = 50

          def initialize
            super(render_score_limit: STEPS, render_length_limit: BYTES)
            @written = @parts = @records = @records_bytes = 0
            @ends_at = now + SECONDS
          end

          def increment_render_score(amount)
            in_time
            super(amount + 1)
          end

          # A value counts when it is placed: the text on the way has only its mark.
          def write(text)
            @written += text.bytesize
            raise_limits_reached if @written > BYTES
          end

          # Counted before they are made.
          def part(count = 1)
            in_time
            @parts += count
            raise_limits_reached if @parts > PARTS
          end

          def columns(count)
            raise_limits_reached if count > COLUMNS
          end

          def read(records)
            count, bytes = records.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(length(CAST(document AS BLOB))), 0)"))
            @records += count
            @records_bytes += bytes
            in_time
            raise_limits_reached if @records > RECORDS || @records_bytes > RECORDS_BYTES
          end

          def in_time
            raise_limits_reached if now > @ends_at
          end

          private
            def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        end
      end
    end
  end
end
