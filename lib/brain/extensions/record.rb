module Brain
  module Extensions
    # The base of an extension's record type (spec/11 §3). It inherits the Core's rules: a code from the prefix its
    # extension registered, never reused (C-04); every change recorded as an event, with presence and provenance from
    # Current (ADR-0001).
    class Record < ApplicationRecord
      self.abstract_class = true

      include Codeable, Eventable

      # The registry is the one place a record type's prefix is declared (R13).
      def self.code_prefix
        Brain::Extensions.registry.record_type_of(name)&.attributes&.fetch(:prefix)
      end
    end
  end
end
