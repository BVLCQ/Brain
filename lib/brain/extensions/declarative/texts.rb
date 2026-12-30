module Brain
  module Extensions
    module Declarative
      # The package's own words, `locales/pt-BR.yml`: a label for each type of record it brings, with its fields and its
      # options, for each template and for each routine, and nothing else. The keys are Brain's, so none is a key a page would print unescaped (R10), and each label is
      # a line he can read whole. A sentence around one is always Brain's.
      class Texts
        include Part

        FILE = "locales/pt-BR.yml"
        LABEL_MAX = 60

        # The words of the package, in the shape of `wanted`, which has `true` where a label goes.
        def self.read(document, name, wanted)
          new.send(:compare, document, { name => wanted }, [])
          document.fetch(name)
        end

        private
          def compare(given, wanted, at)
            if wanted == true
              refuse_at at, :word, why: Declarative.why_no_line(given, LABEL_MAX) unless Declarative.line?(given, LABEL_MAX)
              refuse_at at, :word_percent if given.match?(/%[{<]/)
            else
              mapping(given, at, known: wanted.keys)
              wanted.each { |key, inside| compare(given[key], inside, at + [ key ]) }
            end
          end

          def file = FILE
      end
    end
  end
end
