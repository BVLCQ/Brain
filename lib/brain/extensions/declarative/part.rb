module Brain
  module Extensions
    module Declarative
      # How a file of a package beside its manifest is judged: key by key, and a refusal names the file and the place in it
      # (`pedido.fields.total`). What includes it says which file it reads (`file`).
      module Part
        # A record type, a field, an option or a command. None ends in `html`, which a text's key may not (R10).
        NAME = /\A(?![a-z0-9_]*html\z)[a-z][a-z0-9_]{0,39}\z/

        private
          # A mapping whose keys are all `known`; one that a later part of the runtime runs is said to be that.
          def mapping(value, at, known:, later: [])
            refuse_at at unless value.is_a?(Hash)
            if (key = value.keys.find { known.exclude?(it) })
              Declarative.refuse(later.include?(key) ? :package_part_later : :package_part_key, file:, key: place(at + [ key ]))
            end
            value
          end

          # A mapping by names of the package's own, one at least and no more than `max`.
          def named(value, at, max:)
            refuse_at at unless value.is_a?(Hash) && value.any? && value.size <= max
            value.each_key { refuse_at at + [ it ] unless NAME.match?(it) }
          end

          def refuse_at(at) = Declarative.refuse(:package_part, file:, key: place(at))

          def place(at) = Declarative.quote(at.empty? ? file : at.join("."))
      end
    end
  end
end
