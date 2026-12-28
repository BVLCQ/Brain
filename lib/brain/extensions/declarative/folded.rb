module Brain
  module Extensions
    module Declarative
      # A text by its letters alone (no case, accent or wide form), with the place each one had, so that what is quoted to him
      # is what the package wrote. `flow` reads across lines: an end of line is a space, but before a blank line, an item or a heading.
      class Folded
        attr_reader :text

        def initialize(source, flow: false)
          @source = source
          @text, @places = +"", []
          source.each_char.with_index { |char, place| add(plain(char), place) }
          join_lines if flow
        end

        def quote(from, to) = @source[@places[from]..@places[to - 1]]

        private
          def add(letters, place)
            @text << letters
            letters.length.times { @places << place }
          end

          def plain(char) = char.ascii_only? ? char.downcase : char.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").downcase.tr("ı", "i")

          def join_lines
            text, places = @text, @places
            @text, @places = +"", []
            text.scan(/[[:space:]]+|[^[:space:]]+/) do |run|
              from = $~.begin(0)
              if run.match?(/\A[[:space:]]/)
                add(run.count("\n") > 1 || (run.include?("\n") && $~.post_match.match?(/\A(?:[-*•+#|]|\d+[.)])/)) ? "\n" : " ", places[from])
              else
                @text << run
                @places.concat(places[from, run.length])
              end
            end
          end
      end
    end
  end
end
