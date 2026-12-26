module Brain
  module Extensions
    module Declarative
      # The package's own words, `locales/pt-BR.yml`: a label for each type of record it brings, for each field and for each
      # option, and nothing else. The keys are Brain's, so none is a key a page would print unescaped (R10), and each label is
      # a line he can read whole. A sentence around one is always Brain's.
      class Texts
        include Part

        FILE = "locales/pt-BR.yml"
        LABEL_MAX = 60

        # The words of each type, by its name.
        def self.read(document, name, types)
          new.send(:compare, document, { name => { "records" => types.to_h { [ it.name, it.wording ] } } }, [])
          document.dig(name, "records")
        end

        private
          def compare(given, wanted, at)
            if wanted == true
              refuse_at at unless Declarative.line?(given, LABEL_MAX) && !given.match?(/%[{<]/)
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
