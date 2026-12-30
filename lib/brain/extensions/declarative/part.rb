module Brain
  module Extensions
    module Declarative
      # How a file of a package beside its manifest is judged: key by key, and a refusal names the file and the place in it
      # (`pedido.fields.total`). What includes it says which file it reads (`file`).
      module Part
        # A record type, a field, an option or a command. None ends in `html`, which a text's key may not (R10).
        NAME = /\A(?![a-z0-9_]*html\z)[a-z][a-z0-9_]{0,39}\z/

        private
          # A mapping whose keys are all `known`; any other is refused by its name.
          def mapping(value, at, known:)
            refuse_at at, value.nil? ? :group_absent : :group, value: Declarative.said(value), known: Declarative.listed(known) unless value.is_a?(Hash)
            if (key = value.keys.find { known.exclude?(it) })
              Declarative.refuse(:package_part_key, file:, key: place(at + [ key ]), known: Declarative.listed(known))
            end
            value
          end

          # A mapping by names of the package's own, one at least and no more than `max`.
          def named(value, at, max:)
            refuse_at(at, :names, max:) unless value.is_a?(Hash) && value.any? && value.size <= max
            value.each_key { refuse_at at + [ it ], :name unless NAME.match?(it) }
          end

          # A value that is none of the `known`, or that is not there at all. `why` is what a sentence of the place's own says of the first.
          def refuse_outside(at, value, known, why = :outside)
            refuse_at at, value.nil? ? :absent : why, value: Declarative.said(value), known: Declarative.listed(known)
          end

          # `why` is the key of what is wrong there, and of what would be right (extensions.refusals.why).
          def refuse_at(at, why, **values) = Declarative.refuse(:package_part, file:, key: place(at), why: Declarative.why(why, **values))

          def place(at) = at.empty? ? file : Declarative.place(at)
      end
    end
  end
end
