module Brain
  module Extensions
    module Declarative
      class Screens
        # The records of a page one under another (P7-01g; the shapes of the owner's pick E of `relatorios`): a timeline, a list, or a column
        # of the board whole. They come a page at a time, and every one is on some page: a page ends at PER_PAGE records, or before the one
        # that would take it past PAGE_BYTES. A record that is open is on its own page, wherever that is by now.
        class Rows
          PER_PAGE = 50
          PAGE_BYTES = 256.kilobytes

          # `gone` is whether the address names a record that is not here; `column` the column of the board they are, if they are one.
          attr_reader :screens, :gone, :column

          delegate :type, :create, to: :screens

          def initialize(screens, records, open: nil, gone: false, column: nil, page: nil)
            @screens, @records, @open, @gone, @column, @asked = screens, records, open, gone, column, page
          end

          def count = kept.size
          def empty? = count.zero?

          # Whether a record opens here: one of a board's column has a page of its own.
          def in_place? = column.nil?
          def open?(card) = card.record.id == @open&.id

          def pages = [ sheets.size, 1 ].max
          def page = @page ||= (sheets.index { it.include?(@open.id) }&.succ if @open) || (@asked || 1).clamp(1, pages)

          # Those of the page the timeline has a day for, and the others: with no timeline, all of them.
          def dated = @dated ||= screens.timeline? ? cards.select(&:day) : []
          def undated = cards - dated

          # Whether its records are readings of Brain's, made and not written.
          def made? = !type.snapshot.nil?

          # The package's word for the date of the timeline.
          def date = type.texts.dig("fields", screens.order)

          # How many have no day, and the first page that has one of them, for a timeline that is more than a page long.
          def undated_count = screens.timeline? ? kept.count { |_, _, day| day.nil? } : 0
          def undated_page = sheets.index { it.include?(kept.find { |_, _, day| day.nil? }.first) }.succ

          private
            # What is needed of each record to lay out the pages: its id, how much it says and its day.
            def kept = @kept ||= @records.pluck(:id, ::ExtensionRecord::BYTES, screens.order ? screens.day : Arel.sql("NULL"))

            def sheets
              @sheets ||= [].tap do |sheets|
                size = 0
                kept.each do |id, bytes, _|
                  sheets << [] && size = 0 if sheets.empty? || sheets.last.size == PER_PAGE || size + bytes > PAGE_BYTES
                  sheets.last << id
                  size += bytes
                end
              end
            end

            def cards
              @cards ||= ::ExtensionRecord.where(id: sheets[page - 1]).index_by(&:id).values_at(*sheets[page - 1]).compact.then do |records|
                there = ::ExtensionRecord.standing(records)
                records.map { Card.new(it, screens, there:) }
              end
            end
        end
      end
    end
  end
end
